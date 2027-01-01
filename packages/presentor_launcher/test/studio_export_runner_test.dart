import "dart:async";
import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_export.dart";
import "package:presentor_launcher/src/studio/studio_export_io.dart";

extension on File {
  /// An export that runs this script in place of the renderer.
  DesktopStudioExportRunner get asRenderer => DesktopStudioExportRunner(
    startProcess: (command) => Process.start("dart", [
      path,
      ...command.arguments,
    ], workingDirectory: command.workingDirectory),
  );
}

extension on Directory {
  /// A request to export the talk intro of this folder to [output] in it.
  StudioExportRequest exportRequest([String output = "intro.mp4"]) =>
      StudioExportRequest(
        talkId: "intro",
        workspacePath: path,
        outputPath: "$path/$output",
      );
}

void main() {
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
        final withSubConfig = runner.resolveCommand(temp.exportRequest());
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
        final fallback = runner.resolveCommand(temp.exportRequest());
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
        final nativeCommand = winNative.resolveCommand(temp.exportRequest());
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
        final batCommand = winNative.resolveCommand(temp.exportRequest());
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

        final installed = DesktopStudioExportRunner(
          operatingSystem: "windows",
          environment: {
            "USERPROFILE": temp.path,
            "LOCALAPPDATA": localAppData.path,
            "PATH": "",
          },
        ).resolveCommand(temp.exportRequest());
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
      final command = runner.resolveCommand(temp.exportRequest());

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
      final events = await script.asRenderer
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
      final failRunner = failScript.asRenderer;
      final failEvents = await failRunner
          .start(temp.exportRequest("out.mp4"))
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
      final cancelRunner = slowScript.asRenderer;
      final job = cancelRunner.start(temp.exportRequest("slow.mp4"));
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
        final failRunner = failScript.asRenderer;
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
        final okRunner = okScript.asRenderer;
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
}
