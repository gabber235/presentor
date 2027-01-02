import "dart:convert";
import "dart:io";
import "dart:math";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/command_exception.dart";
import "package:presentor_cli/src/deck/deck_failure.dart";
import "package:presentor_cli/src/deck/deck_output.dart";
import "package:presentor_cli/src/deck/deck_report.dart";
import "package:presentor_cli/src/deck/graphics_card.dart";
import "package:presentor_cli/src/deck/hidden_app.dart";
import "package:presentor_cli/src/deck_options.dart";
import "package:presentor_cli/src/deck_request.dart";
import "package:presentor_cli/src/doctor/space_checks.dart";
import "package:presentor_cli/src/generate_command.dart";
import "package:presentor_cli/src/run_tool.dart";
import "package:presentor_cli/src/studio/studio_files.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_cli/src/test_start.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/host.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:presentor_timing/takes.dart";

/// Runs [asked] headless on the Flutter side, with the settings of the
/// talk's studio file, puts what it made in `build/deck/<talk>/<command>`
/// and returns its report.
///
/// Throws a [CommandException] when it cannot run, a [DeckFailure] when it
/// ran and failed, and a [StudioFileException] before it runs anything when
/// the talk's studio file cannot be read.
Future<DeckReport> deckRun(DeckRequest asked) async {
  final name = asked.command.name;
  var folder = TalksFolder.find();
  final root = folder.root;
  final snapshot = asked.take == null ? null : _snapshotOf(asked);
  if (snapshot != null) folder = TalksFolder.read(snapshot);
  final sketch = asked.sketch == null ? null : File(asked.sketch!).absolute;
  if (sketch != null && !sketch.existsSync()) {
    throw CommandException.usage("No sketch file ${sketch.path}");
  }
  final deck = sketch == null ? asked.deck : "sketch";
  if (deck == null && !asked.command.playsEveryTalk) {
    throw CommandException.usage(
      "deck $name needs a talk, such as presentor deck $name "
      "${folder.talks.firstOrNull?.id ?? "<talk>"}\n"
      "The talks are ${folder.talkIds}",
    );
  }
  final talk = deck == null || sketch != null ? null : folder.known(deck);
  if ((asked.command == DeckCommand.film || asked.film) && !await hasFfmpeg()) {
    throw CommandException(
      "deck $name makes its film with ffmpeg, which is not on the path. "
      "Install ffmpeg (for example with your package manager) and run it "
      "again.",
    );
  }
  final open = asked.take == null
      ? talk?.readStudio((store) => store.conflicts)
      : null;
  final launcher = snapshot == null
      ? await generate(folder)
      : folder.launcher ??
            (throw const CommandException("The recording has no launcher."));

  final hasDepth = talk != null
      ? folder.hasSpace(talk)
      : sketch != null && folder.sketchHasSpace(sketch);

  final output = DeckOutput(
    Directory(p.join(root, "build", "deck", deck ?? "every_talk")),
    name,
  );
  DeckRequest requestIn(Directory out, {String? film}) => asked.forRun(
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
    today: DateTime.now(),
    output: film,
    hasDepth: hasDepth,
  );
  final studioJob = _studioJob(asked, root);
  final work =
      studioJob ??
      (asked.resume
          ? _resumed(output, requestIn(output.results))
          : output.start());
  if (asked.command == DeckCommand.film && studioJob == null) {
    if (open?.filmNote case final note?) stderr.writeln(note);
  }
  try {
    final request = requestIn(
      work.folder,
      film: asked.command == DeckCommand.film
          ? work.placeFor(
              p.normalize(
                p.absolute(
                  asked.output ??
                      p.join(
                        output.results.path,
                        "$deck-${asked.themes.single}.mp4",
                      ),
                ),
              ),
            )
          : null,
    );
    await _run(
      request,
      work,
      launcher: launcher,
      talk: talk,
      isPinned: snapshot != null,
      log: output.log,
    );
    for (final frames in work.frames) {
      await frames._encoded(request.fps);
    }
    return work.finish();
  } on Object {
    final frames = work.frames.fold(
      0,
      (count, folder) => count + folder.listSync().length,
    );
    if (frames > 0) {
      stderr.writeln(
        "$frames film frames are kept; if the slide's code did not change, "
        "add --resume to go on from them.",
      );
    }
    work.abandon();
    rethrow;
  }
}

/// The folder with the sources the recording [asked] films was made with, or
/// `null` when it is filmed with the talk as it is now.
String? _snapshotOf(DeckRequest asked) {
  final take = asked.take!;
  final log = File(p.join(take, "take.jsonl"));
  if (!log.existsSync()) {
    throw CommandException.usage(
      "No recording in ${p.absolute(take)}: --take needs a folder that holds "
      "take.jsonl",
    );
  }
  try {
    final manifest = readTakeHeader(log._firstLine);
    if (manifest.talk != asked.deck) {
      throw FormatException(
        "it records ${manifest.talk}, not ${asked.deck}; name that talk",
      );
    }
    if (manifest.initial["sourceSnapshot"] != 1) return null;
    final snapshot = p.join(p.absolute(take), "source");
    verifyTakeSources(snapshot);
    return snapshot;
  } on FormatException catch (error) {
    throw CommandException.usage(
      "${log.absolute.path} cannot be filmed: ${error.message}",
    );
  }
}

extension on File {
  /// The first line, without reading the rest of a long recording.
  String get _firstLine {
    final file = openSync();
    final line = <int>[];
    try {
      while (true) {
        final chunk = file.readSync(1 << 16);
        final end = chunk.indexOf(0x0A);
        line.addAll(end < 0 ? chunk : chunk.sublist(0, end));
        if (end >= 0 || chunk.isEmpty) break;
      }
    } finally {
      file.closeSync();
    }
    return utf8.decode(line, allowMalformed: true).trimRight();
  }
}

/// The folder of the studio's export that asks for this run, which reads how
/// far it is there, or `null` when a person asks.
DeckWork? _studioJob(DeckRequest asked, String root) {
  final job = FilmJob.called(Platform.environment[FilmJob.variable] ?? "");
  if (asked.command != DeckCommand.film ||
      job == null ||
      asked.output == null ||
      p.basenameWithoutExtension(asked.output!) != job.name) {
    return null;
  }
  final folder = Directory(job.folderIn(root));
  if (folder.existsSync()) {
    throw const CommandException("The Studio export folder is already in use.");
  }
  return DeckWork.kept(folder);
}

DeckWork _resumed(DeckOutput output, DeckRequest request) {
  final question = jsonEncode(request.question);
  final work = output.resume((folder) {
    final file = File(p.join(folder.path, "request.json"));
    if (!file.existsSync()) return false;
    final earlier = DeckRequest.fromJson(
      jsonDecode(file.readAsStringSync()) as Map<String, Object?>,
    );
    return jsonEncode(earlier.question) == question;
  });
  if (work != null) return work;
  throw const CommandException.usage(
    "Nothing to resume: no interrupted film asked for the same. Run it again "
    "without --resume.",
  );
}

/// Runs [request], which is about [talk] if about one, in [work], or throws a
/// [DeckFailure] after writing the whole [log]. It runs in [launcher], which
/// knows every talk, or in the package of the talk when that is enough. With
/// [isPinned] the packages stay as they are.
Future<void> _run(
  DeckRequest request,
  DeckWork work, {
  required WorkspacePackage launcher,
  required Talk? talk,
  required bool isPinned,
  required File log,
}) async {
  work.request.writeAsStringSync(jsonEncode(request.toJson()));
  final shared = Directory(p.join(work.folder.path, FilmProgress.shared))
    ..createSync();
  final HiddenRun result;
  final String? reported;
  try {
    result =
        await _onCard(
          request,
          work,
          launcher: launcher,
          talk: talk,
          isPinned: isPinned,
        ) ??
        await _inTest(
          request,
          work,
          launcher: launcher,
          talk: talk,
          isPinned: isPinned,
        );
    final failed = File(p.join(shared.path, "failed"));
    reported = failed.existsSync() ? failed.readAsStringSync() : null;
  } finally {
    shared.deleteSync(recursive: true);
    if (request.take != null) {
      work.request.writeAsStringSync(
        jsonEncode(
          request.toJson()
            ..remove("take")
            ..remove("takeRevision"),
        ),
      );
    }
  }
  if (result.succeeded) return;
  log.replaceWithString(result.said);
  throw DeckFailure(
    request.command.name,
    DeckFailure.reasonIn(result.said, reported: reported),
    log: log,
  );
}

/// Runs [request] with `flutter test`, which draws with the processor.
Future<HiddenRun> _inTest(
  DeckRequest request,
  DeckWork work, {
  required WorkspacePackage launcher,
  required Talk? talk,
  required bool isPinned,
}) async {
  final own = talk != null && !isPinned && talk._playsAlone(request.command)
      ? talk.package
      : null;
  final package = own ?? launcher;
  final start = TestStart(package.path);
  final entries = [
    for (var worker = 0; worker < deckWorkers(request); worker++)
      _writeEntry(
        package,
        request.sketch,
        name: "deck_tool_${pid}_${worker}_test",
        talks: _talksFor(launcher, talk, isAlone: isPinned || own != null),
        write: (file, {required imports, required decks}) => start.writeTest(
          file,
          command: "deck",
          imports: imports,
          body:
              "runDeckTool($decks, request: ${work.request.path.asDartString}, "
              "worker: $worker);",
        ),
      ),
  ];
  final flutter = HostProgram.flutter();
  try {
    final result = await flutter.found(
      () => start.run(
        () => flutter.run([
          "test",
          if (isPinned) "--no-pub",
          for (final entry in entries) entry.path,
          if (request.hasDepth) ...spaceTestFlags,
          "--concurrency=${entries.length}",
          "--reporter=expanded",
        ], folder: package.path),
      ),
    );
    return (
      succeeded: result.exitCode == 0,
      said: "${result.stdout}\n${result.stderr}",
    );
  } finally {
    for (final entry in entries) {
      entry.deleteSync();
    }
  }
}

/// Runs [request] in an app on the graphics card when it draws 3D, or returns
/// null when it does not or there is no card, which it says.
Future<HiddenRun?> _onCard(
  DeckRequest request,
  DeckWork work, {
  required WorkspacePackage launcher,
  required Talk? talk,
  required bool isPinned,
}) async {
  if (!request.hasDepth || !request.command.draws || isPinned) return null;
  GraphicsCard? card;
  File? entry;
  try {
    card = await GraphicsCard.find();
    final app = await HiddenApp(launcher).built();
    entry = _writeEntry(
      launcher,
      request.sketch,
      name: "deck_app_$pid",
      talks: _talksFor(launcher, talk, isAlone: false),
      write: (file, {required imports, required decks}) =>
          file.writeAsStringSync("""
// Generated by `presentor deck` for one run.
$imports

void main() => runDeckToolOnCard($decks, request: ${work.request.path.asDartString});
"""),
    );
    final ended = File(
      p.join(work.folder.path, FilmProgress.shared, FilmProgress.ended),
    );
    return await app.run(
      entry,
      launcher: launcher,
      card: card,
      isDone: () =>
          switch (ended.existsSync() ? ended.readAsStringSync() : "") {
            "" => null,
            final end => end == "succeeded",
          },
    );
  } on NoCard catch (error) {
    stderr.writeln(
      "Drawing 3D without the graphics card, which is slow: ${error.reason}.",
    );
    return null;
  } finally {
    entry?.deleteSync();
    await card?.close();
  }
}

/// The import that gives a run its talks: every one that [launcher] knows, or
/// only [talk].
String _talksFor(
  WorkspacePackage launcher,
  Talk? talk, {
  required bool isAlone,
}) => talk != null && isAlone
    ? talksSource([talk])
    : 'import "package:${launcher.name}/talks.g.dart";';

extension on Directory {
  /// Turns the film frames in it into an mp4 of its name next to it and
  /// removes them.
  Future<void> _encoded(int fps) async {
    final result = await Process.run("ffmpeg", [
      ...["-y", "-loglevel", "error", "-framerate", "$fps"],
      ...["-i", p.join(path, "f%05d.png")],
      ...["-vf", "pad=ceil(iw/2)*2:ceil(ih/2)*2", "-pix_fmt", "yuv420p"],
      p.setExtension(path, ".mp4"),
    ]);
    if (result.exitCode != 0) {
      throw CommandException(
        "ffmpeg could not make the film of $path: ${result.stderr}",
      );
    }
    deleteSync(recursive: true);
  }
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
/// and a film's encoders need cores too. A film with 3D has one: its light goes
/// on from frame to frame, so every process draws them all, and three took
/// twice as long as one. Never more than the slides it names, unless it films
/// their stages, and one for a command that cannot be shared.
int deckWorkers(DeckRequest request, {int? cores}) {
  if (!request.command.shares) return 1;
  final most =
      request.jobs ??
      (request.command == DeckCommand.film && request.hasDepth
          ? 1
          : ((cores ?? Platform.numberOfProcessors) ~/ 2).clamp(1, 6));
  final slides = request.slides;
  if (request.film) return most;
  if (slides == null || slides.any((slide) => slide is! int)) return most;
  return min(most, slides.length);
}

extension on Talk {
  /// Whether [command] can run in the package of this talk. A timeline can: it
  /// plays the script and draws nothing, while the pictures and fonts of a talk
  /// have another name in its own package. The libraries of the launcher, such as
  /// the one that plays sound, are not built for it then, which takes minutes the
  /// first time.
  bool _playsAlone(DeckCommand command) =>
      command == DeckCommand.timeline &&
      package.devDependencies.contains("presentor_test");
}

/// Writes the Dart file [name] of a run inside [package] with [write]. It gets
/// the [talks] that this source gives, and the [sketch] when there is one. Each
/// run gets its own files, so runs side by side do not overwrite each other's.
///
/// The path of the request is in the file and not a `--dart-define`: Flutter
/// keeps a compiled copy of the talks per set of defines, so a path of its
/// own per run would compile every talk from nothing each time.
File _writeEntry(
  WorkspacePackage package,
  String? sketch, {
  required String name,
  required String talks,
  required void Function(
    File file, {
    required String imports,
    required String decks,
  })
  write,
}) {
  final dir = Directory(p.join(package.path, "build", "deck_tool"))
    ..createSync(recursive: true);
  final sketchImport = sketch == null
      ? ""
      : 'import "${Uri.file(sketch)}" as sketch_file;\n';
  final sketchDeck = sketch == null
      ? ""
      : ', "sketch": sketchDeck(sketch_file.sketch)';
  final entry = File(p.join(dir.path, "$name.dart"));
  write(
    entry,
    imports:
        'import "package:presentor_test/presentor_test.dart";\n'
        "$sketchImport$talks",
    decks: "{...talks$sketchDeck}",
  );
  return entry;
}
