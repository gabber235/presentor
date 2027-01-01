/// The plan is only made on Linux: it needs a newer bash than a Mac has.
@TestOn("linux")
library;

import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/doctor/space_checks.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:test/test.dart";

final _repository = p.normalize(p.absolute("../.."));
final _scripts = p.join(_repository, ".github", "scripts");
final _check = p.join(_repository, "tool", "check.sh");

void main() {
  late Directory root;

  void write(String path, String text) => File(p.join(root.path, path))
    ..createSync(recursive: true)
    ..writeAsStringSync(text);

  String run(String program, List<String> arguments) {
    final result = Process.runSync(
      program,
      arguments,
      workingDirectory: root.path,
      environment: {"GITHUB_OUTPUT": "/dev/stdout"},
    );
    expect(result.exitCode, 0, reason: "$program $arguments: ${result.stderr}");
    return result.stdout as String;
  }

  void commit() {
    run("git", ["add", "--all"]);
    run("git", [
      ...["-c", "user.name=Test", "-c", "user.email=test@example.com"],
      ...["commit", "--quiet", "--message", "test: change"],
    ]);
  }

  setUp(() {
    root = Directory.systemTemp.createTempSync("ci_plan");
    addTearDown(() => root.deleteSync(recursive: true));
    for (final script in [
      for (final script in Directory(_scripts).listSync()) script.path,
      _check,
    ]) {
      final copy = p.join(root.path, p.relative(script, from: _repository));
      Directory(p.dirname(copy)).createSync(recursive: true);
      File(script).copySync(copy);
    }
    void package(String folder, {List<String> needs = const []}) => write(
      "$folder/pubspec.yaml",
      "name: ${p.basename(folder)}\n"
          "dependencies:\n"
          "${[for (final name in needs) "  $name: any\n"].join()}"
          "dev_dependencies:\n  test: any\n",
    );
    const folders = {
      "apps/launcher": <String>[],
      "packages/presentor_3d": <String>[],
      "packages/presentor_cli": <String>[],
      "packages/presentor_video": <String>[],
      "kits/lamp_kit": ["presentor_3d"],
      "kits/set_kit": ["lamp_kit", "stage_kit"],
      "kits/stage_kit": ["set_kit"],
      "examples/deep": ["set_kit"],
      "examples/flat": ["path"],
      "examples/untested": ["presentor_3d"],
    };
    folders.forEach((folder, needs) => package(folder, needs: needs));
    for (final talk in ["deep", "flat"]) {
      write("examples/$talk/lib/$talk.dart", "");
      write(
        "examples/$talk/test/talk_test.dart",
        "import \"package:$talk/$talk.dart\";\n",
      );
    }
    write("lib/root.dart", "export \"src/clock.dart\";\n");
    write("lib/src/clock.dart", "");
    write("test/clock_test.dart", "import \"package:root/root.dart\";\n");
    write("packages/presentor_cli/lib/template.dart", """
import "src/talk.dart";

const made = \"\"\"
import "package:presentor_video/video.dart";
\"\"\";
""");
    write("packages/presentor_cli/lib/src/talk.dart", "");
    write("packages/presentor_cli/bin/presentor.dart", """
import "package:presentor_cli/template.dart";
""");
    write("packages/presentor_cli/test/talk_test.dart", "");
    write("packages/presentor_video/lib/video.dart", "");
    write("packages/presentor_video/test/video_test.dart", """
import "package:presentor_video/video.dart";

import "support/player.dart";
""");
    write("packages/presentor_video/test/support/player.dart", "");
    for (final part in ["sky", "light"]) {
      write("packages/presentor_3d/lib/$part.dart", "");
      write("packages/presentor_3d/test/${part}_test.dart", """
import "package:presentor_3d/$part.dart";
""");
    }
    write("apps/launcher/dart_test.yaml", "tags:\n  guard:\n  space:\n");
    for (final (name, tags) in [
      ("pictures", ["golden"]),
      ("rooms", ["golden", "space"]),
      ("turns", ["guard"]),
    ]) {
      write(
        "apps/launcher/test/${name}_test.dart",
        "@Tags(${jsonEncode(tags)})\nlibrary;\n",
      );
    }
    write("third_party/engine/pubspec.yaml", "name: engine\n");
    write("third_party/engine/lib/engine.dart", "");
    write(
      "pubspec.yaml",
      "name: root\nworkspace:\n"
          "${[for (final folder in folders.keys) "  - $folder\n"].join()}"
          "dependencies:\n  path: any\n"
          "dependency_overrides:\n  engine:\n    path: third_party/engine\n",
    );
    write(".gitignore", "build/\n");
    run("git", ["init", "--quiet"]);
    commit();
  });

  Map<String, String> planAfter(String path, {bool draft = false}) {
    write(path, "changed");
    commit();
    final lines = run(".github/scripts/ci_plan.sh", [
      "HEAD~1",
      if (draft) "draft",
    ]);
    return {
      for (final line in const LineSplitter().convert(lines))
        line.split("=").first: line.substring(line.indexOf("=") + 1),
    };
  }

  /// What the check of a change to [path] would run: the command of each part.
  Map<String, String> checkAfter(String path) {
    write(
      path,
      File(p.join(root.path, path)).existsSync()
          ? "${File(p.join(root.path, path)).readAsStringSync()}\n"
          : "changed",
    );
    final lines = run("bash", ["tool/check.sh", "changed", "HEAD", "--list"]);
    return {
      for (final line in const LineSplitter().convert(lines))
        if (RegExp(r"^  (\S+): (.*)$").firstMatch(line) case final part?)
          part[1]!: part[2]!,
    };
  }

  List<(Object?, Object?)> talksIn(Map<String, String> plan) => [
    for (final talk in (jsonDecode(plan["talks"]!) as List).cast<Map>())
      (talk["dirs"], talk["flags"]),
  ];

  const flags = "--enable-impeller --enable-flutter-gpu";

  test("a talk that draws 3D through a kit of a kit is tested with it", () {
    final plan = planAfter("examples/deep/lib/deep.dart");
    expect(talksIn(plan), [
      ("examples/deep", flags),
    ], reason: "Without the two switches it has no 3D");
    expect(plan["scenes"], "true", reason: "Its pictures can have changed");
  });

  test("a plain talk is tested as before", () {
    final plan = planAfter("examples/flat/lib/flat.dart");
    expect(talksIn(plan), [
      ("examples/flat", ""),
    ], reason: "The switches draw what is flat a little differently");
    expect(plan["scenes"], "false", reason: "No talk with 3D has changed");
  });

  test("a talk without tests of its own still has its pictures compared", () {
    final plan = planAfter("examples/untested/lib/untested.dart");
    expect(talksIn(plan), isEmpty, reason: "It has nothing to run");
    expect(
      (plan["goldens"], plan["scenes"]),
      ("true", "true"),
      reason: "The launcher has pictures of every talk",
    );
  });

  test("each picture and each slide of a talk with 3D gets a job", () {
    List<String> scenesIn(Map<String, String> plan) => [
      for (final job in (jsonDecode(plan["scene_jobs"]!) as List).cast<Map>())
        "${job["tag"]} ${job["shard"]}/${job["shards"]}",
    ];

    expect(scenesIn(planAfter("examples/deep/lib/deep.dart")), [
      "golden 0/1",
      "guard 0/1",
    ], reason: "A talk without pictures yet should still be tested");
    for (final picture in ["deep/01_a_0", "deep/01_a_dark", "flat/01_b_dark"]) {
      write("apps/launcher/test/goldens/$picture.png", "");
    }
    expect(scenesIn(planAfter("examples/deep/lib/deep.dart", draft: true)), [
      "golden 0/2",
      "golden 1/2",
      "guard 0/1",
    ], reason: "Only the pictures of a talk with 3D take minutes each");
  });

  test("a pull request that is ready runs everything for the framework", () {
    final plan = planAfter("packages/presentor_video/lib/video.dart");
    expect(
      [for (final job in _jobs) plan[job]],
      everyElement("true"),
      reason: "It can be merged after this run",
    );
    expect(
      talksIn(plan).map((talk) => talk.$1),
      unorderedEquals(["examples/deep", "examples/flat"]),
      reason: "Every talk with tests stands on the framework",
    );
  });

  test("a new package is tested without a change to the plan", () {
    write("packages/presentor_chart/pubspec.yaml", "name: presentor_chart\n");
    write("packages/presentor_chart/lib/chart.dart", "");
    write(
      "packages/presentor_chart/test/chart_test.dart",
      "import \"package:presentor_chart/chart.dart\";\n",
    );
    final workspace = File(p.join(root.path, "pubspec.yaml"));
    workspace.writeAsStringSync(
      workspace.readAsStringSync().replaceFirst(
        "  - packages/presentor_video\n",
        "  - packages/presentor_video\n  - packages/presentor_chart\n",
      ),
    );
    commit();
    final ready = planAfter("packages/presentor_video/lib/video.dart");
    expect(jsonDecode(ready["packages"]!), [
      "cli",
      "video chart",
    ], reason: "The workspace names it, and it is quick to test");
    final draft = planAfter(
      "packages/presentor_chart/lib/chart.dart",
      draft: true,
    );
    expect(jsonDecode(draft["packages"]!), [
      "chart",
    ], reason: "Only its own test reaches the change");
  });

  test("tests every folder, also after one that fails", () {
    write(
      "examples/flat/pubspec.yaml",
      "name: flat\ndependencies:\n  flutter:\n    sdk: flutter\n",
    );
    write("packages/presentor_cli/fails", "");
    for (final tool in ["dart", "flutter"]) {
      write(
        "tools/$tool",
        "#!/usr/bin/env bash\n"
            "echo \"$tool \${PWD##*/}: \$*\"\n"
            "[[ ! -e fails ]]\n",
      );
      run("chmod", ["+x", "tools/$tool"]);
    }
    ProcessResult testEach(List<String> folders) => Process.runSync(
      ".github/scripts/test_each.sh",
      ["--shard-index", "1"],
      workingDirectory: root.path,
      environment: {
        "DIRS": folders.join(" "),
        "PATH": "${p.join(root.path, "tools")}:${Platform.environment["PATH"]}",
      },
    );

    final failed = testEach([
      "packages/presentor_cli",
      "examples/flat",
      "packages/presentor_video",
    ]);
    expect(
      const LineSplitter()
          .convert("${failed.stdout}")
          .where((line) => !line.startsWith("::endgroup")),
      [
        "::group::packages/presentor_cli",
        "dart presentor_cli: test --shard-index 1",
        "::group::examples/flat",
        "flutter flat: test --shard-index 1",
        "::group::packages/presentor_video",
        "dart presentor_video: test --shard-index 1",
        "::error::Tests failed in: packages/presentor_cli",
      ],
      reason: "One that fails should not hide the others",
    );
    expect(failed.exitCode, 1, reason: "The job has to fail with it");
    expect(
      testEach(["examples/flat"]).exitCode,
      0,
      reason: "Every test passed",
    );
  });

  test("a pull request that is ready also runs what only reaches the change "
      "through a text", () {
    write("packages/presentor_cli/test/engine_test.dart", """
const program = 'import "package:engine/engine.dart";';
""");
    commit();
    final plan = planAfter("third_party/engine/lib/engine.dart");
    expect(jsonDecode(plan["packages"]!), [
      "cli",
    ], reason: "Its test starts a program with the engine");
    expect(
      jsonDecode(plan["space_jobs"]!),
      hasLength(greaterThan(5)),
      reason: "Everything that draws 3D stands on the engine",
    );
    expect(plan["core"], "false", reason: "The framework does not use it");
  });

  test("the tags of a launcher test decide its job", () {
    for (final (name, job) in [
      ("pictures", "goldens"),
      ("rooms", "scenes"),
      ("turns", "guard"),
    ]) {
      write("apps/launcher/test/${name}_test.dart", "");
      run("git", ["checkout", "--quiet", "."]);
      final file = File(
        p.join(root.path, "apps/launcher/test/${name}_test.dart"),
      );
      file.writeAsStringSync("${file.readAsStringSync()}// changed\n");
      commit();
      final lines = run(".github/scripts/ci_plan.sh", ["HEAD~1", "draft"]);
      expect(
        [
          for (final job in ["goldens", "scenes", "guard"])
            if (lines.contains("$job=true\n")) job,
        ],
        [job],
        reason: "$name runs in $job only",
      );
    }
  });

  group("a check during work", () {
    test("runs a launcher test only the way its tags say", () {
      expect(checkAfter("apps/launcher/test/rooms_test.dart").keys, [
        "analyze",
        "apps_launcher-3d",
        "format",
      ], reason: "The other way has nothing to run, which fails");
      run("git", ["checkout", "--quiet", "."]);
      expect(
        checkAfter("apps/launcher/test/turns_test.dart").keys,
        unorderedEquals(["analyze", "apps_launcher", "format"]),
        reason: "It draws nothing in 3D",
      );
    });

    test("draws what gets its 3D through a kit as CI does", () {
      final parts = checkAfter("examples/deep/lib/deep.dart");
      expect(
        parts["examples_deep"],
        contains(flags),
        reason: "Without the two switches it has no 3D",
      );
      run("git", ["checkout", "--quiet", "."]);
      expect(
        checkAfter("examples/flat/lib/flat.dart")["examples_flat"],
        isNot(contains(flags)),
        reason: "The switches draw what is flat a little differently",
      );
    });
  });

  group("a draft", () {
    test("runs only the tests that reach the change", () {
      final plan = planAfter(
        "packages/presentor_video/lib/video.dart",
        draft: true,
      );
      expect(
        jsonDecode(plan["packages"]!),
        ["video"],
        reason:
            "The command line only has an import of it in the text of a file "
            "it makes",
      );
      expect(
        (plan["core"], plan["space_jobs"], plan["talks"]),
        ("false", "[]", "[]"),
        reason: "Nothing else uses it",
      );
    });

    test("follows what one file exports from another", () {
      final plan = planAfter("lib/src/clock.dart", draft: true);
      expect(
        plan["core"],
        "true",
        reason: "Its test uses the file through two",
      );
      expect(plan["packages"], "[]", reason: "No package uses it");
    });

    for (final (name, directive) in [
      ("the first", "export 'src/other.dart' if (dart.library.io) 'FILE';"),
      ("the last", "export 'FILE' if (dart.library.io) 'src/other.dart';"),
      ("a raw", "export r'FILE';"),
      (
        "a line of its own with",
        "export 'src/other.dart'\n"
            "    if (dart.library.js_interop) 'src/other.dart'\n"
            "    if (dart.library.io) 'FILE';",
      ),
      ("a second directive with", "export 'src/other.dart';export 'FILE';"),
    ]) {
      test("follows $name URI of a directive", () {
        write("lib/src/other.dart", "");
        write("lib/src/some.dart", "");
        write("lib/root.dart", directive.replaceFirst("FILE", "src/some.dart"));
        commit();
        for (final file in ["some", "other"]) {
          if (!directive.contains("other") && file == "other") continue;
          final plan = planAfter("lib/src/$file.dart", draft: true);
          expect(
            plan["core"],
            "true",
            reason: "On some platform the test uses $file.dart",
          );
        }
      });
    }

    for (final (name, text) in [
      ("imports a file that is not there", "import 'gone.dart';\n"),
      ("cannot be read", "import 'a\\u002edart';\n"),
      (
        "goes up to a folder it puts together",
        "final root = join(here, '..', '..');\n",
      ),
      ("goes up to a file it puts together", "final a = '../../\$name';\n"),
    ]) {
      test("runs a test that $name after any change", () {
        write("packages/presentor_video/test/video_test.dart", text);
        commit();
        final plan = planAfter("examples/flat/lib/flat.dart", draft: true);
        expect(jsonDecode(plan["packages"]!), [
          "video",
        ], reason: "Nobody knows what it uses");
      });
    }

    test("follows a path in a test that leaves its package", () {
      write(
        "packages/presentor_video/test/video_test.dart",
        "final tool = File('../../tool/make.dart');\n"
            "final talks = Directory('../../kits');\n",
      );
      write("tool/make.dart", "");
      write("kits/lamp_kit/lib/lamp.dart", "");
      commit();
      for (final (path, packages) in [
        ("tool/make.dart", ["video"]),
        ("kits/lamp_kit/lib/lamp.dart", ["video"]),
        ("examples/flat/lib/flat.dart", <String>[]),
      ]) {
        final plan = planAfter(path, draft: true);
        expect(
          jsonDecode(plan["packages"]!),
          packages,
          reason: "It reads a file and a folder, and nothing else",
        );
      }
    });

    test("runs of the 3D only the jobs with a test of the change", () {
      final plan = planAfter(
        "packages/presentor_3d/lib/light.dart",
        draft: true,
      );
      expect(jsonDecode(plan["space_jobs"]!), [
        "light 1/2",
        "light 2/2",
      ], reason: "The test of the sky does not use it");
    });

    test("counts what nothing imports for its whole package", () {
      final plan = planAfter(
        "packages/presentor_3d/shaders/sky.frag",
        draft: true,
      );
      expect(jsonDecode(plan["space_jobs"]!), [
        "light 1/2",
        "light 2/2",
        "other",
      ], reason: "Any test of the package can draw with a shader");
    });

    test("runs everything for a change to the lockfile", () {
      final plan = planAfter("pubspec.lock", draft: true);
      expect(
        [for (final job in _jobs) plan[job]],
        everyElement("true"),
        reason: "Every test runs on the packages it names",
      );
    });
  });

  group("a build hook after a restored cache", () {
    const notes = ".dart_tool/hooks_runner/presentor_3d/one";
    const made = "packages/presentor_3d/flutter_scene_generated";
    const engine = "pub cache/flutter_scene-1.0.0";

    void writeMade(String made) {
      write(
        "$made/manifest.json",
        const JsonEncoder.withIndent("  ").convert({
          "entries": [
            {"id": "space", "file": "vulkan/space.shaderbundle", "stamp": "a"},
          ],
        }),
      );
      write("$made/vulkan/space.shaderbundle", "");
    }

    setUp(() {
      for (final (package, uses) in [
        ("packages/presentor_3d", "flutter_scene/build_hooks.dart"),
        (engine, "scene3d/src/generated_assets/build_engine_assets.dart"),
        ("packages/sound", "hooks/hooks.dart"),
      ]) {
        write("$package/hook/build.dart", 'import "package:$uses";\n');
      }
      write(
        ".dart_tool/package_config.json",
        const JsonEncoder.withIndent("  ").convert({
          "packages": [
            {"name": "sound", "rootUri": "../packages/sound"},
            {
              "name": "flutter_scene",
              "rootUri": "${Uri.directory(p.join(root.path, engine))}",
            },
            {"name": "presentor_3d", "rootUri": "../packages/presentor_3d"},
          ],
        }),
      );
      write(".dart_tool/hooks_runner/sound/one/output.json", "");
      write(".dart_tool/hooks_runner/flutter_scene/one/output.json", "");
      writeMade("$engine/flutter_scene_generated");
      writeMade(made);
      write(
        "$notes/dependencies.dependencies_hash_file.json",
        jsonEncode({
          "file_system": [
            {"path": "/a.frag", "hash": 7, "size": 3, "last_modified": 12},
          ],
        }),
      );
    });

    bool exists(String path) =>
        FileSystemEntity.typeSync(p.join(root.path, path)) !=
        FileSystemEntityType.notFound;

    test("compares the content of its sources", () {
      run(".github/scripts/recheck_hooks.sh", []);
      final file = "$notes/dependencies.dependencies_hash_file.json";
      expect(jsonDecode(File(p.join(root.path, file)).readAsStringSync()), {
        "file_system": [
          {"path": "/a.frag", "hash": 7, "size": 3},
        ],
      }, reason: "With the time it would not look at the content");
    });

    test("keeps what is whole", () {
      run(".github/scripts/recheck_hooks.sh", []);
      expect(exists(notes), isTrue, reason: "Every file it made is there");
    });

    for (final gone in ["", "manifest.json", "vulkan/space.shaderbundle"]) {
      for (final (package, folder, other) in [
        ("presentor_3d", made, "flutter_scene"),
        ("flutter_scene", "$engine/flutter_scene_generated", "presentor_3d"),
      ]) {
        final what = gone.isEmpty ? "the whole folder" : gone;
        test("runs that of $package again when $what is gone", () {
          final path = p.join(root.path, folder, gone);
          gone.isEmpty
              ? Directory(path).deleteSync(recursive: true)
              : File(path).deleteSync();
          run(".github/scripts/recheck_hooks.sh", []);
          expect(
            exists(".dart_tool/hooks_runner/$package"),
            isFalse,
            reason: "It has to make the files again",
          );
          for (final kept in ["sound", other]) {
            expect(
              exists(".dart_tool/hooks_runner/$kept/one"),
              isTrue,
              reason: "What the hook of $kept made is still there",
            );
          }
        });
      }
    }

    test("has nothing to do before the first build", () {
      Directory(p.join(root.path, ".dart_tool")).deleteSync(recursive: true);
      run(".github/scripts/recheck_hooks.sh", []);
      expect(exists(".dart_tool"), isFalse, reason: "No hook has run yet");
    });
  });

  test("a full run tests every package of this repository", () {
    final result = Process.runSync(
      ".github/scripts/ci_plan.sh",
      ["all"],
      workingDirectory: _repository,
      environment: {"GITHUB_OUTPUT": "/dev/stdout"},
    );
    expect(result.exitCode, 0, reason: "${result.stderr}");
    final planned = const LineSplitter()
        .convert("${result.stdout}")
        .firstWhere((line) => line.startsWith("packages="));
    expect(
      [
        for (final job in jsonDecode(planned.split("=").last) as List)
          ...(job as String).split(" "),
        "3d",
      ],
      unorderedEquals([
        for (final package in Directory(
          p.join(_repository, "packages"),
        ).listSync())
          if (Directory(p.join(package.path, "test")).existsSync())
            p.basename(package.path).replaceFirst("presentor_", ""),
      ]),
      reason: "Each has one job, and presentor_3d has jobs of its own",
    );
  });

  test("the checks and the command line agree on which talk draws 3D", () {
    final result = Process.runSync(
      p.join(_scripts, "space_packages.sh"),
      [],
      workingDirectory: _repository,
    );
    final folder = TalksFolder.read(_repository);
    expect(
      const LineSplitter()
          .convert("${result.stdout}")
          .where((path) => path.startsWith("examples/")),
      unorderedEquals([
        for (final talk in folder.talks)
          if (folder.hasSpace(talk))
            p.relative(talk.package.path, from: _repository),
      ]),
      reason: "A talk should be tested the way it is drawn",
    );
  });
}

/// The jobs of the plan that run or do not run.
const _jobs = [
  ...["core", "install", "devenv", "guard", "goldens"],
  ...["space_example", "scenes", "web", "desktop"],
];
