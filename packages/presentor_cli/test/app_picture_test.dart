@TestOn("!windows")
library;

import "dart:convert";
import "dart:io";
import "dart:isolate";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/standalone/app_picture.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:test/test.dart";

/// Stands in for `flutter test`: it notes what it was called with, and says of
/// the talk what the environment asks for.
const _flutter = r"""
import "dart:convert";
import "dart:io";

void main(List<String> arguments) async {
  final does = Platform.environment["DOES"]!;
  File("called.json").writeAsStringSync(jsonEncode(arguments));
  final test = File(arguments.last).readAsStringSync();
  final path = RegExp(r'request: (".*")\)').firstMatch(test)!.group(1)!;
  final request = jsonDecode(File(jsonDecode(path)).readAsStringSync());
  if (does == "waits") await Future.delayed(const Duration(minutes: 1));
  if (does == "fails") {
    print("It does not compile");
    exit(1);
  }
  File(request["report"]).writeAsStringSync(
    jsonEncode({
      "room": {"has": does == "makes", "said": "$does it"},
    }),
  );
}
""";

const _gathers = r"""
import "dart:io";
import "package:presentor_cli/src/standalone/app_picture.dart";
import "package:presentor_cli/src/talks_folder.dart";

void main(List<String> arguments) async {
  final folder = TalksFolder.read(arguments.first);
  final found = await folder.gatherPictures(
    folder.launcher!,
    folder.talks,
    {"room": "now"},
    flags: ["--dart-define=BLUE=true"],
    limit: const Duration(seconds: 15),
  );
  print("FOUND ${found.keys}");
  exit(0);
}
""";

void main() {
  late Directory root;

  File write(String path, String text) => File(p.join(root.path, path))
    ..createSync(recursive: true)
    ..writeAsStringSync(text);

  setUp(() {
    root = Directory.systemTemp.createTempSync("app_picture");
    addTearDown(() => root.deleteSync(recursive: true));
    write("pubspec.yaml", "name: folder\nworkspace: [launcher, talks/room]\n");
    write(
      "launcher/pubspec.yaml",
      "name: launcher\npresentor: {launcher: true}\n",
    );
    write(
      "talks/room/pubspec.yaml",
      "name: room\ndependencies: {presentor_3d: any}\n"
          "presentor: {deck: roomDeck}\n",
    );
    final flutter = write("fake/flutter.dart", _flutter).path;
    final program = write(
      "fake/flutter",
      '#!/bin/sh\nexec "${Platform.resolvedExecutable}" "$flutter" "\$@"\n',
    );
    Process.runSync("chmod", ["+x", program.path]);
  });

  Future<String> gather(String does) async {
    final packages = (await Isolate.packageConfig)!.toFilePath();
    final run = await Process.run(
      Platform.resolvedExecutable,
      ["--packages=$packages", write("gathers.dart", _gathers).path, root.path],
      environment: {
        "DOES": does,
        "PATH": "${p.join(root.path, "fake")}:${Platform.environment["PATH"]}",
      },
    );
    expect(run.exitCode, 0, reason: "${run.stdout}${run.stderr}");
    return "${run.stdout}";
  }

  test("the picture is made with what the app is given", () async {
    expect(
      await gather("makes"),
      allOf(contains("with: makes it"), contains("FOUND (room)")),
      reason: "The run says what it did",
    );
    final called = File(p.join(root.path, "launcher", "called.json"));
    expect(
      jsonDecode(called.readAsStringSync()),
      contains("--dart-define=BLUE=true"),
      reason: "The box of the app is blue, so that of its picture as well",
    );
  });

  test("an app without a picture is told why", () async {
    FirstPictureFile.of(root.path, "room").file.createSync(recursive: true);
    for (final (does, said) in [
      ("refuses", "refuses it"),
      ("fails", "It does not compile"),
      ("waits", "takes too long"),
    ]) {
      expect(
        await gather(does),
        allOf(contains(said), contains("FOUND ()")),
        reason: "The run $does, and a file that is there proves nothing",
      );
    }
  }, timeout: Timeout(2.minutes));

  test("only what reaches the code is given on", () {
    expect(
      [
        "--release",
        "--dart-define=A=1",
        "--dart-define",
        "B=2",
        "-d",
        "linux",
        "--dart-define-from-file=given.json",
        "--flavor",
        "venue",
      ].defines,
      [
        "--dart-define=A=1",
        "--dart-define",
        "B=2",
        "--dart-define-from-file=given.json",
        "--flavor",
        "venue",
      ],
      reason: "flutter test knows no others",
    );
  });
}
