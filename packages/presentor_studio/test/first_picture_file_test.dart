import "dart:convert";
import "dart:io";
import "dart:typed_data";

import "package:path/path.dart" as p;
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:test/test.dart";

void main() {
  late Directory root;

  File write(String name, String text) => File(p.join(root.path, name))
    ..createSync(recursive: true)
    ..writeAsStringSync(text);

  setUp(() {
    root = Directory.systemTemp.createTempSync("first_pictures");
    addTearDown(() => root.deleteSync(recursive: true));
    const packages = {
      "launcher": ["lesson", "other"],
      "lesson": ["kit"],
      "kit": <String>[],
      "other": <String>[],
    };
    write("pubspec.yaml", "name: talks");
    for (final MapEntry(key: name, value: needs) in packages.entries) {
      write(
        "$name/pubspec.yaml",
        jsonEncode({
          "name": name,
          if (name == "launcher") "presentor": {"launcher": true},
          "dependencies": {for (final other in needs) other: "any"},
          "flutter": {
            "assets": ["assets/", "flutter_scene_generated/"],
          },
        }),
      );
      write("$name/assets/model", "model of $name");
      write("$name/lib/$name.dart", "// $name");
    }
    write("pubspec.lock", "packages: {}");
    write("kit/hook/build.dart", "// builds the shaders");
    write("kit/shaders/sky.frag", "// sky");
    write(
      ".dart_tool/package_config.json",
      jsonEncode({
        "configVersion": 2,
        "flutterVersion": "3.50.3",
        "packages": [
          for (final name in packages.keys)
            {"name": name, "rootUri": "../$name/", "packageUri": "lib/"},
        ],
      }),
    );
    write(
      ".dart_tool/package_graph.json",
      jsonEncode({
        "roots": packages.keys.toList(),
        "packages": [
          for (final MapEntry(key: name, value: needs) in packages.entries)
            {"name": name, "dependencies": needs, "devDependencies": []},
        ],
      }),
    );
  });

  String? stamp([List<String> defines = const []]) => FirstPictureFile.stampOf(
    root.path,
    "lesson",
    defines: defines,
    folder: p.join(root.path, "launcher"),
  );

  group("what stands for the app changes with", () {
    for (final (what, file) in [
      ("the code of the talk", "lesson/lib/lesson.dart"),
      ("a model of a kit", "kit/assets/model"),
      ("a shader of a kit", "kit/shaders/sky.frag"),
      ("how a kit is built", "kit/hook/build.dart"),
      ("the packages", "pubspec.yaml"),
      ("their versions", "pubspec.lock"),
    ]) {
      test(what, () {
        final before = stamp();
        expect(before, isNotNull, reason: "The packages are there");
        expect(stamp(), before, reason: "Nothing changed");
        write(file, "name: changed");
        expect(
          stamp(),
          isNot(before),
          reason: "The pictures were made from another $file",
        );
      });
    }

    test("a file with other content of the same size and time", () {
      final model = write("kit/assets/model", "red");
      final time = DateTime.utc(2025, 5, 4);
      model.setLastModifiedSync(time);
      final before = stamp();
      model
        ..writeAsStringSync("tan")
        ..setLastModifiedSync(time);
      expect(stamp(), isNot(before), reason: "A copy can keep the time");
    });

    test("what the presenter gives the code", () {
      final blue = stamp(["--dart-define=BLUE=true"]);
      expect(blue, isNot(stamp()), reason: "The code may draw another box");
      for (final flags in [
        ["--dart-define-from-file=given.json"],
        ["--dart-define-from-file", "given.json"],
      ]) {
        write("launcher/given.json", '{"BLUE": true}');
        final given = stamp(flags);
        write("launcher/given.json", '{"BLUE": null}');
        expect(stamp(flags), isNot(given), reason: "The file says so: $flags");
      }
    });

    test("nothing that is written again as it was", () {
      final before = stamp();
      for (final name in ["pubspec.lock", "lesson/lib/lesson.dart"]) {
        File(p.join(root.path, name)).setLastModifiedSync(DateTime(2030));
      }
      expect(stamp(), before, reason: "The app is the same");
    });

    test("nothing that a build makes from the shaders", () {
      final before = stamp();
      write("kit/flutter_scene_generated/opengl_es/sky.shaderbundle", "built");
      expect(
        stamp(),
        before,
        reason: "The app is built after the stamp is noted, and looks again",
      );
    });

    test("no change of another talk", () {
      final before = stamp();
      write("other/lib/other.dart", "// changed");
      expect(stamp(), before, reason: "The lesson does not use it");
    });
  });

  test("a folder without packages has nothing that stands for it", () {
    Directory(p.join(root.path, ".dart_tool")).deleteSync(recursive: true);
    expect(stamp(), isNull, reason: "pub get has to run first");
  });

  test("the app knows whether it was built from what is there now", () {
    final built = stamp(["--dart-define=BLUE=true"])!;
    bool isSame() =>
        FirstPictureFile.isBuiltFromNow(built, root.path, "lesson");
    expect(isSame(), isTrue, reason: "Nothing changed");
    write("lesson/lib/lesson.dart", "// edited");
    expect(isSame(), isFalse, reason: "A restart would run the new code");
  });

  test("the file of a talk gives back the last that it kept", () {
    final file = FirstPictureFile.of(root.path, "lesson");
    expect(file.read(), isNull, reason: "There is nothing yet");
    for (final (stamp, look) in [("a", "first\nlook"), ("b", "second")]) {
      file.write(
        KeptPicture(
          stamp: stamp,
          look: look,
          png: Uint8List.fromList([10, 1, 10]),
        ),
      );
      final kept = file.read()!;
      expect((kept.stamp, kept.look), (stamp, look), reason: "It says what");
      expect(kept.png, [10, 1, 10], reason: "That is its picture");
    }
    expect(
      file.file.parent.listSync(),
      hasLength(1),
      reason: "A talk has one picture, and nothing is left beside it",
    );
    for (final broken in ["", "{", "{}\n", "[1]\nx"]) {
      file.file.writeAsStringSync(broken);
      expect(file.read(), isNull, reason: "$broken is no picture");
    }
  });
}
