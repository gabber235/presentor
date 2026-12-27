// `presentor deck`: renders and inspects the slides of a talk headless, for
// agents and people working on a deck. See `presentor deck help`.
//
// Plain Dart without Flutter. It parses the command line into a DeckRequest
// (deck_request.dart, shared with the Flutter side), writes it as JSON,
// generates a test file in the launcher per process that shares the run, each
// of which knows every talk (and a sketch file, when given), and runs them
// with `flutter test`; the Flutter side is
// runDeckTool in package:presentor_test. Results land in
// build/deck/<talk>/<command> at the root of the talks folder: report.txt,
// report.json and pictures.
// ignore_for_file: avoid_print

import "dart:convert";
import "dart:io";
import "dart:math";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/deck_request.dart";
import "package:presentor_cli/src/generate_command.dart";
import "package:presentor_cli/src/studio/studio_files.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:presentor_timing/takes.dart";

/// Runs `presentor deck` with the command line [arguments]: renders or inspects a talk headless and writes the results under `build/deck`.
Future<void> runDeck(List<String> arguments) async {
  if (arguments.isEmpty ||
      const {"help", "-h", "--help"}.contains(arguments.first)) {
    stdout.write(deckUsage());
    return;
  }
  final DeckRequest asked;
  try {
    asked = DeckRequest.parse(arguments);
  } on FormatException catch (error) {
    stderr
      ..writeln(error.message)
      ..writeln()
      ..write(deckUsage());
    exitCode = 64;
    return;
  }

  final out = await deckRun(asked);
  if (out == null) return;
  final request = DeckRequest.fromJson(
    jsonDecode(File("${out.path}/request.json").readAsStringSync())
        as Map<String, Object?>,
  );
  stdout.write(
    File(
      "${out.path}/report.${request.json ? "json" : "txt"}",
    ).readAsStringSync(),
  );
  if (request.film) await _encodeFilms(out, request.fps);
  if (asked.frames case final frames?) {
    await writeFilmPictures(request.output!, Directory(frames));
  }
}

/// The most pixels a picture of `deck film --frames` is wide.
const filmPictureWidth = 1280;

/// Writes every frame of [film] into [folder] as `f00001.jpg` and on, no
/// wider than [filmPictureWidth], and sets [exitCode] when that fails.
Future<void> writeFilmPictures(String film, Directory folder) async {
  folder.createSync(recursive: true);
  final result = await Process.run("ffmpeg", [
    ...["-y", "-loglevel", "error", "-i", film, "-an"],
    ...["-vf", "scale='min($filmPictureWidth,iw)':-2"],
    ...["-pix_fmt", "yuvj420p", "-q:v", "3"],
    p.join(folder.path, "f%05d.jpg"),
  ]);
  if (result.exitCode == 0) return;
  stderr.writeln("ffmpeg could not write the pictures: ${result.stderr}");
  exitCode = 1;
}

/// Runs [asked] headless on the Flutter side, with the settings of the
/// talk's studio file, and returns the folder it wrote its report and pictures into,
/// or `null` (after saying why, with [exitCode] set) when it did not run.
/// Throws a [StudioFileException] before it runs anything when the talk's
/// studio file cannot be read.
/// Without a talk or sketch it lists the talks and returns `null`.
Future<Directory?> deckRun(DeckRequest asked) async {
  var folder = await TalksFolder.find();
  final root = folder.root;
  var pinned = false;
  if (asked.take case final take?) {
    final snapshot = p.join(p.absolute(take), "source");
    final log = File(p.join(take, "take.jsonl"));
    if (!log.existsSync()) {
      throw const FormatException("Choose a take folder containing take.jsonl");
    }
    final lines = await log
        .openRead()
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .take(1)
        .toList();
    final manifest = readTakeHeader(lines.firstOrNull ?? "");
    if (manifest.talk != asked.deck) {
      throw const FormatException("The recording does not match this talk");
    }
    if (manifest.initial["sourceSnapshot"] == 1) {
      verifyTakeSources(snapshot);
      folder = TalksFolder.read(snapshot);
      pinned = true;
    }
  }
  final sketch = asked.sketch == null ? null : File(asked.sketch!).absolute;
  if (sketch != null && !sketch.existsSync()) {
    stderr.writeln("No sketch file ${sketch.path}");
    exitCode = 64;
    return null;
  }
  final deck = sketch == null ? asked.deck : "sketch";
  if (deck == null && !asked.command.playsEveryTalk) {
    print("Talks:");
    for (final talk in folder.talks) {
      print("  ${talk.id}");
    }
    return null;
  }
  final talk = deck == null ? null : folder.talk(deck);
  if (deck != null && sketch == null && talk == null) {
    stderr.writeln(
      'Unknown talk "$deck"; known: '
      "${folder.talks.map((talk) => talk.id).join(", ")}",
    );
    exitCode = 64;
    return null;
  }
  if (asked.command == DeckCommand.film && !await hasFfmpeg()) {
    stderr.writeln(
      "deck film pipes its frames to ffmpeg, which is not on PATH. Install "
      "ffmpeg (for example with your package manager) and run it again.",
    );
    exitCode = 69;
    return null;
  }
  if (asked.take == null) talk?.readStudio((store) => null);
  final launcher = pinned ? folder.launcher : await generate(folder);
  if (launcher == null) return null;

  final job = Platform.environment["PRESENTOR_STUDIO_JOB"];
  final isolated =
      asked.command == DeckCommand.film &&
      job != null &&
      RegExp(r"^\.presentor-export-[0-9]+-[0-9]+-[0-9]+$").hasMatch(job) &&
      asked.output != null &&
      p.basenameWithoutExtension(asked.output!) == job;
  final out = Directory(
    isolated
        ? p.join(root, "build", "studio_exports", job)
        : "$root/build/deck/${deck ?? "every_talk"}/${asked.command.name}",
  );
  if (isolated && out.existsSync()) {
    stderr.writeln("The Studio export folder is already in use.");
    exitCode = 1;
    return null;
  }
  final request = asked.forRun(
    deck: deck,
    out: out.path,
    sketch: sketch?.path,
    take: asked.take == null ? null : p.absolute(asked.take!),
    rehearsals: talk?.rehearsals,
    studioFile: talk?.studioFile,
    studioFiles: deck == null
        ? {
            for (final talk in folder.talks)
              if (File(talk.studioFile).existsSync()) talk.id: talk.studioFile,
          }
        : null,
    libraryFile: folder.libraryFile,
    output: asked.command == DeckCommand.film
        ? (asked.output == null
              ? "${out.path}/$deck-${asked.themes.single}.mp4"
              : File(asked.output!).absolute.path)
        : null,
  );
  final requestFile = File("${out.path}/request.json");
  if (request.resume) {
    final earlier = requestFile.existsSync()
        ? (jsonDecode(requestFile.readAsStringSync()) as Map<String, Object?>)
        : null;
    if (earlier == null ||
        jsonEncode(DeckRequest.fromJson(earlier).question) !=
            jsonEncode(request.question)) {
      stderr.writeln(
        "Nothing to resume: the last run in ${out.path} asked something "
        "else. Run it again without --resume.",
      );
      exitCode = 64;
      return null;
    }
    // Keeps the film frames, which the run skips, and starts the rest anew.
    for (final entity in out.listSync()) {
      if (!entity.path.endsWith(".frames")) entity.deleteSync(recursive: true);
    }
  } else if (!isolated && out.existsSync()) {
    out.deleteSync(recursive: true);
  }
  out.createSync(recursive: true);
  requestFile.writeAsStringSync(jsonEncode(request.toJson()));

  final shared = Directory(p.join(out.path, FilmProgress.shared))..createSync();
  final entries = [
    for (var worker = 0; worker < deckWorkers(request); worker++)
      _writeEntry(
        launcher,
        requestFile,
        worker,
        sketch?.path,
        pinned ? talk : null,
      ),
  ];
  final ProcessResult result;
  try {
    result = await _runFlutter(launcher, entries, pinned: pinned);
  } finally {
    for (final entry in entries) {
      entry.deleteSync();
    }
    shared.deleteSync(recursive: true);
    if (request.take != null) {
      requestFile.writeAsStringSync(
        jsonEncode(
          request.toJson()
            ..remove("take")
            ..remove("takeRevision"),
        ),
      );
    }
  }
  if (result.exitCode != 0) {
    stderr
      ..writeln("deck ${request.command.name} failed:")
      ..writeln(_tail("${result.stdout}\n${result.stderr}", 60));
    final frames = _frameFolders(
      out,
    ).fold(0, (count, folder) => count + folder.listSync().length);
    if (frames > 0) {
      stderr.writeln(
        "$frames film frames are kept in ${out.path}; if the slide's code "
        "did not change, add --resume to keep them.",
      );
    }
    exitCode = 1;
    return null;
  }
  return out;
}

/// Whether ffmpeg runs from PATH, which `deck film` and `deck shoot --film`
/// encode with.
Future<bool> hasFfmpeg() async {
  try {
    final result = await Process.run("ffmpeg", ["-version"]);
    return result.exitCode == 0;
  } on ProcessException {
    return false;
  }
}

/// How many processes share the run of [request]: as many as it asks for, or
/// else half the [cores], at most 6, since each takes a few hundred megabytes
/// and a film's encoders need cores too. Never more than the slides it names,
/// unless it films their stages, and one for a command that cannot be shared.
int deckWorkers(DeckRequest request, {int? cores}) {
  if (!request.command.shares) return 1;
  final most =
      request.jobs ?? ((cores ?? Platform.numberOfProcessors) ~/ 2).clamp(1, 6);
  final slides = request.slides;
  if (request.film) return most;
  if (slides == null || slides.any((slide) => slide is! int)) return most;
  return min(most, slides.length);
}

/// Writes the test file of [worker] that runs [request] with every talk, and
/// the sketch when there is one, inside the launcher, which depends on every
/// talk. Each run gets its own files, so runs side by side do not overwrite
/// each other's.
///
/// The path of the request is in the file and not a `--dart-define`: Flutter
/// keeps a compiled copy of the talks per set of defines, so a path of its
/// own per run would compile every talk from nothing each time.
File _writeEntry(
  WorkspacePackage launcher,
  File request,
  int worker,
  String? sketch,
  Talk? pinned,
) {
  final dir = Directory("${launcher.path}/build/deck_tool")
    ..createSync(recursive: true);
  final sketchImport = sketch == null
      ? ""
      : 'import "${Uri.file(sketch)}" as sketch_file;\n';
  final sketchDeck = sketch == null
      ? ""
      : '  "sketch": sketchDeck(sketch_file.sketch),\n';
  final catalog = pinned == null
      ? 'import "package:${launcher.name}/talks.g.dart";'
      : talksSource([pinned]);
  return File("${dir.path}/deck_tool_${pid}_${worker}_test.dart")
    ..writeAsStringSync("""
// Generated by `presentor deck` for one run.
import "package:presentor_test/presentor_test.dart";
$sketchImport$catalog
void main() => runDeckTool({
  ...talks,
$sketchDeck}, request: ${_dartString(request.path)}, worker: $worker);
""");
}

/// [text] as a string of Dart code.
String _dartString(String text) => jsonEncode(text).replaceAll(r"$", r"\$");

/// Resolves the `flutter test` invocation that runs [entryPaths] side by side
/// inside [launcherPath].
///
/// On Windows, prefers a native `flutter.exe` when present and passes paths
/// relative to [launcherPath] so `cmd.exe` never sees workspace path characters
/// when falling back to `flutter.bat` with `runInShell: true`.
({String executable, List<String> arguments, bool runInShell})
flutterTestInvocation({
  required String launcherPath,
  required List<String> entryPaths,
  bool pinned = false,
  bool? isWindows,
  Map<String, String>? environment,
}) {
  final windows = isWindows ?? Platform.isWindows;
  var executable = "flutter";
  var runInShell = false;
  if (windows) {
    final env = environment ?? Platform.environment;
    final pathEnv = env["PATH"] ?? env["Path"] ?? "";
    final native = pathEnv
        .split(";")
        .where((dir) => dir.isNotEmpty)
        .map((dir) => File(p.join(dir, "flutter.exe")))
        .where((file) => file.existsSync())
        .firstOrNull;
    if (native != null) {
      executable = native.path;
    } else {
      runInShell = true;
    }
  }
  return (
    executable: executable,
    arguments: [
      "test",
      if (pinned) "--no-pub",
      for (final path in entryPaths)
        if (runInShell) p.relative(path, from: launcherPath) else path,
      "--concurrency=${entryPaths.length}",
      "--reporter=expanded",
    ],
    runInShell: runInShell,
  );
}

Future<ProcessResult> _runFlutter(
  WorkspacePackage launcher,
  List<File> entries, {
  required bool pinned,
}) {
  final invocation = flutterTestInvocation(
    pinned: pinned,
    launcherPath: launcher.path,
    entryPaths: [for (final entry in entries) entry.path],
  );
  return Process.run(
    invocation.executable,
    invocation.arguments,
    workingDirectory: launcher.path,
    runInShell: invocation.runInShell,
  );
}

Iterable<Directory> _frameFolders(Directory out) => out.existsSync()
    ? out.listSync().whereType<Directory>().where(
        (dir) => dir.path.endsWith(".frames"),
      )
    : const [];

/// Turns every folder of film frames into an mp4 next to it and removes the
/// frames.
Future<void> _encodeFilms(Directory out, int fps) async {
  for (final folder in _frameFolders(out).toList()) {
    final film =
        "${folder.path.substring(0, folder.path.length - ".frames".length)}.mp4";
    final result = await Process.run("ffmpeg", [
      "-y",
      "-loglevel",
      "error",
      "-framerate",
      "$fps",
      "-i",
      "${folder.path}/f%05d.png",
      "-vf",
      "pad=ceil(iw/2)*2:ceil(ih/2)*2",
      "-pix_fmt",
      "yuv420p",
      film,
    ]);
    if (result.exitCode != 0) {
      stderr.writeln("ffmpeg failed for ${folder.path}: ${result.stderr}");
      exitCode = 1;
      continue;
    }
    folder.deleteSync(recursive: true);
    print("  $film");
  }
}

String _tail(String text, int lines) {
  final all = text.trimRight().split("\n");
  return all.skip(all.length > lines ? all.length - lines : 0).join("\n");
}
