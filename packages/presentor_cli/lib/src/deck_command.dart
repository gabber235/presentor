// `presentor deck`: renders and inspects the slides of a talk headless, for
// agents and people working on a deck. See `presentor deck help`.
//
// Plain Dart without Flutter. It parses the command line into a DeckRequest
// (deck_request.dart, shared with the Flutter side), writes it as JSON,
// generates a test file in the launcher per process that shares the run, each
// of which knows every talk (and a sketch file, when given), and runs them
// with `flutter test` (deck/deck_run.dart); the Flutter side is
// runDeckTool in package:presentor_test. Results land in
// build/deck/<talk>/<command> at the root of the talks folder: report.txt,
// report.json and pictures.

import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/command_exception.dart";
import "package:presentor_cli/src/deck/deck_run.dart";
import "package:presentor_cli/src/deck/hidden_app.dart";
import "package:presentor_cli/src/deck/kept_app.dart";
import "package:presentor_cli/src/deck_options.dart";
import "package:presentor_cli/src/deck_request.dart";
import "package:presentor_cli/src/talks_folder.dart";

/// Runs `presentor deck` with the command line [arguments]: renders or
/// inspects a talk headless and writes the results under `build/deck`.
Future<void> runDeck(List<String> arguments) async {
  if (arguments.isEmpty || arguments.askForHelp) {
    stdout.write(deckUsage());
    return;
  }
  switch (arguments) {
    case [KeptApp.command, final folder]:
      return KeptApp.keep(Directory(folder));
    case ["close"]:
      return _closeApps();
  }
  final DeckRequest asked;
  try {
    asked = DeckRequest.parse(arguments);
  } on FormatException catch (error) {
    throw CommandException.usage(
      "${error.message}\n\npresentor deck help lists every command and option.",
    );
  }
  if (asked case DeckRequest(
    command: DeckCommand.list,
    deck: null,
    sketch: null,
  )) {
    final folder = TalksFolder.find();
    stdout.writeln("Talks:");
    for (final talk in folder.talks) {
      stdout.writeln("  ${talk.id}");
    }
    return;
  }

  final report = await deckRun(asked);
  stdout.writeln(asked.json ? report.jsonText : report.text.trimRight());
  if (asked.frames case final frames?) {
    await writeFilmPictures(report.json["film"]! as String, Directory(frames));
  }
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

/// The most pixels a picture of `deck film --frames` is wide.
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
