/// The plan is only made on Linux: it needs a newer bash than a Mac has.
@TestOn("linux")
library;

import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:test/test.dart";

final _scripts = p.normalize(p.absolute("../../.github/scripts"));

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
      "ci_plan.sh",
      "affected_tests.sh",
      "space_tests.sh",
    ]) {
      final copy = p.join(root.path, ".github", "scripts", script);
      Directory(p.dirname(copy)).createSync(recursive: true);
      File(p.join(_scripts, script)).copySync(copy);
    }
    void package(String folder, {List<String> needs = const []}) => write(
      "$folder/pubspec.yaml",
      "name: ${p.basename(folder)}\n"
          "dependencies:\n"
          "${[for (final name in needs) "  $name: any\n"].join()}"
          "dev_dependencies:\n  test: any\n",
    );
    const folders = {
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
    write(
      "pubspec.yaml",
      "name: root\nworkspace:\n"
          "${[for (final folder in folders.keys) "  - $folder\n"].join()}"
          "dependencies:\n  path: any\n",
    );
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
}

/// The jobs of the plan that run or do not run.
const _jobs = [
  ...["core", "install", "devenv", "guard", "goldens"],
  ...["space_example", "scenes", "web", "desktop"],
];
