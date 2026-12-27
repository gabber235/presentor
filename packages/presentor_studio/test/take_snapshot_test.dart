import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_studio/presentor_studio.dart";
import "package:test/test.dart";

void main() {
  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync("take_sources"));
  tearDown(() => folder.deleteSync(recursive: true));

  test("a recording excludes the other talks known to the launcher", () async {
    final workspace = p.join(folder.path, "workspace");
    final snapshot = p.join(folder.path, "source");
    void write(String name, String text) {
      final file = File(p.join(workspace, name));
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(text);
    }

    const packages = {
      "launcher": ["lesson", "private"],
      "lesson": ["kit"],
      "kit": <String>[],
      "private": <String>[],
    };
    write("pubspec.yaml", "name: workspace");
    for (final MapEntry(key: name, value: deps) in packages.entries) {
      write(
        "$name/pubspec.yaml",
        jsonEncode({
          "name": name,
          if (name == "launcher") "presentor": {"launcher": true},
          "dependencies": {for (final dep in deps) dep: "any"},
          "flutter": {
            "assets": ["assets/"],
          },
        }),
      );
      write("$name/assets/photo", "photo of $name");
    }
    write(
      ".dart_tool/package_config.json",
      jsonEncode({
        "configVersion": 2,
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
          for (final MapEntry(key: name, value: deps) in packages.entries)
            {"name": name, "dependencies": deps, "devDependencies": []},
        ],
      }),
    );
    await snapshotTakeSources(
      workspace,
      snapshot,
      talk: "lesson",
      shared: SharedFiles(p.join(folder.path, ".files")),
    );
    verifyTakeSources(snapshot);
    expect(
      Directory(p.join(snapshot, "private")).existsSync(),
      isFalse,
      reason: "Recording a lesson should never copy another deck's photos",
    );
    expect(
      File(p.join(snapshot, "kit/assets/photo")).existsSync(),
      isTrue,
      reason: "The lesson needs its shared kit and assets",
    );
    for (final name in ["package_config", "package_graph"]) {
      expect(
        File(p.join(snapshot, ".dart_tool/$name.json")).readAsStringSync(),
        isNot(contains("private")),
        reason:
            "The renderer must resolve the same limited set of packages in $name",
      );
    }
    expect(
      takeSourcesMatch(snapshot, workspace),
      isTrue,
      reason:
          "Filtering the package graph should not count as a change to the deck",
    );
  });

  test(
    "a source snapshot retains local definitions and declared assets independently",
    () async {
      final workspace = p.join(folder.path, "workspace");
      final snapshot = p.join(folder.path, "source");
      void write(String name, String text) {
        final file = File(p.join(workspace, name));
        file.parent.createSync(recursive: true);
        file.writeAsStringSync(text);
      }

      write(
        "pubspec.yaml",
        "name: demo\nflutter:\n  assets:\n    - pictures/\n  fonts:\n    - family: Test\n      fonts:\n        - asset: font/test.ttf\n",
      );
      write("lib/demo.dart", "const color = 1;\n");
      write("pictures/photo.bin", "a private authorized asset");
      write("font/test.ttf", "font");
      write("pubspec.lock", "locked versions");
      write(".flutter-version", "3.50.3\n");
      write("packages/kit/pubspec.yaml", "name: kit\n");
      write("packages/kit/lib/kit.dart", "const kit = 2;\n");
      write(
        ".dart_tool/package_config.json",
        jsonEncode({
          "configVersion": 2,
          "packages": [
            {"name": "demo", "rootUri": "../", "packageUri": "lib/"},
            {
              "name": "kit",
              "rootUri": "../packages/kit/",
              "packageUri": "lib/",
            },
            {
              "name": "external",
              "rootUri": "file:///external/immutable-1.0/",
              "packageUri": "lib/",
            },
          ],
        }),
      );
      await snapshotTakeSources(
        workspace,
        snapshot,
        shared: SharedFiles(p.join(folder.path, ".files")),
      );
      verifyTakeSources(snapshot);
      expect(
        takeSourcesMatch(snapshot, workspace),
        isTrue,
        reason:
            "the current definition should match immediately after recording",
      );
      write("lib/demo.dart", "const color = 9;\n");
      expect(
        takeSourcesMatch(snapshot, workspace),
        isFalse,
        reason:
            "Studio should detect that its compiled definition differs from the archived one",
      );
      expect(
        File(p.join(snapshot, "lib/demo.dart")).readAsStringSync(),
        "const color = 1;\n",
        reason: "changed authoring code must not rewrite a recorded definition",
      );
      expect(
        File(p.join(snapshot, "pictures/photo.bin")).readAsStringSync(),
        "a private authorized asset",
        reason: "the recording needs its visual assets as well as code",
      );
      final config = File(p.join(snapshot, ".dart_tool/package_config.json"));
      final packages =
          (jsonDecode(config.readAsStringSync())["packages"] as List)
              .cast<Map>();
      expect(
        config.uri.resolve(packages[1]["rootUri"] as String).toFilePath(),
        "${p.join(snapshot, "packages", "kit")}${p.separator}",
        reason: "the compiler should resolve the archived local package",
      );
      expect(
        packages[2]["rootUri"],
        "file:///external/immutable-1.0/",
        reason: "immutable external versions retain their lockfile resolution",
      );
      File(
        p.join(snapshot, "lib/demo.dart"),
      ).writeAsStringSync("changed archive");
      expect(
        () => verifyTakeSources(snapshot),
        throwsFormatException,
        reason: "a modified archive must be diagnosed before executing it",
      );
    },
  );
}
