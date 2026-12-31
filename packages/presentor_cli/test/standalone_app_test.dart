import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/built_app.dart";
import "package:presentor_cli/src/command_exception.dart";
import "package:presentor_cli/src/create/runner_files.dart";
import "package:presentor_cli/src/create/space_runner_files.dart";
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
        "name: $talk\n"
            "dependencies: {${talk == "shown" ? "kit" : "secret_tool"}: any}\n"
            "presentor: {deck: ${talk}Deck}\n",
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
          package("shown", ["kit"]),
          package("secret", ["secret_tool"]),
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

  group("in a folder that also has a talk with 3D", () {
    void writeRunners(Map<String, String> files) {
      for (final MapEntry(key: path, value: text) in files.entries) {
        write("launcher/$path", text);
      }
    }

    void useSpace() {
      write(
        "talks/secret/pubspec.yaml",
        "name: secret\n"
            "dependencies: {presentor_3d: any}\n"
            "presentor: {deck: secretDeck}\n",
      );
      folder = TalksFolder.read(root.path);
    }

    test("a flat talk gets the plain runner on every desktop", () async {
      useSpace();
      writeRunners(spaceRunnerFiles);
      final app = appOf("shown");
      await app.prepare(BuildPlatform.linux);
      for (final path in spaceRunnerFiles.keys) {
        final file = File(p.join(app.path, path));
        expect(
          file.existsSync() ? file.readAsStringSync() : null,
          path == linuxRunner ? plainLinuxRunner : runnerFiles[path],
          reason: "$path of a flat talk has nothing of 3D",
        );
      }
      expect(
        File(p.join(root.path, "launcher", linuxRunner)).readAsStringSync(),
        spaceRunnerFiles[linuxRunner],
        reason: "the launcher itself still draws the other talk",
      );
    });

    test("the talk with 3D keeps what it needs, or says so", () async {
      useSpace();
      writeRunners({linuxRunner: plainLinuxRunner, ...runnerFiles});
      await expectLater(
        appOf("secret").prepare(BuildPlatform.linux),
        throwsA(
          isA<CommandException>().having(
            (error) => error.message,
            "message",
            contains("presentor upgrade"),
          ),
        ),
        reason: "an app that cannot draw its talk should not be built",
      );
      writeRunners(spaceRunnerFiles);
      final app = appOf("secret");
      await app.prepare(BuildPlatform.linux);
      for (final MapEntry(key: path, value: text) in spaceRunnerFiles.entries) {
        expect(
          File(p.join(app.path, path)).readAsStringSync(),
          text,
          reason: "$path is that of the launcher",
        );
      }
    });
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

  test("an app of one talk is that talk to the system", () async {
    write("launcher/macos/Runner/Configs/AppInfo.xcconfig", """
PRODUCT_NAME = launcher
PRODUCT_BUNDLE_IDENTIFIER = com.example.launcher
PRODUCT_COPYRIGHT = Copyright © 2026 com.example. All rights reserved.
""");
    write("launcher/linux/CMakeLists.txt", """
set(BINARY_NAME "launcher")
set(APPLICATION_ID "com.example.launcher")
""");
    write("launcher/linux/runner/my_application.cc", """
gtk_header_bar_set_title(header_bar, "launcher");
gtk_window_set_title(window, "launcher");
""");
    write("launcher/windows/runner/Runner.rc", r"""
VALUE "CompanyName", "com.example" "\0"
VALUE "FileDescription", "launcher" "\0"
VALUE "InternalName", "launcher" "\0"
VALUE "LegalCopyright", "Copyright (C) 2026 com.example. All rights reserved." "\0"
VALUE "OriginalFilename", "launcher.exe" "\0"
VALUE "ProductName", "launcher" "\0"
""");
    final app = StandaloneApp(
      folder,
      folder.launcher!,
      name: "shown_twice",
      talks: [folder.talk("shown")!],
      ownName: true,
    );
    await app.prepare(BuildPlatform.web);

    String made(String path) => File(p.join(app.path, path)).readAsStringSync();
    final macos = made("macos/Runner/Configs/AppInfo.xcconfig");
    final linux = made("linux/CMakeLists.txt");
    final window = made("linux/runner/my_application.cc");
    final windows = made("windows/runner/Runner.rc");
    expect(
      [macos, linux, window, windows].join(),
      isNot(contains("com.example")),
      reason: "an audience should never see the example of flutter create",
    );
    for (final file in [macos, linux]) {
      expect(
        file,
        contains("presentor.talks.shown-twice"),
        reason: "each talk needs an id of its own that stays the same",
      );
    }
    for (final file in [macos, window, windows]) {
      expect(
        file,
        contains("Shown Twice"),
        reason: "the system should show the name of the talk",
      );
    }
    expect(
      linux,
      contains('set(BINARY_NAME "launcher")'),
      reason: "the build finds the executable by the launcher's name",
    );
  });

  test("the app of a launcher with an id of its own is below it", () async {
    write(
      "launcher/macos/Runner/Configs/AppInfo.xcconfig",
      "PRODUCT_NAME = Lectures\n"
          "PRODUCT_BUNDLE_IDENTIFIER = org.school.lectures\n"
          "PRODUCT_COPYRIGHT = Copyright © 2026 The school.\n",
    );
    final app = StandaloneApp(
      folder,
      folder.launcher!,
      name: "shown",
      talks: [folder.talk("shown")!],
      ownName: true,
    );
    await app.prepare(BuildPlatform.web);
    expect(
      File(
        p.join(app.path, "macos", "Runner", "Configs", "AppInfo.xcconfig"),
      ).readAsStringSync(),
      allOf(
        contains("org.school.lectures.shown\n"),
        contains("Copyright © 2026 The school."),
      ),
      reason: "what the presenter chose should stay",
    );
  });
}
