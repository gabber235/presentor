@TestOn("!windows")
library;

import "dart:convert";
import "dart:io";
import "dart:isolate";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/standalone/app_picture.dart";
import "package:presentor_cli/src/talks_folder.dart";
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
  if (does == "breaks") {
    print("It ran out of room");
    File(request["report"]).writeAsStringSync("{");
    exit(1);
  }
  if (does == "lies") {
    File(request["report"]).writeAsStringSync('{"room": ["has"]}');
    exit(0);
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
    {if (Platform.environment["DOES"] != "hides") "room": "now"},
    opens: folder.talks.single,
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
      allOf(
        contains("Making opening pictures for 3D scenes."),
        contains("room has 1 opening picture. makes it"),
        isNot(contains("solid color")),
        contains("FOUND (room)"),
      ),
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
    final told = <String, String>{};
    for (final (does, said) in [
      ("refuses", "No opening picture for room. refuses it"),
      ("fails", "It does not compile"),
      ("waits", "ran out of time"),
      ("waits", "`presentor run room`"),
      ("hides", "With these build settings, Presentor can't tell"),
    ]) {
      expect(
        told[does] ??= await gather(does),
        allOf(
          contains(said),
          contains("The app will show a solid color while 3D scenes load."),
          contains("FOUND ()"),
        ),
        reason: "The run $does, and a file that is there proves nothing",
      );
    }
  }, timeout: Timeout(2.minutes));

  test("a report that is not whole stops no build", () async {
    for (final (does, said) in [
      ("breaks", "It ran out of room"),
      ("lies", "couldn't make the opening pictures for room"),
    ]) {
      expect(
        await gather(does),
        allOf(contains(said), contains("FOUND ()")),
        reason: "The run $does, and the app can do without a picture",
      );
    }
  }, timeout: Timeout(2.minutes));

  test("a picture that cannot be asked for stops no build", () async {
    write("launcher/build/first_pictures", "This is no folder");
    expect(
      await gather("makes"),
      allOf(
        contains("couldn't make the opening pictures for room"),
        contains("FOUND ()"),
      ),
      reason: "The app can do without a picture",
    );
  });

  group("what the app is given", () {
    test("is one list, however it is written", () {
      for (final flags in [
        ["--release", "--dart-define=A=1=2"],
        ["--release", "--dart-define", "A=1=2"],
        ["--release", "-DA=1=2"],
        ["--release", "-D", "A=1=2"],
      ]) {
        final given = flags.givenTo(null, "/launcher");
        expect(given, [
          "--release",
          "--dart-define=A=1=2",
        ], reason: "Flutter reads $flags the same way");
        expect(given.areKnown, isTrue, reason: "All of $flags is known");
      }
    });

    test("has the talk that opens and the files it names", () {
      final talk = TalksFolder.read(root.path).talks.single;
      final given = [
        "--dart-define-from-file",
        "given.json",
        "-d",
        "linux",
        "--flavor",
        "venue",
      ].givenTo(talk, "/launcher");
      expect(given.defines, [
        "--dart-define=TALK=room",
        "--dart-define-from-file=/launcher/given.json",
        "--flavor=venue",
      ], reason: "flutter test knows no others");
      expect(given.givenTo(null, "/elsewhere"), given, reason: "It is whole");
    });

    test("is not known when the code comes from elsewhere", () {
      for (final flags in [
        ["-D"],
        ["--dart-define"],
        ["-t", "lib/other.dart"],
        ["--target=lib/other.dart"],
        ["--extra-front-end-options=-DA=1"],
      ]) {
        expect(flags.areKnown, isFalse, reason: "$flags may change anything");
      }
      expect(
        ["--dart-define=FILE=a.dart", "-d", "linux"].areKnown,
        isTrue,
        reason: "That is only a value",
      );
    });

    test("decides which picture is right", () {
      write(
        ".dart_tool/package_config.json",
        jsonEncode({
          "configVersion": 2,
          "flutterVersion": "1.0.0",
          "packages": [
            {"name": "room", "rootUri": "../talks/room", "packageUri": "lib/"},
          ],
        }),
      );
      write(
        ".dart_tool/package_graph.json",
        jsonEncode({
          "roots": ["room"],
          "packages": [
            {"name": "room", "dependencies": [], "devDependencies": []},
          ],
        }),
      );
      final folder = TalksFolder.read(root.path);
      final talk = folder.talks.single;
      String? stamp(List<String> flags, {Talk? opens}) => folder.pictureStamps([
        talk,
      ], flags.givenTo(opens, "/launcher"))[talk.id];
      final plain = stamp([]);
      expect(plain, isNotNull, reason: "Setup: the talk has 3D");
      expect(
        {
          for (final flags in [
            ["--dart-define=BLUE=true"],
            ["--dart-define", "BLUE=true"],
            ["-DBLUE=true"],
            ["-D", "BLUE=true"],
          ])
            stamp(flags),
        },
        allOf(hasLength(1), isNot(contains(plain)), isNot(contains(null))),
        reason: "Each way gives the code the same",
      );
      expect(
        stamp([], opens: talk),
        isNot(plain),
        reason: "The code can ask which talk the app is of",
      );
      for (final flags in [
        ["-t", "lib/other.dart"],
        ["--dart-define-from-file=gone.json"],
      ]) {
        expect(stamp(flags), isNull, reason: "$flags cannot be matched");
      }
    });
  });
}
