// The commands that look at slides: `presentor list`, `shoot` and `film`, and
// the handout of `presentor build`. `presentor check` is in
// check/check_command.dart.
//
// Plain Dart without Flutter. It parses the command line into a DeckRequest
// (deck_request.dart, shared with the Flutter side), writes it as JSON,
// generates a test file in the launcher per process that shares the run, each
// of which knows every talk (and a draft, when given), and runs them
// with `flutter test` (deck/deck_run.dart); the Flutter side is
// runDeckTool in package:presentor_test. Results land in
// build/<command>/<talk> at the root of the talks folder: report.txt,
// report.json and pictures.

import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/check/check_finding.dart";
import "package:presentor_cli/src/command_exception.dart";
import "package:presentor_cli/src/deck/deck_run.dart";
import "package:presentor_cli/src/deck/hidden_app.dart";
import "package:presentor_cli/src/deck/kept_app.dart";
import "package:presentor_cli/src/deck_options.dart";
import "package:presentor_cli/src/deck_request.dart";
import "package:presentor_cli/src/talks_folder.dart";

/// Reads the command line of a command that looks at slides.
extension ReadDeckCommand on DeckCommand {
  /// What [arguments] ask for, or null after printing the usage when they ask
  /// for that.
  ///
  /// Throws a [CommandException] with the way to call the command for anything
  /// it does not know.
  DeckRequest? read(List<String> arguments) {
    if (arguments.askForHelp) {
      stdout.write(usage);
      return null;
    }
    try {
      return DeckRequest.parse([name, ...arguments]);
    } on FormatException catch (error) {
      throw CommandException.usage(
        "${error.message}\n\n$typedName help lists the ways to call it.",
      );
    }
  }
}

/// `presentor list [talk] [where]`: what there is, in words.
Future<void> runList(List<String> arguments) async {
  final asked = DeckCommand.list.read(arguments);
  if (asked == null) return;
  if (asked.deck == null && asked.sketch == null) return _listTalks(asked);
  final report = await deckRun(asked);
  stdout.writeln(asked.json ? report.jsonText : report.text.trimRight());
}

void _listTalks(DeckRequest asked) {
  final folder = TalksFolder.find();
  if (asked.json) {
    stdout.writeln(
      const JsonEncoder.withIndent("  ").convert({
        "root": folder.root,
        "launcher": ?folder.launcher?.path,
        "talks": {for (final talk in folder.talks) talk.id: talk.package.path},
      }),
    );
    return;
  }
  stdout.writeln("Talks in ${folder.root}:");
  for (final talk in folder.talks) {
    stdout.writeln("  ${talk.id.padRight(24)} ${talk.package.path}");
  }
  if (folder.launcher case final launcher?) {
    stdout.writeln("Launcher: ${launcher.name} (${launcher.path})");
  }
  if (folder.talks.firstOrNull case final talk?) {
    stdout.writeln("The stages of one: presentor list ${talk.id}");
  }
}

/// `presentor shoot <talk> [where]`: pictures of a talk.
Future<void> runShoot(List<String> arguments) async {
  final asked = DeckCommand.shoot.read(arguments);
  if (asked == null) return;
  final report = await deckRun(asked);
  stdout.writeln(asked.json ? report.jsonText : report.text.trimRight());
}

/// `presentor film <talk> [where]`: a film of a talk, and what is wrong with its
/// motion.
Future<void> runFilm(List<String> arguments) async {
  final asked = DeckCommand.film.read(arguments);
  if (asked == null) return;
  final report = await deckRun(asked);
  if (asked.frames case final frames?) {
    await writeFilmPictures(report.json["film"]! as String, Directory(frames));
  }
  if (asked.json) {
    stdout.writeln(report.jsonText);
    return;
  }
  stdout.writeln(
    [..._motionIn(report.json["motion"]), report.text.trimRight()].join("\n"),
  );
}

/// What a film says of its motion: what is off, or why nothing looked at it.
List<String> _motionIn(Object? motion) => switch (motion) {
  {"findings": final List<Object?> findings} => [
    for (final finding in findings)
      CheckFinding.fromJson(
        (finding! as Map).cast<String, Object?>(),
      ).textWith(),
    if (findings.isEmpty) "Motion: nothing to look at." else "",
  ],
  {"unchecked": final String why} => ["not checked: motion, $why"],
  _ => ["not checked: motion, this recording has the code of before it could"],
};

/// `presentor build <talk> pdf`: the handout of [talk], with [options] after it.
Future<void> buildHandout(String talk, List<String> options) async {
  final asked = DeckCommand.handout.read([talk, ...options]);
  if (asked == null) return;
  final report = await deckRun(asked);
  stdout.writeln(asked.json ? report.jsonText : report.text.trimRight());
}

/// `presentor app`: the apps that draw 3D on the graphics card and wait for a
/// next run. Presentor starts them itself; a person only closes them early.
Future<void> runApp(List<String> arguments) async {
  switch (arguments) {
    case [KeptApp.command, final folder]:
      return KeptApp.keep(Directory(folder));
    case ["close"]:
      return _closeApps();
  }
  if (arguments.isNotEmpty && !arguments.askForHelp) {
    throw CommandException.usage('Unknown argument "${arguments.first}".');
  }
  stdout.write(
    "presentor app close\n\n"
    "Ends the app that stays open for some minutes after 3D was drawn, so a "
    "next run starts sooner.\n",
  );
}

/// Ends the apps that wait for a next run with 3D.
Future<void> _closeApps() async {
  final launcher = TalksFolder.find().launcher;
  final (:drawing, :stuck) = launcher == null
      ? (drawing: 0, stuck: 0)
      : await HiddenApp(launcher).close();
  if (drawing > 0) {
    stdout.writeln(
      "Left $drawing open that ${drawing == 1 ? "is" : "are"} still drawing.",
    );
  }
  if (stuck > 0) {
    throw CommandException(
      "$stuck ${stuck == 1 ? "app did" : "apps did"} not end when told to.",
    );
  }
  if (drawing == 0) stdout.writeln("No app is open any more.");
}

/// The most pixels a picture of `presentor film --frames` is wide.
const filmPictureWidth = 1280;

/// Writes every frame of [film] into [folder] as `f00001.jpg` and on, no
/// wider than [filmPictureWidth], in place of the pictures of an earlier
/// film. Leaves every other file there alone.
///
/// Throws a [CommandException] when that fails.
Future<void> writeFilmPictures(String film, Directory folder) async {
  folder.createSync(recursive: true);
  for (final file in folder.listSync().whereType<File>()) {
    if (_filmPicture.hasMatch(p.basename(file.path))) file.deleteSync();
  }
  final result = await Process.run("ffmpeg", [
    ...["-y", "-loglevel", "error", "-i", film, "-an"],
    ...["-vf", "scale='min($filmPictureWidth,iw)':-2"],
    ...["-pix_fmt", "yuvj420p", "-q:v", "3"],
    p.join(folder.path, "f%05d.jpg"),
  ]);
  if (result.exitCode == 0) return;
  throw CommandException(
    "ffmpeg could not write the pictures: ${result.stderr}",
  );
}

final _filmPicture = RegExp(r"^f\d{5,}\.jpg$");
