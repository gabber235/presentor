import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/presentor_cli.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:test/test.dart";

void main() {
  late Directory root;

  File file(String path) => File(p.join(root.path, path));

  void write(String path, String text) => file(path)
    ..createSync(recursive: true)
    ..writeAsStringSync(text);

  /// Lists the packages as pub does, with the version of each that never
  /// changes in place.
  void resolve({String presentor = "1.0.0"}) {
    final folders = {
      "talks": "../",
      "intro": "../talks/intro",
      "kit": "../kit",
      "other": "../talks/other",
      "presentor": "../cache/presentor-$presentor",
      "flutter": "../flutter/packages/flutter",
      for (final tool in _tools) tool: "../cache/$tool-1.0.0",
    };
    write(
      ".dart_tool/package_config.json",
      jsonEncode({
        "configVersion": 2,
        "flutterRoot": "../flutter",
        "pubCache": "../cache",
        "packages": [
          for (final MapEntry(key: name, value: uri) in folders.entries)
            {"name": name, "rootUri": uri, "packageUri": "lib/"},
        ],
      }),
    );
    write(
      ".dart_tool/package_graph.json",
      jsonEncode({
        "packages": [
          for (final name in folders.keys)
            {"name": name, "dependencies": <String>[]},
        ],
      }),
    );
  }

  setUp(() {
    root = Directory.systemTemp.createTempSync("talk_inputs");
    write(
      "pubspec.yaml",
      "name: talks\nworkspace: [talks/intro, talks/other, kit]\n",
    );
    write(
      "talks/intro/pubspec.yaml",
      "name: intro\ndependencies: {presentor: any, kit: any}\n"
          "presentor: {deck: intro}\n",
    );
    write("talks/other/pubspec.yaml", "name: other\npresentor: {deck: o}\n");
    write("kit/pubspec.yaml", "name: kit\n");
    write(
      "talks/intro/lib/intro.dart",
      'import "package:kit/kit.dart";\nimport "slides/first.dart";\n'
          "final intro = [First()];",
    );
    write("talks/intro/lib/slides/first.dart", "class First {}");
    write("kit/lib/kit.dart", "final gap = 1;");
    write("talks/intro/assets/map.png", "picture");
    write("talks/intro/fonts/plain.ttf", "font");
    write("talks/intro/shaders/glow.frag", "shader");
    write("flutter/bin/cache/flutter.version.json", '{"version": "3.50.3"}');
    resolve();
  });
  tearDown(() => root.deleteSync(recursive: true));

  TalkInputs? read() {
    final folder = TalksFolder.read(root.path);
    return TalkInputs.of(
      folder,
      folder.talks.singleWhere((talk) => talk.id == "intro"),
    );
  }

  void set(StudioCell cell, Duration? value) {
    final path = file("talks/intro/studio.db").path;
    final store = StudioStore.exists(path)
        ? StudioStore.open(path)
        : StudioStore.create(path);
    try {
      store.apply(StudioChange([RowEdit.cell(cell, value)]));
    } finally {
      store.close();
    }
  }

  test("packages are up to date until a pubspec or the lock file changes", () {
    final resolved = DateTime(2030);
    resolve();
    file(".dart_tool/package_config.json").setLastModifiedSync(resolved);
    bool isUpToDate() => TalksFolder.read(root.path).isUpToDate;
    expect(isUpToDate(), isTrue, reason: "Nothing changed since");
    for (final changed in ["talks/intro/pubspec.yaml", "pubspec.lock"]) {
      if (!file(changed).existsSync()) write(changed, "");
      file(changed).setLastModifiedSync(resolved.add(const Duration(days: 1)));
      expect(isUpToDate(), isFalse, reason: "$changed asks for others");
      file(changed).setLastModifiedSync(resolved);
      expect(isUpToDate(), isTrue, reason: "$changed is no longer newer");
    }
    file(".dart_tool/package_config.json").deleteSync();
    expect(isUpToDate(), isFalse, reason: "Nothing was fetched yet");
  });

  test("everything a talk is made of changes what stands for it", () {
    var before = read()!.digest;
    expect(read()!.digest, before, reason: "Nothing changed");

    final changes = <String, void Function()>{
      "its code": () =>
          write("talks/intro/lib/slides/first.dart", "class A {}"),
      "a package it uses": () => write("kit/lib/kit.dart", "final gap = 2;"),
      "a picture": () => write("talks/intro/assets/map.png", "another"),
      "a font": () => write("talks/intro/fonts/plain.ttf", "another"),
      "a shader": () => write("talks/intro/shaders/glow.frag", "another"),
      "a new file": () => write("talks/intro/assets/new.json", "{}"),
      "a file that is gone": () =>
          file("talks/intro/assets/new.json").deleteSync(),
      "its pubspec": () => write(
        "talks/intro/pubspec.yaml",
        "${file("talks/intro/pubspec.yaml").readAsStringSync()}flutter: {}\n",
      ),
      "the sounds of the folder": () => write("sounds/library.db", "sounds"),
      "another Presentor": () => resolve(presentor: "1.0.1"),
      "another Flutter": () =>
          write("flutter/bin/cache/flutter.version.json", '{"version": "4"}'),
    };
    for (final MapEntry(key: what, value: change) in changes.entries) {
      change();
      final now = read()!.digest;
      expect(now, isNot(before), reason: "It should see $what");
      before = now;
    }
  });

  test("a setting in the studio file changes it", () {
    final before = read()!.digest;
    final hold = StudioSetting.hold.on("First/rise");
    set(hold, 3.seconds);
    final held = read()!.digest;
    expect(held, isNot(before), reason: "A stage stays longer");
    set(hold, null);
    expect(read()!.digest, before, reason: "It is as it was");
  });

  test("audio changes the talk and no slide", () {
    final before = read()!;
    write("talks/intro/audio/0a.wav", "a voice");
    final after = read()!;
    expect(after.digest, isNot(before.digest), reason: "It may be missing");
    expect(after.shared, before.shared, reason: "No slide draws it");
  });

  test("what no slide shows changes nothing", () {
    final before = read()!.digest;
    write("talks/intro/README.md", "words");
    write("talks/intro/test/intro_test.dart", "void main() {}");
    write("talks/intro/build/film.mp4", "film");
    write("kit/flutter_scene_generated/manifest.json", "{}");
    write("talks/intro/rehearsals.json", "{}");
    write("talks/other/lib/other.dart", "final o = [];");
    expect(read()!.digest, before, reason: "None of these is in the talk");
  });

  test("the code is told apart by file, with what each uses", () {
    final code = read()!.code;
    expect(code.keys, {
      "intro/intro.dart",
      "intro/slides/first.dart",
      "kit/kit.dart",
    }, reason: "All code that can make a slide");
    expect(code["intro/intro.dart"]!.uses, {
      "kit/kit.dart",
      "intro/slides/first.dart",
    }, reason: "Each import leads to the file it names");
  });

  test("nothing can be told before pub has resolved the folder", () {
    file(".dart_tool/package_config.json").deleteSync();
    expect(read(), isNull, reason: "It is not known where the packages are");
  });
}

const _tools = [
  "presentor_cli",
  "presentor_test",
  "presentor_timing",
  "presentor_studio",
];
