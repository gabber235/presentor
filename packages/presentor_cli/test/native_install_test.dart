import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:test/test.dart";

import "studio_test_files.dart";

void main() {
  late Directory temp;
  late String program;

  setUpAll(() {
    temp = Directory.systemTemp.createTempSync("native_install");
    final folder = p.join(temp.path, "global_packages", "presentor_cli", "bin");
    Directory(folder).createSync(recursive: true);
    program = p.join(folder, "presentor.dill");
    final made = Process.runSync(dartExecutable, [
      ...["compile", "kernel", "-o", program],
      p.join("bin", "presentor.dart"),
    ]);
    expect(made.exitCode, 0, reason: "the program should compile: $made");
  });
  tearDownAll(() => temp.deleteSync(recursive: true));

  Future<ProcessResult> activated(
    List<String> arguments, {
    required String home,
  }) => Process.run(
    dartExecutable,
    [program, ...arguments],
    workingDirectory: temp.path,
    environment: {"DART_DATA_HOME": home},
    stdoutEncoding: utf8,
    stderrEncoding: utf8,
  );

  for (final arguments in [
    ["--version"],
    ["studio", "clean", "studio.db"],
    ["studio", "merge", "base.db", "ours.db", "theirs.db"],
  ]) {
    test("pub global activate says what to type instead of "
        "${arguments.take(2).join(" ")}", () async {
      final result = await activated(
        arguments,
        home: p.join(temp.path, "nothing"),
      );
      expect(result.exitCode, 1, reason: "nothing was done");
      expect((result.stderr as String).trim().split("\n"), [
        endsWith(": dart install presentor_cli"),
      ], reason: "one line should say what to type, without a stack trace");
    });
  }

  test(
    "pub global activate hands over to the program of dart install",
    () async {
      final home = Directory(p.join(temp.path, "home"));
      final bin = Directory(p.join(home.path, "install", "bin"))
        ..createSync(recursive: true);
      final stand = p.join(temp.path, "stand");
      final made = Process.runSync(dartExecutable, [
        ...["compile", "exe", "-o", stand],
        (File(p.join(temp.path, "stand.dart"))..writeAsStringSync(_stand)).path,
      ]);
      expect(made.exitCode, 0, reason: "the stand-in should compile: $made");
      if (Platform.isWindows) {
        File(p.join(bin.path, "presentor.bat")).writeAsStringSync(
          '@ECHO OFF\r\n"$stand" %*\r\nEXIT /B %ERRORLEVEL%\r\n',
        );
      } else {
        Link(p.join(bin.path, "presentor")).createSync(stand);
      }

      final process = await Process.start(
        dartExecutable,
        [program, "studio", "a & b", "100%"],
        environment: {"DART_DATA_HOME": home.path},
      );
      process.stdin.write("from git");
      await process.stdin.close();

      expect(
        await process.stdout.transform(utf8.decoder).join(),
        "studio|a & b|100%|from git",
        reason: "it should get the same words and the same input",
      );
      expect(await process.exitCode, 7, reason: "git goes by its exit code");
    },
  );
}

const _stand = """
import "dart:convert";
import "dart:io";

Future<void> main(List<String> arguments) async {
  final input = await stdin.transform(utf8.decoder).join();
  stdout.write([...arguments, input].join("|"));
  await stdout.flush();
  exit(7);
}
""";
