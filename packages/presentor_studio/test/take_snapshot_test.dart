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
    write("kit/hook/build.dart", "// builds the shaders");
    write("kit/shaders/sky.frag", "// sky");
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
    for (final file in ["hook/build.dart", "shaders/sky.frag"]) {
      expect(
        File(p.join(snapshot, "kit", file)).existsSync(),
        isTrue,
        reason: "The kit cannot be built again without $file",
      );
    }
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

  test("the sources of a package leave out what the app does not hold", () {
    final root = p.join(folder.path, "talks");
    void write(String name, String text) {
      final file = File(p.join(root, name));
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(text);
    }

    write("pubspec.yaml", "name: talks\nflutter:\n  assets:\n    - assets/\n");
    const inApp = ["pubspec.yaml", "lib/talk.dart", "assets/photo.png"];
    const besides = ["film.mp4", "notes/plan.md", "build/app.so"];
    for (final name in [...inApp.skip(1), ...besides]) {
      write(name, name);
    }
    expect(
      {
        for (final file in packageSources(root))
          p.posix.joinAll(p.split(p.relative(file.path, from: root))),
      },
      inApp.toSet(),
      reason: "A film saved in the talks folder should not build the app again",
    );
  });

  test(
    "a recording keeps the packages from outside the talks folder",
    () async {
      final workspace = p.join(folder.path, "workspace");
      final snapshot = p.join(folder.path, "source");
      void write(String name, String text) {
        final file = File(p.join(folder.path, name));
        file.parent.createSync(recursive: true);
        file.writeAsStringSync(text);
      }

      const graph = {
        "lesson": ["kit", "hosted"],
        "other": ["private"],
        "kit": ["shapes"],
        "shapes": <String>[],
        "hosted": ["override"],
        "override": <String>[],
        "private": <String>[],
      };
      const outside = ["kit", "shapes", "override", "private"];
      String placeOf(String name) => switch (name) {
        "hosted" => "cache/hosted-1.0.0",
        _ when outside.contains(name) => "shared/$name",
        _ => "workspace/$name",
      };
      write("workspace/pubspec.yaml", "name: workspace");
      for (final name in graph.keys) {
        write("${placeOf(name)}/pubspec.yaml", "name: $name");
        write("${placeOf(name)}/lib/$name.dart", 'const $name = "old $name";');
      }
      write(
        "shared/kit/pubspec.yaml",
        "name: kit\nflutter:\n  assets:\n    - art/logo.png\n",
      );
      write("shared/kit/art/logo.png", "logo");
      write("shared/kit/art/2.0x/logo.png", "sharp logo");
      write(
        "shared/kit/lib/kit.dart",
        'import "package:shapes/shapes.dart";\n'
            'const kit = "old kit with \$shapes";\n',
      );
      write(
        "cache/hosted-1.0.0/lib/hosted.dart",
        'export "package:override/override.dart";',
      );
      write(
        "workspace/lesson/bin/main.dart",
        'import "package:hosted/hosted.dart";\n'
            'import "package:kit/kit.dart";\n'
            'void main() => print("\$kit, \$override");\n',
      );
      write(
        "workspace/pubspec.lock",
        jsonEncode({
          "packages": {
            "hosted": {"source": "hosted", "version": "1.0.0"},
            for (final name in outside)
              name: {"source": "path", "version": "0.0.0"},
          },
        }),
      );
      write(
        "workspace/.dart_tool/package_config.json",
        jsonEncode({
          "configVersion": 2,
          "packages": [
            for (final name in graph.keys)
              {
                "name": name,
                "rootUri": "../../${placeOf(name)}",
                "packageUri": "lib/",
                "languageVersion": "3.10",
              },
          ],
        }),
      );
      write(
        "workspace/.dart_tool/package_graph.json",
        jsonEncode({
          "roots": ["lesson", "other"],
          "packages": [
            for (final MapEntry(key: name, value: deps) in graph.entries)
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
      expect(
        takeSourcesMatch(snapshot, workspace),
        isTrue,
        reason: "Nothing changed since the recording",
      );
      expect(
        Directory(snapshot)
            .listSync(recursive: true)
            .where((entity) => p.basename(entity.path) == "private.dart"),
        isEmpty,
        reason: "A package only another talk uses should stay out of it",
      );
      expect(
        Directory(snapshot)
            .listSync(recursive: true)
            .where((entity) => p.basename(entity.path) == "logo.png"),
        hasLength(2),
        reason: "A picture needs its sharp version as well",
      );

      write("shared/kit/art/3.0x/logo.png", "sharper logo");
      expect(
        takeSourcesMatch(snapshot, workspace),
        isFalse,
        reason: "A sharper picture that is new changes what a slide shows",
      );
      File(p.join(folder.path, "shared/kit/art/3.0x/logo.png")).deleteSync();

      write("shared/kit/lib/kit.dart", 'const kit = "new kit";');
      expect(
        takeSourcesMatch(snapshot, workspace),
        isFalse,
        reason: "Studio should see that a package outside the folder changed",
      );
      Directory(p.join(folder.path, "shared")).deleteSync(recursive: true);
      verifyTakeSources(snapshot);
      final replay = await Process.run(Platform.resolvedExecutable, [
        "--packages=${p.join(snapshot, ".dart_tool", "package_config.json")}",
        p.join(snapshot, "lesson", "bin", "main.dart"),
      ]);
      expect(
        "${replay.stdout}".trim(),
        "old kit with old shapes, old override",
        reason:
            "The recording should run what it was made with: ${replay.stderr}",
      );
      expect(
        takeSourcesMatch(snapshot, workspace),
        isFalse,
        reason: "A package that is gone is a change too",
      );
    },
  );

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
      write(
        ".dart_tool/package_graph.json",
        jsonEncode({"roots": <String>[], "packages": <Object>[]}),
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
