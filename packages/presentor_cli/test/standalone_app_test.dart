import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/built_app.dart";
import "package:presentor_cli/src/standalone/standalone_app.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:test/test.dart";

void main() {
  late Directory root;
  late TalksFolder folder;

  void write(String path, String text) => File(p.join(root.path, path))
    ..createSync(recursive: true)
    ..writeAsStringSync(text);

  setUp(() {
    root = Directory.systemTemp.createTempSync("standalone_app");
    addTearDown(() => root.deleteSync(recursive: true));
    write("pubspec.yaml", """
name: folder
workspace: [launcher, talks/shown, talks/secret, kits/kit]
dependency_overrides:
  presentor: {path: framework}
  secret_tool: {path: tool}
""");
    write("launcher/pubspec.yaml", """
name: launcher
version: 1.2.3
resolution: workspace
dependencies:
  presentor: ^1.0.0
  shown: {path: ../talks/shown}
  secret: {path: ../talks/secret}
flutter:
  uses-material-design: true
presentor: {launcher: true}
""");
    write("launcher/lib/main.dart", "void main() {}\n");
    write("launcher/lib/talks.g.dart", "// secret\n");
    write("launcher/build/old.txt", "old");
    for (final talk in ["shown", "secret"]) {
      write(
        "talks/$talk/pubspec.yaml",
        "name: $talk\npresentor: {deck: ${talk}Deck}\n",
      );
    }
    write("kits/kit/pubspec.yaml", "name: kit\n");
    Map<String, Object?> package(String name, List<String> dependencies) => {
      "name": name,
      "dependencies": dependencies,
    };
    write(
      ".dart_tool/package_graph.json",
      jsonEncode({
        "packages": [
          package("launcher", ["presentor", "shown", "secret"]),
          package("shown", ["presentor", "kit"]),
          package("secret", ["presentor", "secret_tool"]),
          package("kit", const []),
          package("presentor", const []),
          package("secret_tool", const []),
        ],
      }),
    );
    folder = TalksFolder.read(root.path);
  });

  StandaloneApp appOf(String talk) => StandaloneApp(
    folder,
    folder.launcher!,
    name: talk,
    talks: [folder.talk(talk)!],
  );

  test("an app of one talk knows nothing of the others", () async {
    final app = appOf("shown");
    await app.prepare(BuildPlatform.web);

    final pubspec = File(p.join(app.path, "pubspec.yaml")).readAsStringSync();
    expect(
      pubspec,
      isNot(contains("secret")),
      reason: "another talk or its packages would bring their files along",
    );
    final json = jsonDecode(pubspec) as Map<String, Object?>;
    expect(json["dependency_overrides"], {
      "presentor": {"path": p.join(root.path, "framework")},
      "shown": {"path": p.join(root.path, "talks", "shown")},
      "kit": {"path": p.join(root.path, "kits", "kit")},
    }, reason: "what the talk needs should be found where the folder has it");
    expect(
      File(p.join(app.path, "lib/talks.g.dart")).readAsStringSync(),
      allOf(contains("shownDeck"), isNot(contains("secret"))),
      reason: "the app should open only its own talk",
    );
    expect(
      File(p.join(app.path, "build/old.txt")).existsSync(),
      isFalse,
      reason: "what was built for the launcher is not the app's",
    );
  });

  test("a next build follows the launcher and keeps its own cache", () async {
    final app = appOf("shown");
    await app.prepare(BuildPlatform.web);
    File(p.join(app.path, "build/cache.txt"))
      ..createSync(recursive: true)
      ..writeAsStringSync("cache");
    File(p.join(app.path, StandaloneApp.soundFolder, "old.wav"))
      ..createSync(recursive: true)
      ..writeAsStringSync("old");
    write("launcher/lib/main.dart", "void main() => run();\n");
    write("launcher/lib/extra.dart", "");
    await app.prepare(BuildPlatform.web);
    File(p.join(root.path, "launcher/lib/extra.dart")).deleteSync();
    await app.prepare(BuildPlatform.web);

    bool has(String path) => File(p.join(app.path, path)).existsSync();
    expect(
      File(p.join(app.path, "lib/main.dart")).readAsStringSync(),
      contains("run()"),
      reason: "a changed launcher file should be copied again",
    );
    expect(
      has("lib/extra.dart"),
      isFalse,
      reason: "a file the launcher lost should go",
    );
    expect(has("build/cache.txt"), isTrue, reason: "the cache makes it quick");
    expect(
      has("${StandaloneApp.soundFolder}/old.wav"),
      isFalse,
      reason: "sound of an earlier build should never ship",
    );
  });
}
