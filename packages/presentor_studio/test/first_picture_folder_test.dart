import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_studio/presentor_studio.dart";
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

  group("what stands for the sources changes with", () {
    for (final (what, file) in [
      ("the code of the talk", "lesson/lib/lesson.dart"),
      ("a model of a kit", "kit/assets/model"),
      ("a shader of a kit", "kit/shaders/sky.frag"),
      ("how a kit is built", "kit/hook/build.dart"),
      ("the packages", "pubspec.yaml"),
      ("their versions", "pubspec.lock"),
    ]) {
      test(what, () {
        final before = FirstPictureFolder.stampOf(root.path, "lesson");
        expect(before, isNotNull, reason: "The packages are there");
        expect(
          FirstPictureFolder.stampOf(root.path, "lesson"),
          before,
          reason: "Nothing changed",
        );
        write(file, "name: changed");
        expect(
          FirstPictureFolder.stampOf(root.path, "lesson"),
          isNot(before),
          reason: "The pictures were made from another $file",
        );
      });
    }

    test("nothing that pub get writes again as it was", () {
      final before = FirstPictureFolder.stampOf(root.path, "lesson");
      File(
        p.join(root.path, "pubspec.lock"),
      ).setLastModifiedSync(DateTime(2030));
      expect(
        FirstPictureFolder.stampOf(root.path, "lesson"),
        before,
        reason: "Every flutter run does that before the app starts",
      );
    });

    test("nothing that a build makes from the shaders", () {
      final before = FirstPictureFolder.stampOf(root.path, "lesson");
      write("kit/flutter_scene_generated/opengl_es/sky.shaderbundle", "built");
      expect(
        FirstPictureFolder.stampOf(root.path, "lesson"),
        before,
        reason: "The app is built after the stamp is noted, and looks again",
      );
    });

    test("no change of another talk", () {
      final before = FirstPictureFolder.stampOf(root.path, "lesson");
      write("other/lib/other.dart", "// changed");
      expect(
        FirstPictureFolder.stampOf(root.path, "lesson"),
        before,
        reason: "The lesson does not use it",
      );
    });
  });

  test("a folder without packages has nothing that stands for it", () {
    Directory(p.join(root.path, ".dart_tool")).deleteSync(recursive: true);
    expect(
      FirstPictureFolder.stampOf(root.path, "lesson"),
      isNull,
      reason: "pub get has to run first",
    );
  });

  group("the folder of a talk", () {
    late FirstPictureFolder folder;
    setUp(() => folder = FirstPictureFolder.of(root.path, "lesson"));

    List<String> pictures() => [
      for (final file in Directory(folder.path).listSync())
        if (p.extension(file.path) == ".png") p.basename(file.path),
    ];

    test("gives back what it kept", () {
      expect(folder.stamp, isNull, reason: "There is nothing yet");
      folder
        ..keep("first", [1], stamp: "a")
        ..keep("second", [2], stamp: "a");
      final first = folder.find("first", stamp: "a");
      expect(first!.readAsBytesSync(), [1], reason: "That is its picture");
      expect(folder.find("third", stamp: "a"), isNull, reason: "Never kept");
      folder.keep("first", [3], stamp: "a");
      expect(folder.find("first", stamp: "a")!.readAsBytesSync(), [
        3,
      ], reason: "The last one counts");
      expect(pictures(), hasLength(2), reason: "The old file is gone");
    });

    test("holds nothing of older sources", () {
      folder.keep("first", [1], stamp: "a");
      expect(folder.find("first", stamp: "b"), isNull, reason: "It is old");
      folder.keep("second", [2], stamp: "b");
      expect(folder.stamp, "b", reason: "It starts afresh");
      expect(pictures(), hasLength(1), reason: "The old picture is gone");
    });

    test("keeps no more than its most", () {
      for (var at = 0; at <= FirstPictureFolder.most; at++) {
        folder.keep("$at", [at], stamp: "a");
      }
      expect(pictures(), hasLength(FirstPictureFolder.most), reason: "Full");
      expect(folder.find("0", stamp: "a"), isNull, reason: "The oldest goes");
    });

    test("survives a broken index and a missing picture", () {
      folder.keep("first", [1], stamp: "a");
      folder.find("first", stamp: "a")!.deleteSync();
      expect(folder.find("first", stamp: "a"), isNull, reason: "It is gone");
      File(p.join(folder.path, "pictures.json")).writeAsStringSync("{");
      expect(folder.find("first", stamp: "a"), isNull, reason: "Unreadable");
      folder.keep("first", [2], stamp: "a");
      expect(folder.find("first", stamp: "a")!.readAsBytesSync(), [
        2,
      ], reason: "It makes a new one");
    });
  });
}
