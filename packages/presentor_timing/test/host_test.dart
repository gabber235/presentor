import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_timing/host.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:test/test.dart";

void main() {
  late Directory temp;
  setUp(() => temp = Directory.systemTemp.createTempSync("host_test"));
  tearDown(() => temp.deleteSync(recursive: true));

  group("a file is replaced whole", () {
    test("and a write that fails leaves the old one alone", () {
      final file = File(p.join(temp.path, "new", "state.json"))
        ..replaceWithString("old");
      expect(
        () => file.replaceWith((part) {
          part.writeAsStringSync("half");
          throw const FormatException("stopped");
        }),
        throwsFormatException,
        reason: "the caller should hear why the write stopped",
      );
      expect(
        file.readAsStringSync(),
        "old",
        reason: "a write that stopped halfway should not reach the file",
      );
      expect(file.parent.listSync().map((entity) => p.basename(entity.path)), [
        "state.json",
      ], reason: "nothing of the failed write should stay behind");
    });

    test("by writers that never share a temporary file", () {
      final file = File(p.join(temp.path, "film.mp4"));
      final parts = {file.partBeside().path, file.partBeside().path};
      expect(parts, hasLength(2), reason: "two writers need two files");
      expect(parts.map(p.extension).toSet(), {
        ".mp4",
      }, reason: "ffmpeg picks its format by the extension");
    });
  });

  group("a program of dart install", () {
    for (final (system, variable, below) in [
      ("linux", "DART_DATA_HOME", <String>[]),
      ("linux", "XDG_STATE_HOME", ["Dart"]),
      ("linux", "HOME", [".local", "state", "Dart"]),
      ("macos", "HOME", ["Library", "Application Support", "Dart"]),
    ]) {
      test("is found on $system below $variable", () {
        final program = File(
          p.joinAll([temp.path, ...below, "install", "bin", "presentor"]),
        )..createSync(recursive: true);
        final host = ProgramHost(
          operatingSystem: system,
          environment: {variable: temp.path},
        );
        expect(
          HostProgram.installed("presentor", host)?.executable,
          program.path,
          reason: "dart install puts it there",
        );
        expect(
          HostProgram.installed("other", host),
          isNull,
          reason: "nothing installed a program of that name",
        );
      });
    }

    test("is found on Windows behind its batch file", () {
      final program = File(p.join(temp.path, "R & D", "presentor.exe"))
        ..createSync(recursive: true);
      File(p.join(temp.path, "Dart", "install", "bin", "presentor.bat"))
        ..createSync(recursive: true)
        ..writeAsStringSync(
          "@ECHO OFF\r\nREM target_file_path_marker\r\n"
          '"${program.path}" %*\r\nEXIT /B %ERRORLEVEL%\r\n',
        );
      final found = HostProgram.installed(
        "presentor",
        ProgramHost(
          operatingSystem: "windows",
          environment: {"LOCALAPPDATA": temp.path},
        ),
      );
      expect(
        found?.executable,
        program.path,
        reason: "the program itself takes any argument as it is",
      );
      expect(found?.runInShell, isFalse, reason: "it is no batch file");
    });

    test("is not there without a folder to look in", () {
      expect(
        HostProgram.installed(
          "presentor",
          const ProgramHost(operatingSystem: "linux", environment: {}),
        ),
        isNull,
        reason: "a computer without a home folder has no installed programs",
      );
    });
  });

  group("on Windows", () {
    ProgramHost host(String path, {String running = "presentor.exe"}) =>
        ProgramHost(
          operatingSystem: "windows",
          environment: {"PATH": path},
          resolvedExecutable: running,
        );

    String make(List<String> parts) {
      final file = File(p.joinAll([temp.path, ...parts]))
        ..createSync(recursive: true);
      return file.path;
    }

    test("dart is an exe and needs no shell", () {
      final bundled = make([
        "R & D",
        "bin",
        "cache",
        "dart-sdk",
        "bin",
        "dart.exe",
      ]);
      final found = HostProgram.dart(host(p.join(temp.path, "R & D", "bin")));
      expect(
        found.executable,
        bundled,
        reason: "Flutter's own dart.exe should be found next to its batch file",
      );
      expect(found.runInShell, isFalse, reason: "a shell reads & in a folder");
      expect(
        HostProgram.dart(host("", running: bundled)).executable,
        bundled,
        reason: "the dart.exe that runs this should be used again",
      );
    });

    test("flutter runs its tool with dart.exe, as flutter.bat does", () {
      make(["R & D", "bin", "flutter.bat"]);
      final dart = make([
        "R & D",
        "bin",
        "cache",
        "dart-sdk",
        "bin",
        "dart.exe",
      ]);
      final tool = make(["R & D", "bin", "cache", "flutter_tools.snapshot"]);
      final found = HostProgram.flutter(
        host(p.join(temp.path, "R & D", "bin")),
      );
      expect(found.executable, dart, reason: "no batch file should be started");
      expect(found.leading, [tool], reason: "dart.exe runs the Flutter tool");
      expect(
        found.environment["FLUTTER_ROOT"],
        p.join(temp.path, "R & D"),
        reason: "the tool finds its SDK by this variable",
      );
      expect(found.runInShell, isFalse, reason: "a shell reads & in a folder");
    });

    test("an SDK that never ran starts by its batch file", () {
      make(["flutter", "bin", "flutter.bat"]);
      final found = HostProgram.flutter(
        host(p.join(temp.path, "flutter", "bin")),
      );
      expect(found.executable, "flutter", reason: "the tool is not built yet");
      expect(found.runInShell, isTrue, reason: "a batch file needs a shell");
    });
  });

  test("elsewhere the programs are found on the path", () {
    const linux = ProgramHost(operatingSystem: "linux");
    expect(
      [
        HostProgram.dart(linux),
        HostProgram.flutter(linux),
      ].map((program) => (program.executable, program.runInShell)),
      [("dart", false), ("flutter", false)],
      reason: "the system finds scripts by itself",
    );
  });

  test("a program that takes too long is stopped by the clock", () async {
    final folder = Directory.systemTemp.createTempSync("host");
    addTearDown(() => folder.deleteSync(recursive: true));
    final program = File(p.join(folder.path, "waits.dart"))
      ..writeAsStringSync("""
void main(List<String> arguments) async {
  print("starts");
  await Future<void>.delayed(Duration(seconds: int.parse(arguments.first)));
}
""");
    final dart = HostProgram.dart();
    final ends = await dart.runWithin(1.minutes, [program.path, "0"]);
    expect(ends!.stdout, contains("starts"), reason: "It had the time");
    final clock = Stopwatch()..start();
    expect(
      await dart.runWithin(1.seconds, [program.path, "60"]),
      isNull,
      reason: "It had no time left",
    );
    expect(clock.elapsed, lessThan(30.seconds), reason: "Nobody waits for it");
  });

  test("a program is stopped at a line that says it failed", () async {
    final folder = Directory.systemTemp.createTempSync("host");
    addTearDown(() => folder.deleteSync(recursive: true));
    final program = File(p.join(folder.path, "fails.dart"))
      ..writeAsStringSync("""
void main() async {
  print("starts");
  print("it failed");
  await Future<void>.delayed(const Duration(minutes: 1));
}
""");
    final clock = Stopwatch()..start();
    final result = await HostProgram.dart().run([
      program.path,
    ], until: (line) => line.contains("failed"));
    expect(clock.elapsed, lessThan(30.seconds), reason: "Nobody waits for it");
    expect(result.exitCode, isNot(0), reason: "It did not do its work");
    expect(const LineSplitter().convert(result.stdout as String), [
      "starts",
      "it failed",
    ], reason: "What it said tells why");
  });

  test(
    "the clock also stops the wait for what a program left behind",
    () async {
      final folder = Directory.systemTemp.createTempSync("host");
      addTearDown(() => folder.deleteSync(recursive: true));
      final program = File(p.join(folder.path, "leaves.dart"))
        ..writeAsStringSync("""
import "dart:io";

void main() async {
  await Process.start("/bin/sh", ["-c", "sleep 20 &"],
      mode: ProcessStartMode.inheritStdio);
  await Future<void>.delayed(const Duration(milliseconds: 200));
  exit(0);
}
""");
      final clock = Stopwatch()..start();
      expect(
        await HostProgram.dart().runWithin(6.seconds, [program.path]),
        isNull,
        reason: "What it started holds its output open",
      );
      expect(
        clock.elapsed,
        lessThan(15.seconds),
        reason: "Nobody waits for it",
      );
    },
    testOn: "!windows",
  );
}
