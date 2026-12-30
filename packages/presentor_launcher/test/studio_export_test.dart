import "dart:async";
import "dart:io";

import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/takes.dart";
import "package:presentor_cli/presentor_cli.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";
import "package:presentor_launcher/src/studio/studio_export.dart";
import "package:presentor_launcher/src/studio/studio_export_io.dart";
import "package:presentor_launcher/src/studio/studio_export_none.dart" as web;
import "package:presentor_launcher/src/studio/studio_session.dart";
import "package:presentor_launcher/src/studio/take_store_io.dart";
import "package:presentor_launcher/src/studio_live_io.dart";
import "package:presentor_studio/presentor_studio.dart";

import "studio_fakes.dart";

final _height = Signal.constant(0.0, debugLabel: "export_height");

class _SampleSlide extends Slide {
  const _SampleSlide();

  @override
  String get id => "Sample";

  @override
  Widget build(BuildContext context) => const Center(child: Text("sample"));

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("intro", (ref) sync* {
      yield ref.beat("fade", 800.ms, (time) => _height(1.0, time));
    });
  }
}

const _sampleDeck = Deck(
  title: "Sample talk",
  slides: [_SampleSlide()],
  designSize: Size(1920, 1080),
);

class _HeldFile implements StudioFile {
  _HeldFile(this._inner) {
    _inner.events.listen((event) {
      if (holding) {
        _held.add(event);
      } else {
        _events.add(event);
      }
    }, onDone: _events.close);
  }

  final StudioFile _inner;
  final _events = StreamController<StudioFileEvent>.broadcast(sync: true);
  final _held = <StudioFileEvent>[];
  bool holding = false;

  void release() {
    holding = false;
    for (final event in [..._held]) {
      _events.add(event);
    }
    _held.clear();
  }

  @override
  String get folder => _inner.folder;

  @override
  AudioFolders get folders => _inner.folders;

  @override
  SoundLibrary get library => _inner.library;

  @override
  StudioRows get rows => _inner.rows;

  @override
  Stream<StudioFileEvent> get events => _events.stream;

  @override
  void apply(StudioChange change) => _inner.apply(change);

  @override
  StudioFileBroken? get broken => _inner.broken;

  @override
  Future<void> repair() => _inner.repair();

  @override
  Future<StudioSound> measure(String path, {required String name}) =>
      _inner.measure(path, name: name);

  @override
  Future<void> addToLibrary(StudioSound sound, String path, {String? group}) =>
      _inner.addToLibrary(sound, path, group: group);

  @override
  String takePath() => _inner.takePath();

  @override
  void discardTake(String path) => _inner.discardTake(path);

  @override
  Future<void> close() => _inner.close();
}

class _ControlledJob implements StudioExportJob {
  _ControlledJob({this.cancelGate});

  final Completer<void>? cancelGate;
  final controller = StreamController<StudioExportEvent>.broadcast();
  bool cancelled = false;

  @override
  Stream<StudioExportEvent> get events => controller.stream;

  @override
  Future<void> cancel() async {
    cancelled = true;
    if (cancelGate case final gate?) await gate.future;
    if (!controller.isClosed) {
      controller.add(const StudioExportCancelled());
      await controller.close();
    }
  }
}

class _FakeRunner implements StudioExportRunner {
  _FakeRunner({Set<String>? existingFiles, this.pickedPath, this.cancelGate})
    : existingFiles = existingFiles ?? <String>{};

  @override
  bool get supported => true;

  @override
  String? get unsupportedReason => null;

  final Set<String> existingFiles;
  final String? pickedPath;
  final Completer<void>? cancelGate;
  final started = <StudioExportRequest>[];
  final revealed = <String>[];
  bool cannotOpen = false;
  final jobs = <_ControlledJob>[];

  @override
  Future<String?> pickOutputPath({required String currentPath}) async =>
      pickedPath;

  @override
  String defaultOutputPath({
    required String talkId,
    required String workspacePath,
    StudioExportFormat format = StudioExportFormat.mp4,
  }) => "$workspacePath/exports/$talkId${format.extension}";

  @override
  String resolveOutputPath(String rawPath, {required String workspacePath}) {
    final trimmed = rawPath.trim();
    if (trimmed.isEmpty) return "";
    if (trimmed.startsWith("/")) return trimmed;
    return "$workspacePath/$trimmed";
  }

  @override
  String displayPath(String path) => path;

  @override
  bool fileExists(String path) => existingFiles.contains(path);

  @override
  bool isDirectory(String path) => false;

  @override
  StudioExportJob start(StudioExportRequest request) {
    started.add(request);
    final job = _ControlledJob(cancelGate: cancelGate);
    jobs.add(job);
    return job;
  }

  @override
  Future<void> revealInFileManager(String path) async {
    if (cannotOpen) throw const ProcessException("xdg-open", []);
    revealed.add(path);
  }

  @override
  String get revealActionLabel => "Show in Finder";
}

class _StudioFixture {
  _StudioFixture({bool includeWorkspace = true})
    : root = Directory.systemTemp.createTempSync("studio_export_test") {
    final talkDir = Directory("${root.path}/talks/sample_talk")
      ..createSync(recursive: true);
    final db = "${talkDir.path}/studio.db";
    StudioStore.create(db).close();
    files = StudioFiles({"sample_talk": db}, background: false, every: null);
    heldFile = _HeldFile(files.writerOf("sample_talk"));
    controller = StudioController(
      deck: _sampleDeck,
      session: StudioSession(
        file: heldFile,
        takes: FileTakeStore("${root.path}/local takes"),
        audio: const SilentStudioAudio(),
        recorder: const SilentRecorder(),
        talkId: includeWorkspace ? "sample_talk" : null,
        workspacePath: includeWorkspace ? root.path : null,
      ),
    );
  }

  final Directory root;
  late final StudioFiles files;
  late final _HeldFile heldFile;
  late final StudioController controller;

  String get workspacePath => root.path;

  /// Has the file hold the first of [holds] for the only stage of the talk,
  /// with all of them open to choose.
  void leaveHolds(List<Duration> holds) {
    final store = StudioStore.open("${root.path}/talks/sample_talk/studio.db");
    final hold = StudioSetting.hold.on("Sample/intro");
    StudioConflict among(List<Object?> versions) => StudioConflict.between(
      versions,
      table: StudioTable.settings.name,
      key: ["Sample/intro", StudioSetting.hold.name],
      base: null,
      column: SettingField.value.columnName,
    );
    final versions = <Object?>[];
    for (final length in holds.reversed) {
      store.apply(StudioChange([RowEdit.cell(hold, length)]));
      versions.insert(0, among(const [null, null]).heldIn(store.rows));
    }
    final open = among(versions);
    store
      ..apply(
        StudioChange([RowEdit(StudioTable.conflicts, open.spot, open.toRow())]),
      )
      ..close();
    files.look();
  }

  Future<void> dispose() async {
    heldFile.release();
    await controller.end();
    files.dispose();
    if (root.existsSync()) root.deleteSync(recursive: true);
  }
}

Future<void> _openExportDialog(
  WidgetTester tester, {
  required StudioController studio,
  required StudioExportRunner runner,
  Brightness brightness = Brightness.light,
  bool take = false,
}) async {
  await tester.binding.setSurfaceSize(const Size(1280, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(brightness: brightness),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              onPressed: () => unawaited(
                showStudioExport(context, studio, runner: runner, take: take),
              ),
              child: const Text("Open Export"),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text("Open Export"));
  await tester.pumpAndSettle();
}

void main() {
  group("StudioExportRequest and validation", () {
    test("cliArguments match presentor deck film parser", () {
      for (final theme in StudioExportTheme.values) {
        for (final fps in studioExportFrameRates) {
          for (final ext in [".mp4", ".mkv"]) {
            final request = StudioExportRequest(
              talkId: "intro",
              workspacePath: "/tmp/talks",
              outputPath: "/tmp/out/intro$ext",
              fps: fps,
              theme: theme,
            );
            expect(
              request.cliArguments.first,
              "deck",
              reason: "the CLI command must start with the deck subcommand",
            );
            final parsed = DeckRequest.parse(
              request.cliArguments.skip(1).toList(),
            );
            expect(
              parsed.command,
              DeckCommand.film,
              reason: "the subcommand must parse as DeckCommand.film",
            );
            expect(
              parsed.deck,
              "intro",
              reason: "the talk id must parse as the deck target",
            );
            expect(parsed.themes, [
              theme.cliValue,
            ], reason: "the chosen theme must parse cleanly");
            expect(
              parsed.fps,
              fps,
              reason: "every offered frame rate must be accepted by deck film",
            );
            expect(
              parsed.output,
              "/tmp/out/intro$ext",
              reason: "the output path must be forwarded verbatim",
            );
            expect(
              parsed.json,
              isTrue,
              reason: "the CLI should emit structured JSON on stdout",
            );
          }
        }
      }
    });

    test("cliArguments encode audio lanes and range for DeckRequest.parse", () {
      final subset = StudioExportRequest(
        talkId: "intro",
        workspacePath: "/tmp/talks",
        outputPath: "/tmp/out/clip.mp4",
        audioLanes: const {StudioAudioLane.voice, StudioAudioLane.music},
        range: (start: 250.ms, end: 1250.ms),
      );
      final parsedSubset = DeckRequest.parse(
        subset.cliArguments.skip(1).toList(),
      );
      expect(parsedSubset.audio, {
        "voice",
        "music",
      }, reason: "selected audio lanes must parse into DeckRequest.audio");
      expect(parsedSubset.range, (
        start: 250.ms,
        end: 1250.ms,
      ), reason: "selected range must parse into DeckRequest.range");

      final frame = subset.copyWith(
        range: () => (start: Duration.zero, end: 1.frames),
      );
      expect(
        DeckRequest.parse(frame.cliArguments.skip(1).toList()).range,
        frame.range,
        reason:
            "A frame at 60 fps must survive the round trip through CLI arguments",
      );

      final muted = subset.copyWith(
        audioLanes: const <StudioAudioLane>{},
        range: () => null,
      );
      final parsedMuted = DeckRequest.parse(
        muted.cliArguments.skip(1).toList(),
      );
      expect(
        parsedMuted.audio,
        isEmpty,
        reason: "empty audio lane selection must pass --audio none",
      );
      expect(
        parsedMuted.range,
        isNull,
        reason: "clearing range must omit --range",
      );
    });

    test("validates output path, extension, directories, and fps", () {
      expect(
        validateStudioExportInput(outputPath: "", fps: 60),
        isNotNull,
        reason: "an empty output path must be rejected",
      );
      expect(
        validateStudioExportInput(outputPath: "/tmp/out", fps: 60),
        contains(".mp4"),
        reason: "a path without .mp4 or .mkv must be rejected",
      );
      expect(
        validateStudioExportInput(
          outputPath: "/tmp/out.mp4",
          fps: 60,
          isExistingDirectory: true,
        ),
        contains("folder"),
        reason: "an existing directory must be rejected as an output file",
      );
      expect(
        validateStudioExportInput(outputPath: "/tmp/out.mp4", fps: 24),
        contains("divide 60"),
        reason: "frame rates that do not divide 60 must be rejected",
      );
      expect(
        validateStudioExportInput(outputPath: "/tmp/out.mkv", fps: 30),
        isNull,
        reason: "valid .mkv paths and 60-divisor frame rates must pass",
      );
    });

    test("nextAvailableExportPath picks the next free numbered sibling", () {
      final taken = {"/out/talk.mp4", "/out/talk-2.mp4"};
      expect(
        nextAvailableExportPath("/out/talk.mp4", exists: taken.contains),
        "/out/talk-3.mp4",
        reason: "should skip already taken numbered suffixes",
      );
      expect(
        nextAvailableExportPath("/out/talk-2.mp4", exists: taken.contains),
        "/out/talk-3.mp4",
        reason: "should increment an existing trailing number cleanly",
      );
    });

    test("withStudioExportFormat switches between mp4 and mkv", () {
      expect(
        withStudioExportFormat("/out/talk.mp4", StudioExportFormat.mkv),
        "/out/talk.mkv",
        reason: "switching to MKV replaces the .mp4 suffix",
      );
      expect(
        withStudioExportFormat("/out/talk.MKV", StudioExportFormat.mp4),
        "/out/talk.mp4",
        reason: "switching to MP4 replaces uppercase .MKV case-insensitively",
      );
    });

    test("parseStudioExportReport reads what the renderer wrote", () {
      const report = """
{"film":"/tmp/intro.mp4","theme":"dark","fps":30,"frames":90,"seconds":3.0,"audio":{"events":[{},{}],"cut":[{"clip":"bgm","key":"Intro/one","cutMs":250,"where":"end"}]}}
""";
      final result = parseStudioExportReport(
        report,
        fallbackOutputPath: "/fallback.mp4",
        fallbackFps: 60,
        fallbackTheme: StudioExportTheme.light,
      );
      expect(
        result.outputPath,
        "/tmp/intro.mp4",
        reason: "should read the reported output path from JSON",
      );
      expect(
        result.theme,
        StudioExportTheme.dark,
        reason: "should read the reported theme from JSON",
      );
      expect(
        result.fps,
        30,
        reason: "should read the reported frame rate from JSON",
      );
      expect(
        result.frames,
        90,
        reason: "should read the rendered frame count from JSON",
      );
      expect(
        result.audioClipCount,
        2,
        reason: "should count mixed audio clips from JSON",
      );
      expect(
        result.audioCuts.length,
        1,
        reason: "should preserve reported audio cut warnings",
      );
    });
  });

  test("the time left follows how fast the frames are drawn lately", () {
    final pace = StudioExportPace();
    expect(
      [pace.leftAt(100.seconds, 0, 6000), pace.leftAt(102.seconds, 40, 6000)],
      [null, null],
      reason: "two seconds of drawing are too few to say anything",
    );
    expect(
      pace.leftAt(110.seconds, 200, 6000),
      290.seconds,
      reason:
          "20 frames a second leave 5800 frames for 290 seconds, however "
          "long the compiling before it took",
    );
    for (var second = 111; second <= 200; second++) {
      pace.leftAt(second.seconds, 200 + (second - 110) * 10, 6000);
    }
    expect(
      pace.leftAt(201.seconds, 1110, 6000),
      489.seconds,
      reason: "a computer that got slower should raise what is left",
    );
    expect(
      [
        30.seconds,
        90.seconds,
        35.minutes,
        60.minutes,
        95.minutes,
      ].map(formatExportLeft),
      [
        "Less than a minute left",
        "About 2 min left",
        "About 35 min left",
        "About 1 h left",
        "About 1 h 35 min left",
      ],
      reason: "an estimate should not look more exact than it is",
    );
  });

  group("DesktopStudioExportRunner and process integration", () {
    late Directory temp;

    setUp(() => temp = Directory.systemTemp.createTempSync("export_runner"));
    tearDown(() {
      if (temp.existsSync()) temp.deleteSync(recursive: true);
    });

    test("resolves local workspace CLI when submodule and config exist", () {
      File("${temp.path}/.dart_tool/package_config.json")
        ..createSync(recursive: true)
        ..writeAsStringSync('{"packages":[{"name":"presentor_cli"}]}');
      final localCli = File(
        "${temp.path}/presentor/packages/presentor_cli/bin/presentor.dart",
      )..createSync(recursive: true);
      final pinnedDart = File("${temp.path}/.devenv/flutter/bin/dart")
        ..createSync(recursive: true);
      final profileBin = Directory("${temp.path}/.devenv/profile/bin")
        ..createSync(recursive: true);

      final runner = DesktopStudioExportRunner(
        operatingSystem: "macos",
        environment: {"HOME": temp.path, "PATH": "/usr/bin"},
      );
      final command = runner.resolveCommand(
        StudioExportRequest(
          talkId: "intro",
          workspacePath: temp.path,
          outputPath: "${temp.path}/intro.mp4",
          fps: 30,
          theme: StudioExportTheme.dark,
        ),
      );

      expect(
        command.executable,
        pinnedDart.path,
        reason: "should use the workspace's pinned Dart binary when present",
      );
      expect(command.arguments, [
        "run",
        "--packages=${temp.path}/.dart_tool/package_config.json",
        localCli.path,
        "deck",
        "film",
        "intro",
        "--theme",
        "dark",
        "--fps",
        "30",
        "--output",
        "${temp.path}/intro.mp4",
        "--json",
      ], reason: "should run the workspace CLI with exact deck film arguments");
      expect(
        command.workingDirectory,
        temp.absolute.path,
        reason: "workingDirectory must be the talks folder root",
      );
      expect(
        command.environment["PRESENTOR_FOLDER"],
        temp.absolute.path,
        reason: "PRESENTOR_FOLDER must point to the talks folder root",
      );
      expect(
        command.environment["PATH"],
        "${temp.path}/.devenv/flutter/bin:${profileBin.path}:/usr/bin",
        reason:
            "pinned flutter bin and devenv profile bin should be prepended to PATH",
      );
    });

    test(
      "uses submodule package_config when root omits presentor_cli and falls back safely",
      () {
        File("${temp.path}/.dart_tool/package_config.json")
          ..createSync(recursive: true)
          ..writeAsStringSync('{"packages":[{"name":"other"}]}');
        final localCli = File(
          "${temp.path}/presentor/packages/presentor_cli/bin/presentor.dart",
        )..createSync(recursive: true);
        final subConfig =
            File("${temp.path}/presentor/.dart_tool/package_config.json")
              ..createSync(recursive: true)
              ..writeAsStringSync('{"packages":[{"name":"presentor_cli"}]}');
        final binDir = Directory("${temp.path}/bin")..createSync();
        final presentorBin = File("${binDir.path}/presentor")..createSync();

        final runner = DesktopStudioExportRunner(
          operatingSystem: "linux",
          environment: {"HOME": temp.path, "PATH": binDir.path},
        );
        final withSubConfig = runner.resolveCommand(
          StudioExportRequest(
            talkId: "intro",
            workspacePath: temp.path,
            outputPath: "${temp.path}/intro.mp4",
          ),
        );
        expect(
          withSubConfig.arguments,
          contains("--packages=${subConfig.path}"),
          reason:
              "should use submodule package_config when root config omits presentor_cli",
        );
        expect(
          withSubConfig.arguments,
          contains(localCli.path),
          reason: "should invoke the submodule CLI script",
        );

        subConfig.writeAsStringSync("not valid json");
        final fallback = runner.resolveCommand(
          StudioExportRequest(
            talkId: "intro",
            workspacePath: temp.path,
            outputPath: "${temp.path}/intro.mp4",
          ),
        );
        expect(
          fallback.executable,
          presentorBin.path,
          reason:
              "should fall back to presentor on PATH when no config resolves presentor_cli",
        );
      },
    );

    test(
      "resolves Windows dart.exe without shell and the program of dart install",
      () {
        File("${temp.path}/.dart_tool/package_config.json")
          ..createSync(recursive: true)
          ..writeAsStringSync('{"packages":[{"name":"presentor_cli"}]}');
        File(
          "${temp.path}/presentor/packages/presentor_cli/bin/presentor.dart",
        ).createSync(recursive: true);
        final bundledDart = File(
          "${temp.path}/.devenv/flutter/bin/cache/dart-sdk/bin/dart.exe",
        )..createSync(recursive: true);
        File(
          "${temp.path}/.devenv/flutter/bin/dart.bat",
        ).createSync(recursive: true);

        final winNative = DesktopStudioExportRunner(
          operatingSystem: "windows",
          environment: {"USERPROFILE": temp.path, "PATH": ""},
        );
        final nativeCommand = winNative.resolveCommand(
          StudioExportRequest(
            talkId: "intro",
            workspacePath: temp.path,
            outputPath: "${temp.path}/intro.mp4",
          ),
        );
        expect(
          nativeCommand.executable,
          bundledDart.path,
          reason: "should prefer Flutter's native dart.exe on Windows",
        );
        expect(
          nativeCommand.runInShell,
          isFalse,
          reason:
              "native dart.exe must run without cmd.exe shell interpolation",
        );

        bundledDart.deleteSync();
        final batCommand = winNative.resolveCommand(
          StudioExportRequest(
            talkId: "intro",
            workspacePath: temp.path,
            outputPath: "${temp.path}/intro.mp4",
          ),
        );
        expect(
          batCommand.executable,
          "dart",
          reason: "should leave finding dart.bat on the path to the shell",
        );
        expect(
          batCommand.runInShell,
          isTrue,
          reason: "dart.bat requires runInShell on Windows",
        );

        File("${temp.path}/.dart_tool/package_config.json").deleteSync();
        final localAppData = Directory("${temp.path}/localappdata")
          ..createSync();
        final program = File("${temp.path}/bundle/presentor.exe")
          ..createSync(recursive: true);
        File("${localAppData.path}/Dart/install/bin/presentor.bat")
          ..createSync(recursive: true)
          ..writeAsStringSync('@ECHO OFF\r\n"${program.path}" %*\r\n');

        final installed =
            DesktopStudioExportRunner(
              operatingSystem: "windows",
              environment: {
                "USERPROFILE": temp.path,
                "LOCALAPPDATA": localAppData.path,
                "PATH": "",
              },
            ).resolveCommand(
              StudioExportRequest(
                talkId: "intro",
                workspacePath: temp.path,
                outputPath: "${temp.path}/intro.mp4",
              ),
            );
        expect(
          installed.executable,
          program.path,
          reason: "an app without a path should find what dart install made",
        );
        expect(
          installed.runInShell,
          isFalse,
          reason: "presentor.exe should run without shell interpolation",
        );
      },
    );

    test("revealInFileManager reports missing file manager helpers", () async {
      final calls = <(String, List<String>)>[];
      final linuxRunner = DesktopStudioExportRunner(
        operatingSystem: "linux",
        runProcess: (executable, arguments) {
          calls.add((executable, arguments));
          throw ProcessException(executable, arguments, "No such file", 2);
        },
      );
      await expectLater(
        linuxRunner.revealInFileManager("${temp.path}/video.mp4"),
        throwsA(isA<ProcessException>()),
        reason: "The dialog needs to know when the helper is missing",
      );
      expect(
        calls.single.$1,
        "xdg-open",
        reason: "Linux reveal should invoke xdg-open",
      );
      expect(calls.single.$2, [
        temp.path,
      ], reason: "Linux reveal should open the parent folder");

      final existing = File("${temp.path}/clip.mp4")..writeAsStringSync("ok");
      calls.clear();
      final winRunner = DesktopStudioExportRunner(
        operatingSystem: "windows",
        runProcess: (executable, arguments) async {
          calls.add((executable, arguments));
          return ProcessResult(0, 0, "", "");
        },
      );
      await winRunner.revealInFileManager(existing.path);
      expect(
        calls.single.$1,
        "explorer",
        reason: "Windows reveal should invoke explorer",
      );
      expect(calls.single.$2, [
        "/select,${existing.path}",
      ], reason: "Windows reveal should select an existing file in explorer");
    });

    test("resolves presentor from PATH when no local CLI exists", () {
      final binDir = Directory("${temp.path}/bin")..createSync();
      final presentorExe = File("${binDir.path}/presentor")..createSync();
      final runner = DesktopStudioExportRunner(
        environment: {"HOME": temp.path, "PATH": binDir.path},
      );
      final command = runner.resolveCommand(
        StudioExportRequest(
          talkId: "intro",
          workspacePath: temp.path,
          outputPath: "${temp.path}/intro.mp4",
        ),
      );

      expect(
        command.executable,
        presentorExe.path,
        reason: "should locate presentor on PATH for standard talks folders",
      );
      expect(command.arguments.take(3).toList(), [
        "deck",
        "film",
        "intro",
      ], reason: "should pass deck film <talkId> directly to presentor");
    });

    test("refuses to overwrite existing file without consent", () async {
      final output = File("${temp.path}/existing.mp4")
        ..writeAsStringSync("keep me");
      var started = false;
      final runner = DesktopStudioExportRunner(
        startProcess: (command) async {
          started = true;
          throw StateError("should not spawn");
        },
      );

      final job = runner.start(
        StudioExportRequest(
          talkId: "intro",
          workspacePath: temp.path,
          outputPath: output.path,
        ),
      );
      final events = await job.events.toList();

      expect(
        started,
        isFalse,
        reason: "process must not start when overwrite is not confirmed",
      );
      expect(
        events.single,
        isA<StudioExportFailed>().having(
          (e) => e.requiresOverwriteConsent,
          "requiresOverwriteConsent",
          isTrue,
        ),
        reason: "runner must signal that overwrite consent is required",
      );
      expect(
        output.readAsStringSync(),
        "keep me",
        reason: "existing file contents must remain untouched",
      );
    });

    test(
      "Windows batch launchers reject shell characters before starting",
      () async {
        final runner = DesktopStudioExportRunner(
          operatingSystem: "windows",
          environment: {"PATH": ""},
          startProcess: (_) =>
              throw StateError("The batch launcher must not start"),
        );
        final events = await runner
            .start(
              StudioExportRequest(
                talkId: "intro",
                workspacePath: temp.path,
                outputPath: "A&B/talk.mp4",
              ),
            )
            .events
            .toList();
        expect(
          events.single,
          isA<StudioExportFailed>().having(
            (e) => e.message,
            "reason",
            contains("Windows batch"),
          ),
          reason: "Shell parsing must never change the selected destination",
        );
      },
    );

    test("an empty render never replaces the existing movie", () async {
      final original = File("${temp.path}/movie.mp4")
        ..writeAsStringSync("original");
      final runner = DesktopStudioExportRunner(
        startProcess: (command) {
          File(
            command.arguments[command.arguments.indexOf("--output") + 1],
          ).createSync();
          return Process.start("dart", ["--version"]);
        },
      );
      final job = runner.start(
        StudioExportRequest(
          talkId: "intro",
          workspacePath: temp.path,
          outputPath: original.path,
          overwriteConfirmed: true,
        ),
      );
      expect(
        await job.events.last,
        isA<StudioExportFailed>(),
        reason: "A successful exit with no frames is a failed export",
      );
      expect(
        original.readAsStringSync(),
        "original",
        reason: "The previous video must stay intact",
      );
    });

    test(
      "runs a real child process, tracks milestones, and parses JSON",
      () async {
        final script = File("${temp.path}/fake_cli.dart")
          ..writeAsStringSync(r"""
import "dart:convert";
import "dart:io";

Future<void> main(List<String> args) async {
  final outIndex = args.indexOf("--output");
  final output = File(args[outIndex + 1]);
  final progress=File("build/studio_exports/${Platform.environment["PRESENTOR_STUDIO_JOB"]}/progress.json");
  progress.parent.createSync(recursive:true);
  File("${progress.parent.path}/shared/stretch_00000.mp4").createSync(recursive:true);
  progress.writeAsStringSync(jsonEncode({"step":"drawing","frame":30,"total":120}));
  output.writeAsBytesSync(List<int>.filled(2048, 7));
  await Future<void>.delayed(const Duration(milliseconds: 90));
  progress.writeAsStringSync(jsonEncode({"step":"finishing","frame":0,"total":0}));
  await Future<void>.delayed(const Duration(milliseconds: 90));
  File("${progress.parent.path}/report.json").writeAsStringSync(jsonEncode({
    "film": output.path,
    "theme": "light",
    "fps": 60,
    "frames": 120,
    "seconds": 2.0,
  }));
}
""");
        final output = File("${temp.path}/movie.mp4");
        ResolvedExportCommand? captured;
        final runner = DesktopStudioExportRunner(
          pollInterval: 30.ms,
          startProcess: (command) {
            captured = command;
            return Process.start(
              "dart",
              [script.path, ...command.arguments],
              workingDirectory: command.workingDirectory,
              environment: command.environment,
            );
          },
        );

        final job = runner.start(
          StudioExportRequest(
            talkId: "intro",
            workspacePath: temp.path,
            outputPath: "movie.mp4",
          ),
        );
        final events = await job.events.toList();

        expect(
          captured?.workingDirectory,
          temp.absolute.path,
          reason: "real child process must run in the talks workspace folder",
        );
        expect(
          events.whereType<StudioExportProgress>().map((e) => e.phase),
          containsAll([
            StudioExportPhase.preparing,
            StudioExportPhase.rendering,
            StudioExportPhase.finishing,
          ]),
          reason: "each step the renderer writes should be told",
        );
        expect(
          events.whereType<StudioExportProgress>().map((e) => e.fraction),
          contains(.25),
          reason: "The progress bar counts rendered frames for this output",
        );
        final done = events.last as StudioExportSucceeded;
        expect(
          Directory("${temp.path}/build/studio_exports").listSync(),
          isEmpty,
          reason:
              "A render should leave nothing in its own folder, nor what a "
              "killed renderer leaves of its shared work",
        );
        expect(
          done.outputPath,
          output.absolute.path,
          reason: "relative output paths should resolve against workspacePath",
        );
        expect(
          done.frames,
          120,
          reason: "frame count from JSON report should be returned",
        );
        expect(
          done.fileSizeBytes,
          2048,
          reason: "written file size should be measured from disk",
        );
      },
    );

    test("keeps only the end of what a talkative renderer prints", () async {
      final script = File("${temp.path}/talkative.dart")
        ..writeAsStringSync(r"""
import "dart:io";

void main(List<String> args) {
  for (var line = 0; line < 5000; line++) stdout.writeln("line $line");
  File(args[args.indexOf("--output") + 1]).createSync(recursive: true);
}
""");
      final events =
          await DesktopStudioExportRunner(
                startProcess: (command) => Process.start("dart", [
                  script.path,
                  ...command.arguments,
                ], workingDirectory: command.workingDirectory),
              )
              .start(
                StudioExportRequest(
                  talkId: "intro",
                  workspacePath: temp.path,
                  outputPath: "talkative.mp4",
                ),
              )
              .events
              .toList();
      final told = (events.last as StudioExportFailed).details!.split("\n");
      expect(
        (told.length, told.last),
        (200, "line 4999"),
        reason: "a long render should not fill the launcher with its log",
      );
    });

    test("surfaces non-zero exit stderr and supports cancellation", () async {
      final failScript = File("${temp.path}/fail_cli.dart")
        ..writeAsStringSync("""
import "dart:io";

void main() {
  stderr.writeln(
    "deck film pipes its frames to ffmpeg, which is not on PATH.",
  );
  exit(69);
}
""");
      final failRunner = DesktopStudioExportRunner(
        startProcess: (command) => Process.start("dart", [
          failScript.path,
        ], workingDirectory: command.workingDirectory),
      );
      final failEvents = await failRunner
          .start(
            StudioExportRequest(
              talkId: "intro",
              workspacePath: temp.path,
              outputPath: "${temp.path}/out.mp4",
            ),
          )
          .events
          .toList();
      expect(
        failEvents.last,
        isA<StudioExportFailed>()
            .having((e) => e.exitCode, "exitCode", 69)
            .having((e) => e.message, "message", contains("ffmpeg")),
        reason: "missing ffmpeg stderr should be surfaced clearly",
      );

      final slowScript = File("${temp.path}/slow_cli.dart")
        ..writeAsStringSync("""
import "dart:io";

Future<void> main() async {
  stdout.writeln("started");
  await Future<void>.delayed(const Duration(seconds: 30));
}
""");
      final cancelRunner = DesktopStudioExportRunner(
        startProcess: (command) => Process.start("dart", [
          slowScript.path,
        ], workingDirectory: command.workingDirectory),
      );
      final job = cancelRunner.start(
        StudioExportRequest(
          talkId: "intro",
          workspacePath: temp.path,
          outputPath: "${temp.path}/slow.mp4",
        ),
      );
      final received = <StudioExportEvent>[];
      final done = job.events.listen(received.add).asFuture<void>();
      await Future<void>.delayed(80.ms);
      await job.cancel();
      await done;

      expect(
        received.last,
        isA<StudioExportCancelled>(),
        reason: "cancelling a running process must emit StudioExportCancelled",
      );
    });

    test(
      "preserves existing movie on failure and atomically replaces on success with spaces",
      () async {
        final targetDir = Directory("${temp.path}/My Exports")..createSync();
        final existing = File("${targetDir.path}/Final Cut.mp4")
          ..writeAsStringSync("original movie bytes");

        final failScript = File("${temp.path}/partial_fail.dart")
          ..writeAsStringSync("""
import "dart:io";

void main(List<String> args) {
  final out = File(args[args.indexOf("--output") + 1]);
  out.parent.createSync(recursive: true);
  out.writeAsStringSync("corrupt partial video");
  stderr.writeln("ffmpeg crashed mid render");
  exit(1);
}
""");
        final failRunner = DesktopStudioExportRunner(
          startProcess: (command) => Process.start("dart", [
            failScript.path,
            ...command.arguments,
          ], workingDirectory: command.workingDirectory),
        );
        final failEvents = await failRunner
            .start(
              StudioExportRequest(
                talkId: "intro",
                workspacePath: temp.path,
                outputPath: "My Exports/Final Cut.mp4",
                overwriteConfirmed: true,
              ),
            )
            .events
            .toList();

        expect(
          failEvents.last,
          isA<StudioExportFailed>(),
          reason: "failing render must emit StudioExportFailed",
        );
        expect(
          existing.readAsStringSync(),
          "original movie bytes",
          reason: "prior movie must remain intact when a replacement fails",
        );
        expect(targetDir.listSync().map((e) => e.path).toList(), [
          existing.path,
        ], reason: "the sibling temp file must be deleted after failure");

        final okScript = File("${temp.path}/ok_replace.dart")
          ..writeAsStringSync("""
import "dart:io";

void main(List<String> args) {
  final out = File(args[args.indexOf("--output") + 1]);
  out.parent.createSync(recursive: true);
  out.writeAsStringSync("new movie bytes");
}
""");
        final okRunner = DesktopStudioExportRunner(
          startProcess: (command) => Process.start("dart", [
            okScript.path,
            ...command.arguments,
          ], workingDirectory: command.workingDirectory),
        );
        final okEvents = await okRunner
            .start(
              StudioExportRequest(
                talkId: "intro",
                workspacePath: temp.path,
                outputPath: "My Exports/Final Cut.mp4",
                fps: 30,
                overwriteConfirmed: true,
              ),
            )
            .events
            .toList();

        final succeeded = okEvents.last as StudioExportSucceeded;
        expect(
          succeeded.outputPath,
          existing.absolute.path,
          reason:
              "reported outputPath must be the final target, not the temp sibling",
        );
        expect(
          existing.readAsStringSync(),
          "new movie bytes",
          reason: "successful export must atomically replace the target file",
        );
        expect(targetDir.listSync().map((e) => e.path).toList(), [
          existing.path,
        ], reason: "no temporary files should remain after atomic rename");
      },
    );

    test(
      "milestone polling tolerates transient temp and request file deletions",
      () async {
        final script = File("${temp.path}/race_cli.dart")
          ..writeAsStringSync(r"""
import "dart:io";

Future<void> main(List<String> args) async {
  final out = File(args[args.indexOf("--output") + 1]);
  final req = File("build/studio_exports/${Platform.environment["PRESENTOR_STUDIO_JOB"]}/request.json");
  req.parent.createSync(recursive: true);
  for (var i = 0; i < 15; i++) {
    req.writeAsStringSync("{}");
    out.writeAsBytesSync(List<int>.filled(512, i));
    await Future<void>.delayed(const Duration(milliseconds: 5));
    req.deleteSync();
    out.writeAsBytesSync(List<int>.filled(512, i));
    out.deleteSync();
  }
  out.writeAsBytesSync(List<int>.filled(1024, 9));
}
""");
        final runner = DesktopStudioExportRunner(
          pollInterval: 5.ms,
          startProcess: (command) => Process.start(
            "dart",
            [script.path, ...command.arguments],
            workingDirectory: command.workingDirectory,
            environment: command.environment,
          ),
        );
        final events = await runner
            .start(
              StudioExportRequest(
                talkId: "intro",
                workspacePath: temp.path,
                outputPath: "raced.mp4",
              ),
            )
            .events
            .toList();

        expect(
          events.last,
          isA<StudioExportSucceeded>().having(
            (e) => e.fileSizeBytes,
            "fileSizeBytes",
            1024,
          ),
          reason:
              "transient file disappearance during polling must not fail export",
        );
      },
    );

    test(
      "cancel waits for a pending launch even if the launch fails",
      () async {
        final launch = Completer<Process>();
        final runner = DesktopStudioExportRunner(
          startProcess: (_) => launch.future,
        );
        final job = runner.start(
          StudioExportRequest(
            talkId: "intro",
            workspacePath: temp.path,
            outputPath: "pending.mp4",
          ),
        );
        final events = job.events.toList();
        var finished = false;
        final cancel = job.cancel().then((_) => finished = true);
        await Future<void>.delayed(Duration.zero);
        expect(
          finished,
          isFalse,
          reason: "A renderer might still start and write temporary files",
        );
        launch.completeError(const ProcessException("dart", []));
        await cancel;
        expect(
          (await events).last,
          isA<StudioExportCancelled>(),
          reason: "Cancelling takes precedence over a delayed launch error",
        );
      },
    );

    test(
      "cancelling terminates grandchild processes, removes temp files, and keeps prior movie",
      () async {
        final existing = File("${temp.path}/keep.mp4")
          ..writeAsStringSync("keep original");
        final grandchildPidFile = File("${temp.path}/grandchild.pid");
        final grandchildScript = File("${temp.path}/grandchild.dart")
          ..writeAsStringSync(r"""
import "dart:io";

Future<void> main(List<String> args) async {
  File("${args[0]}.tmp")
    ..writeAsStringSync("$pid")
    ..renameSync(args[0]);
  await Future<void>.delayed(const Duration(seconds: 30));
}
""");
        final parentScript = File("${temp.path}/parent.dart")
          ..writeAsStringSync("""
import "dart:io";

Future<void> main(List<String> args) async {
  final out = File(args[args.indexOf("--output") + 1]);
  out.writeAsStringSync("partial temp");
  await Process.start("dart", [args[0], args[1]]);
  await Future<void>.delayed(const Duration(seconds: 30));
}
""");

        final runner = DesktopStudioExportRunner(
          startProcess: (command) => Process.start("dart", [
            parentScript.path,
            grandchildScript.path,
            grandchildPidFile.path,
            ...command.arguments,
          ], workingDirectory: command.workingDirectory),
        );
        final job = runner.start(
          StudioExportRequest(
            talkId: "intro",
            workspacePath: temp.path,
            outputPath: existing.path,
            overwriteConfirmed: true,
          ),
        );
        final events = <StudioExportEvent>[];
        final done = job.events.listen(events.add).asFuture<void>();

        final startup = Stopwatch()..start();
        while (!grandchildPidFile.existsSync() &&
            startup.elapsed < 20.seconds) {
          await Future<void>.delayed(50.ms);
        }
        expect(
          grandchildPidFile.existsSync(),
          isTrue,
          reason: "grandchild process should start before cancellation",
        );
        final grandchildPid = int.parse(
          grandchildPidFile.readAsStringSync().trim(),
        );

        await job.cancel();
        await done;

        expect(
          events.last,
          isA<StudioExportCancelled>(),
          reason: "cancelling should emit StudioExportCancelled",
        );
        expect(
          existing.readAsStringSync(),
          "keep original",
          reason:
              "cancelling an overwrite must leave the prior movie untouched",
        );
        final leftovers = temp
            .listSync()
            .where((e) => e.path.contains(".presentor-export-"))
            .toList();
        expect(
          leftovers,
          isEmpty,
          reason: "cancelling must delete the sibling temporary output file",
        );

        if (!Platform.isWindows) {
          var alive = true;
          for (var i = 0; i < 20; i++) {
            final check = Process.runSync("kill", ["-0", "$grandchildPid"]);
            if (check.exitCode != 0) {
              alive = false;
              break;
            }
            await Future<void>.delayed(50.ms);
          }
          expect(
            alive,
            isFalse,
            reason: "grandchild process must not be orphaned after cancel",
          );
        }
      },
    );
  });

  group("StudioExportDialog UI", () {
    late _StudioFixture fixture;

    setUp(() => fixture = _StudioFixture());
    tearDown(() => fixture.dispose());

    testWidgets("a film uses the version in use, not the one looked at", (
      tester,
    ) async {
      fixture.leaveHolds([2.seconds, 5.seconds]);
      await tester.pump();
      final studio = fixture.controller;
      final runner = _FakeRunner();
      void lookAtTheOther() =>
          studio.look(studio.versionsOf(studio.openConflict!).last);
      lookAtTheOther();
      expect(
        studio.timeline.length,
        5.seconds,
        reason: "the slide should play the version that is looked at",
      );

      await _openExportDialog(tester, studio: studio, runner: runner);
      expect(
        find.textContaining("00:02.000 · 120 frames"),
        findsOne,
        reason: "the window should show the film that is made",
      );

      lookAtTheOther();
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey("export_start")));
      await tester.pump(100.ms);
      expect(
        [runner.started.length, studio.lookedAt, studio.timeline.length],
        [1, null, 2.seconds],
        reason: "an open choice should not hold up a film",
      );
      final db = "${fixture.workspacePath}/talks/sample_talk/studio.db";
      expect(
        StudioStore.read(
          db,
          (store) => (
            store.layer.settings.valueOf<Duration>(
              StudioSetting.hold,
              "Sample/intro",
            ),
            store.conflicts.length,
          ),
        ),
        (2.seconds, 1),
        reason: "the film reads the file, which nothing was chosen in",
      );
      await tester.runAsync(runner.jobs.single.cancel);
      await tester.pumpAndSettle();
    });

    testWidgets(
      "a film opens the saved revision and ignores the autoplay selection",
      (tester) async {
        final studio = fixture.controller..selectRange(Duration.zero, 1.frames);
        final takes = studio.takes!;
        final runner = _FakeRunner();
        fixture.leaveHolds([2.seconds, 5.seconds]);
        await tester.runAsync(() async {
          final store = takes.store;
          final sink =
              store.begin(
                  TakeManifest(
                    id: "take1",
                    talk: "sample_talk",
                    title: "Test",
                    started: DateTime.utc(2026),
                    slides: const ["Sample"],
                    played: Overrides.none,
                    studio: StudioLayer.none,
                  ),
                )
                ..add(
                  const TakeVisit(
                    order: 1,
                    at: Duration.zero,
                    id: "v1",
                    key: "Sample/intro",
                    slide: 0,
                    stage: 0,
                    within: Duration.zero,
                    entry: VisitEntry.start,
                  ),
                )
                ..add(TakeEnd(order: 2, at: 2.seconds));
          await sink.close();
          final branch = (await store.open("take1")).branch;
          await store.saveEdits(
            branch.adding([TrimTake(250.ms, 750.ms)]),
            over: 0,
          );
          await takes.open("take1");
        });
        tester.view
          ..physicalSize = const Size(1280, 900)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        takes.togglePlay();
        await _openExportDialog(
          tester,
          studio: studio,
          runner: runner,
          take: true,
        );
        expect(
          takes.playing,
          isFalse,
          reason: "A film dialog pauses the performance",
        );
        expect(
          find.byKey(const ValueKey("export_choices")),
          findsNothing,
          reason: "A recording plays with the settings it was made with",
        );
        expect(
          find.byType(TakeSlide),
          findsOneWidget,
          reason: "The poster shows the replay",
        );
        expect(
          find.textContaining("00:00.500 · 30 frames"),
          findsOneWidget,
          reason: "The summary counts frames after trimming",
        );
        expect(
          find.byKey(const ValueKey("export_range_selection")),
          findsNothing,
          reason: "An autoplay selection has no meaning in a take",
        );
        expect(
          find.text("Export private film"),
          findsNothing,
          reason: "A new export must start locked",
        );
        await tester.tap(find.byKey(const ValueKey("export_private")));
        await tester.pump();
        expect(
          find.text("Export private film"),
          findsOneWidget,
          reason: "The final action should explicitly confirm a private copy",
        );
        await tester.tap(find.byKey(const ValueKey("export_start")));
        await tester.pump();
        final request = runner.started.single.copyWith(
          outputPath: "temporary.mp4",
        );
        final parsed = DeckRequest.parse(request.cliArguments.skip(1).toList());
        expect(
          parsed.reveal,
          isTrue,
          reason: "Consent should follow this revision into the temporary film",
        );
        expect(
          parsed.take,
          "${fixture.root.path}/local takes/take1",
          reason:
              "The temporary output request still names the chosen recording",
        );
        expect(
          parsed.takeRevision,
          1,
          reason: "The renderer must reject any intervening edit",
        );
        expect(
          parsed.range,
          isNull,
          reason: "The whole edited performance should be exported",
        );
        await runner.jobs.single.cancel();
        await tester.pumpAndSettle();
      },
    );

    testWidgets("exporting a solo is an explicit choice", (tester) async {
      final studio = fixture.controller
        ..toggleMonitor(StudioAudioLane.sounds, solo: true);
      final runner = _FakeRunner();
      await _openExportDialog(tester, studio: studio, runner: runner);
      final all = find.byKey(const ValueKey("export_all_tracks"));
      expect(
        all,
        findsOneWidget,
        reason: "The full mix should stay available after solo",
      );
      await tester.tap(find.byKey(const ValueKey("export_preview_tracks")));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey("export_start")));
      await tester.pump();
      expect(runner.started.single.audioLanes, {
        StudioAudioLane.sounds,
      }, reason: "Preview uses the actual monitor mix for this export");
      await runner.jobs.single.cancel();
      await tester.pumpAndSettle();
    });

    testWidgets("export duration reflects the actual output frame rate", (
      tester,
    ) async {
      final studio = fixture.controller..selectRange(Duration.zero, 1.frames);
      await _openExportDialog(tester, studio: studio, runner: _FakeRunner());
      await tester.tap(find.byKey(const ValueKey("export_range_selection")));
      await tester.tap(find.byKey(const ValueKey("export_fps_30")));
      await tester.pumpAndSettle();
      expect(
        find.textContaining("00:00.033 · 1 frame"),
        findsOneWidget,
        reason:
            "A single selected talk frame produces a full 30 fps movie frame",
      );
    });

    testWidgets("lower frame rates stay available through More", (
      tester,
    ) async {
      await _openExportDialog(
        tester,
        studio: fixture.controller,
        runner: _FakeRunner(),
      );
      await tester.tap(find.byTooltip("More frame rates"));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey("export_fps_15")));
      await tester.pumpAndSettle();
      expect(
        find.text("15 fps"),
        findsOneWidget,
        reason:
            "The chosen lower rate should remain visible when the menu closes",
      );
      await tester.tap(find.byKey(const ValueKey("export_fps_60")));
      await tester.pumpAndSettle();
      expect(
        find.text("More"),
        findsOneWidget,
        reason: "Returning to a common rate should collapse the extra choices",
      );
    });

    testWidgets("the preview opens on a finished stage and can be moved", (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 900);
      addTearDown(tester.view.reset);
      final studio = fixture.controller..seek(Duration.zero, sound: false);
      await _openExportDialog(tester, studio: studio, runner: _FakeRunner());
      Slider time() => tester.widget<Slider>(
        find.byKey(const ValueKey("export_poster_time")),
      );
      final first = studio.timeline.stages.first.end;
      final last = studio.timeline.length - 1.frames;
      expect(
        time().value.round().microseconds,
        first < last ? first : last,
        reason: "the first stage should have built all it shows",
      );

      time().onChanged!(time().min);
      await tester.pump();
      expect(
        (time().value, studio.playhead),
        (0, Duration.zero),
        reason: "moving the preview should leave the playhead alone",
      );
    });

    testWidgets("export keeps its actions in reach on short windows", (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 900);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final studio = fixture.controller;
      await _openExportDialog(tester, studio: studio, runner: _FakeRunner());
      final poster = find.byKey(const ValueKey("export_poster"));
      expect(
        poster,
        findsOneWidget,
        reason: "Wide windows should show the slide beside the settings",
      );
      await tester.tap(find.byKey(const ValueKey("export_advanced_toggle")));
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(720, 440);
      await tester.binding.setSurfaceSize(const Size(720, 440));
      await tester.pumpAndSettle();
      expect(
        poster,
        findsNothing,
        reason: "Compact windows should reserve the space for controls",
      );
      expect(
        find.byKey(const ValueKey("export_start")).hitTestable(),
        findsOneWidget,
        reason: "Expanding options should never scroll Export away",
      );
      await tester.tap(find.byKey(const ValueKey("export_cancel")));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey("studio_export_dialog")),
        findsNothing,
        reason: "Cancel should remain reachable without scrolling",
      );
    });

    testWidgets("warns only when included audio exceeds the full talk", (
      tester,
    ) async {
      final studio = fixture.controller;
      final voice = StudioSound(
        hash: "a" * 64,
        name: "Long narration",
        format: "wav",
        length: studio.timeline.length + 2.seconds,
      );
      studio
        ..setClip(
          StudioClip(
            id: "narration",
            track: ClipTrack.narration,
            key: StudioClip.fixed,
            sound: TalkSound(voice),
          ),
        )
        ..selectRange(100.ms, 700.ms);
      await _openExportDialog(tester, studio: studio, runner: _FakeRunner());
      final warning = find.byKey(const ValueKey("export_tail"));
      expect(
        warning,
        findsOneWidget,
        reason: "The last two seconds would be lost",
      );
      await tester.tap(find.byKey(const ValueKey("export_range_selection")));
      await tester.pumpAndSettle();
      expect(
        warning,
        findsNothing,
        reason: "A marked excerpt deliberately trims the mix",
      );
      await tester.tap(find.byKey(const ValueKey("export_range_full")));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey("export_advanced_toggle")));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey("export_audio_voice")));
      await tester.pumpAndSettle();
      expect(
        warning,
        findsNothing,
        reason: "Excluded narration cannot be cut off",
      );
    });

    testWidgets(
      "progressive disclosure exposes range, audio lanes, format, and browse",
      (tester) async {
        fixture.controller.selectRange(100.ms, 700.ms);
        final picked = "${fixture.workspacePath}/custom/chosen.mp4";
        final runner = _FakeRunner(pickedPath: picked);
        await _openExportDialog(
          tester,
          studio: fixture.controller,
          runner: runner,
        );

        expect(
          find.text("Export video"),
          findsNWidgets(2),
          reason: "dialog header and primary action should show Export video",
        );
        expect(
          find.byKey(const ValueKey("export_theme_dark")),
          findsNothing,
          reason: "advanced options should stay collapsed by default",
        );

        await tester.tap(find.byKey(const ValueKey("export_browse")));
        await tester.pump();
        final field = tester.widget<TextField>(
          find.byKey(const ValueKey("export_output_field")),
        );
        expect(
          field.controller?.text,
          picked,
          reason: "Browse should populate the chosen save path",
        );

        expect(
          find.byKey(const ValueKey("export_range_selection")),
          findsOneWidget,
          reason:
              "an active range is visible without expanding advanced options",
        );
        await tester.tap(find.byKey(const ValueKey("export_range_selection")));
        await tester.tap(find.byKey(const ValueKey("export_advanced_toggle")));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey("export_audio_music")));
        await tester.tap(find.byKey(const ValueKey("export_format_mkv")));
        await tester.pump();

        expect(
          field.controller?.text,
          endsWith(".mkv"),
          reason: "switching format to MKV should update the output extension",
        );

        await tester.tap(find.byKey(const ValueKey("export_start")));
        await tester.pump();
        await tester.pump();

        expect(runner.started.single.range, (
          start: 100.ms,
          end: 700.ms,
        ), reason: "selected timeline range should be sent to the runner");
        expect(runner.started.single.audioLanes, const {
          StudioAudioLane.voice,
          StudioAudioLane.sounds,
        }, reason: "toggled audio lanes should be sent to the runner");
      },
    );

    testWidgets(
      "waits for studio.flush before starting and reports progress to success",
      (tester) async {
        final runner = _FakeRunner();
        fixture.heldFile.holding = true;
        fixture.controller.setHold("Sample/intro", 2.seconds);
        fixture.controller.togglePlay();

        await _openExportDialog(
          tester,
          studio: fixture.controller,
          runner: runner,
        );

        await tester.tap(find.byKey(const ValueKey("export_fps_30")));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey("export_start")));
        await tester.pump();

        expect(
          fixture.controller.playing,
          isFalse,
          reason: "starting export should pause studio playback",
        );
        expect(
          find.text("Saving studio changes"),
          findsOneWidget,
          reason: "dialog should show saving phase while studio.flush waits",
        );
        expect(
          runner.started,
          isEmpty,
          reason: "CLI must not launch until pending studio writes finish",
        );

        fixture.heldFile.release();
        await tester.pump();
        await tester.pump();

        expect(
          runner.started.single.fps,
          30,
          reason: "selected fps must be passed to the runner once flushed",
        );

        final job = runner.jobs.single;
        job.controller.add(
          StudioExportProgress.ofFilm(
            const FilmProgress(FilmStep.drawing, frame: 4390, total: 33937),
            left: 35.minutes,
          ),
        );
        await tester.pump();
        for (final said in [
          "Step 2 of 3",
          "Drawing the video",
          "12%",
          "4,390 of 33,937 frames",
          "About 35 min left",
        ]) {
          expect(
            find.text(said),
            findsOneWidget,
            reason: "the dialog should say how far the export is",
          );
        }

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump();
        expect(
          find.byKey(const ValueKey("studio_export_dialog")),
          findsOneWidget,
          reason: "Escape must not dismiss the dialog while export is running",
        );

        job.controller.add(
          StudioExportSucceeded(
            outputPath: "${fixture.workspacePath}/exports/sample_talk.mp4",
            fps: 30,
            theme: StudioExportTheme.light,
            frames: 90,
            seconds: 3.0,
            fileSizeBytes: 2 * 1024 * 1024,
            audioClipCount: 2,
          ),
        );
        await job.controller.close();
        await tester.pumpAndSettle();

        expect(
          find.text("Video exported"),
          findsOneWidget,
          reason: "dialog should show completion state on success",
        );
        expect(
          find.textContaining("2 audio clips mixed"),
          findsOneWidget,
          reason: "dialog should report mixed audio clips",
        );

        await tester.tap(find.byKey(const ValueKey("export_reveal")));
        await tester.pump();
        expect(runner.revealed, [
          "${fixture.workspacePath}/exports/sample_talk.mp4",
        ], reason: "clicking Show in Finder should reveal the written video");
        runner.cannotOpen = true;
        await tester.tap(find.byKey(const ValueKey("export_reveal")));
        await tester.pump();
        expect(
          find.text("Could not open the folder."),
          findsOneWidget,
          reason: "The system could not open the film folder",
        );
        expect(
          find.byKey(const ValueKey("export_success_path")),
          findsOneWidget,
          reason: "The film path must still be available",
        );
      },
    );

    testWidgets("asks before overwriting and offers saving under a new name", (
      tester,
    ) async {
      final existing = "${fixture.workspacePath}/exports/sample_talk.mp4";
      final runner = _FakeRunner(existingFiles: {existing});
      await _openExportDialog(
        tester,
        studio: fixture.controller,
        runner: runner,
      );

      expect(
        find.byKey(const ValueKey("export_exists_hint")),
        findsOneWidget,
        reason: "dialog should warn inline when the destination already exists",
      );

      await tester.tap(find.byKey(const ValueKey("export_start")));
      await tester.pumpAndSettle();

      expect(
        runner.started,
        isEmpty,
        reason: "export must not start before explicit overwrite consent",
      );
      expect(
        find.text("Replace existing file?"),
        findsOneWidget,
        reason: "overwrite confirmation prompt must be shown",
      );

      await tester.tap(find.byKey(const ValueKey("export_overwrite_rename")));
      await tester.pump();
      await tester.pump();

      expect(
        runner.started.single.outputPath,
        "${fixture.workspacePath}/exports/sample_talk-2.mp4",
        reason: "Save as new name should export to the next free sibling path",
      );
      expect(
        runner.started.single.overwriteConfirmed,
        isFalse,
        reason: "new sibling file does not require overwrite confirmation",
      );
    });

    testWidgets("explicitly confirming Replace sets overwriteConfirmed", (
      tester,
    ) async {
      final existing = "${fixture.workspacePath}/exports/sample_talk.mp4";
      final runner = _FakeRunner(existingFiles: {existing});
      await _openExportDialog(
        tester,
        studio: fixture.controller,
        runner: runner,
      );

      await tester.tap(find.byKey(const ValueKey("export_start")));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey("export_overwrite_confirm")));
      await tester.pump();
      await tester.pump();

      expect(
        runner.started.single.outputPath,
        existing,
        reason: "Replace should target the chosen existing path",
      );
      expect(
        runner.started.single.overwriteConfirmed,
        isTrue,
        reason: "Replace must record explicit overwrite consent",
      );
    });

    testWidgets(
      "shows failure details behind progressive disclosure and allows cancel",
      (tester) async {
        final runner = _FakeRunner();
        await _openExportDialog(
          tester,
          studio: fixture.controller,
          runner: runner,
        );

        await tester.tap(find.byKey(const ValueKey("export_start")));
        await tester.pump();
        await tester.pump();

        await tester.tap(find.byKey(const ValueKey("export_cancel_run")));
        await tester.pumpAndSettle();

        expect(
          runner.jobs.single.cancelled,
          isTrue,
          reason: "Cancel export must cancel the active job",
        );
        expect(
          find.text("Export cancelled."),
          findsOneWidget,
          reason: "cancelling returns to configuration with a clear notice",
        );

        await tester.tap(find.byKey(const ValueKey("export_start")));
        await tester.pump();
        await tester.pump();

        final second = runner.jobs.last;
        second.controller.add(
          const StudioExportFailed(
            message: "ffmpeg is not on PATH.",
            details: "stderr: command not found",
            exitCode: 69,
            commandLine: "presentor deck film sample_talk",
            workingDirectory: "/tmp/talks",
          ),
        );
        await second.controller.close();
        await tester.pumpAndSettle();

        expect(
          find.text("Export failed"),
          findsOneWidget,
          reason: "dialog should show failure heading",
        );
        expect(
          find.text("ffmpeg is not on PATH."),
          findsOneWidget,
          reason: "dialog should show concise failure summary",
        );
        expect(
          find.textContaining("stderr: command not found"),
          findsNothing,
          reason: "technical stderr should stay hidden until requested",
        );

        await tester.tap(
          find.byKey(const ValueKey("export_error_details_toggle")),
        );
        await tester.pumpAndSettle();

        expect(
          find.textContaining("stderr: command not found"),
          findsOneWidget,
          reason: "toggling Technical details should reveal full diagnostics",
        );
      },
    );

    testWidgets(
      "blocks export while recording and reports unavailable without workspace or on web",
      (tester) async {
        await fixture.controller.startRecording("Sample/intro");
        final runner = _FakeRunner();
        await _openExportDialog(
          tester,
          studio: fixture.controller,
          runner: runner,
        );

        expect(
          find.byKey(const ValueKey("export_recording_warning")),
          findsOneWidget,
          reason: "dialog must warn when a voice recording is active",
        );
        await tester.tap(find.byKey(const ValueKey("export_start")));
        await tester.pump();
        expect(
          runner.started,
          isEmpty,
          reason: "export must stay disabled while recording",
        );

        await fixture.controller.stopRecording();
        await tester.tap(find.byKey(const ValueKey("export_cancel")));
        await tester.pumpAndSettle();

        final noWorkspace = _StudioFixture(includeWorkspace: false);
        addTearDown(noWorkspace.dispose);
        await _openExportDialog(
          tester,
          studio: noWorkspace.controller,
          runner: runner,
        );
        expect(
          find.textContaining("talks workspace"),
          findsOneWidget,
          reason: "dialog should explain when workspacePath is missing",
        );
        await tester.tap(find.byKey(const ValueKey("export_close")));
        await tester.pumpAndSettle();

        expect(
          web.canExportStudioVideo,
          isFalse,
          reason: "web conditional import must disable local video export",
        );
        final webRunner = web.createStudioExportRunner();
        expect(
          webRunner.supported,
          isFalse,
          reason: "web runner must report itself unsupported",
        );

        await _openExportDialog(
          tester,
          studio: fixture.controller,
          runner: webRunner,
        );
        expect(
          find.textContaining("desktop launcher"),
          findsOneWidget,
          reason: "dialog should explain why export is unavailable on the web",
        );
      },
    );

    testWidgets(
      "Cancel export updates immediately to Cancelling... before cancel finishes",
      (tester) async {
        final cancelGate = Completer<void>();
        final runner = _FakeRunner(cancelGate: cancelGate);
        await _openExportDialog(
          tester,
          studio: fixture.controller,
          runner: runner,
        );

        await tester.tap(find.byKey(const ValueKey("export_start")));
        await tester.pump();
        await tester.pump();

        await tester.tap(find.byKey(const ValueKey("export_cancel_run")));
        await tester.pump();

        expect(
          find.text("Cancelling..."),
          findsOneWidget,
          reason:
              "button label must switch to Cancelling... on the immediate frame",
        );
        final cancellingInk = tester.widget<InkWell>(
          find.descendant(
            of: find.byKey(const ValueKey("export_cancel_run")),
            matching: find.byType(InkWell),
          ),
        );
        expect(
          cancellingInk.onTap,
          isNull,
          reason: "Cancel button must disable immediately while cancelling",
        );

        cancelGate.complete();
        await tester.pumpAndSettle();

        expect(
          find.text("Export cancelled."),
          findsOneWidget,
          reason: "dialog should return to configure view once cancel finishes",
        );
      },
    );

    testWidgets(
      "cancelling during studio.flush updates promptly and skips starting the job",
      (tester) async {
        final runner = _FakeRunner();
        fixture.heldFile.holding = true;
        fixture.controller.setHold("Sample/intro", 2.seconds);

        await _openExportDialog(
          tester,
          studio: fixture.controller,
          runner: runner,
        );

        await tester.tap(find.byKey(const ValueKey("export_start")));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey("export_cancel_run")));
        await tester.pump();

        expect(
          find.text("Cancelling..."),
          findsOneWidget,
          reason: "cancelling during flush must show Cancelling... immediately",
        );

        fixture.heldFile.release();
        await tester.pumpAndSettle();

        expect(
          runner.started,
          isEmpty,
          reason: "CLI job must not start when cancelled during flush",
        );
        expect(
          find.text("Export cancelled."),
          findsOneWidget,
          reason: "cancelling during flush should return with cancelled notice",
        );
      },
    );

    testWidgets(
      "stale studio.error from unrelated actions does not block export",
      (tester) async {
        fixture.controller.pin("Sample/missing_beat", null);
        expect(
          fixture.controller.error,
          isNotNull,
          reason: "an unrelated studio action should leave studio.error set",
        );

        final runner = _FakeRunner();
        await _openExportDialog(
          tester,
          studio: fixture.controller,
          runner: runner,
        );

        await tester.tap(find.byKey(const ValueKey("export_start")));
        await tester.pump();
        await tester.pump();

        expect(
          runner.started,
          hasLength(1),
          reason: "stale non-save studio.error must not block video export",
        );
      },
    );
  });
}
