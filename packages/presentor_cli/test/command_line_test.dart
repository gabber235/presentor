@TestOn("!windows")
library;

import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/upgrade_command.dart";
import "package:presentor_cli/src/version.dart";
import "package:test/test.dart";

import "command_line_files.dart";

void main() {
  late CommandLine presentor;
  late Directory scratch;

  setUpAll(() async => presentor = await CommandLine.build());
  tearDownAll(() => presentor.dispose());
  setUp(() {
    scratch = Directory(
      Directory.systemTemp
          .createTempSync("talks_folder")
          .resolveSymbolicLinksSync(),
    );
    presentor.forgetCalls();
  });
  tearDown(() => scratch.deleteSync(recursive: true));

  File file(String path) => File(p.join(scratch.path, path));

  /// Makes a talks folder called talks and returns its path.
  Future<String> made() async {
    final result = await presentor.run([
      "create",
      "talks",
    ], folder: scratch.path);
    expect(result.exitCode, 0, reason: "create should work: ${result.stderr}");
    presentor.forgetCalls();
    return p.join(scratch.path, "talks");
  }

  /// Checks that [result] is an answer to a person and not a crash.
  void expectSaid(ProcessResult result, int code, Matcher said) {
    expect(
      result.stderr,
      allOf(said, isNot(contains("#0 "))),
      reason: "the command should say what is wrong, without a stack trace",
    );
    expect(result.exitCode, code, reason: "a script goes by the exit code");
  }

  group("presentor", () {
    test("says which version it is", () async {
      final version = await presentor.run(["--version"], folder: scratch.path);
      expect(
        version.stdout,
        "$cliVersion\n",
        reason: "--version should give the version alone",
      );
      final help = await presentor.run(["help"], folder: scratch.path);
      expect(
        help.stdout,
        allOf(
          contains("Presentor $cliVersion"),
          contains(
            "list, shoot, lint, check, probe, script, handout, timeline, film",
          ),
        ),
        reason: "help should name the version and every deck command",
      );
    });

    for (final command in [
      "create",
      "add",
      "talks",
      "run",
      "deck",
      "studio",
      "sounds",
      "rehearsals",
      "build",
      "generate",
      "setup",
      "upgrade",
      "doctor",
      "setup sync",
      "deck shoot",
      "sounds add",
      "studio clip set",
      "studio sound prune",
      "studio note offer",
      "upgrade --notes",
    ]) {
      test("$command --help works without a talks folder", () async {
        final words = command.split(" ");
        final result = await presentor.run([
          ...words,
          "--help",
        ], folder: scratch.path);
        expect(
          result.exitCode,
          0,
          reason: "help should succeed: ${result.stderr}",
        );
        expect(
          result.stdout,
          startsWith("presentor ${words.first}"),
          reason: "help should describe the Presentor command",
        );
        expect(presentor.calls, isEmpty, reason: "help should start no tools");
        expect(
          scratch.listSync(),
          isEmpty,
          reason: "help should write no files",
        );
      });
    }

    for (final command in ["run", "build", "setup sync"]) {
      test("$command --help leaves a talks folder alone", () async {
        final folder = await made();
        final result = await presentor.run([
          ...command.split(" "),
          "--help",
        ], folder: folder);
        expect(
          presentor.calls,
          isEmpty,
          reason: "help should never start Flutter",
        );
        expect(
          result.exitCode,
          0,
          reason: "help should succeed: ${result.stderr}",
        );
        expect(
          result.stdout,
          startsWith("presentor $command "),
          reason: "help should show the command syntax",
        );
        expect(
          Directory(p.join(folder, "build", "standalone")).existsSync(),
          isFalse,
          reason: "help should never prepare an app",
        );
      });
    }

    test("studio help does not promise to upgrade old files", () async {
      final result = await presentor.run([
        "studio",
        "help",
      ], folder: scratch.path);
      expect(
        result.stdout,
        isNot(
          contains("brings a studio file of an older Presentor up to date"),
        ),
        reason: "Studio refuses to write older schemas",
      );
    });

    for (final command in ["talks", "generate", "doctor", "upgrade"]) {
      test("$command refuses a flag it does not know", () async {
        final folder = await made();
        final result = await presentor.run([
          command,
          "--bogus",
        ], folder: folder);
        expectSaid(result, 64, contains('"--bogus"'));
        expect(
          presentor.calls,
          isEmpty,
          reason: "nothing should run for a call that is wrong",
        );
      });
    }

    test("a pubspec that does not read is named, not a crash", () async {
      final folder = await made();
      File(
        p.join(folder, "pubspec.yaml"),
      ).writeAsStringSync("\nbroken: [\n", mode: FileMode.append);
      for (final command in ["doctor", "talks"]) {
        expectSaid(
          await presentor.run([command], folder: folder),
          64,
          contains(p.join(folder, "pubspec.yaml")),
        );
      }
    });
  });

  group("presentor create", () {
    test("makes a folder and says how to go on in it", () async {
      final result = await presentor.run([
        "create",
        "My Talks",
      ], folder: scratch.path);
      expect(result.exitCode, 0, reason: "${result.stderr}");
      expect(
        result.stdout,
        contains("cd 'My Talks'\n"),
        reason: "a name with a space should be one word for the shell",
      );
      expect(
        file("My Talks/launcher/lib/talks.g.dart").readAsStringSync(),
        contains("myTalkDeck"),
        reason: "the launcher should know the first talk",
      );
    });

    for (final step in ["flutter create", "flutter pub get"]) {
      test("runs again after $step failed", () async {
        final failed = await presentor.run(
          ["create", "talks"],
          folder: scratch.path,
          failing: step,
          says: "no network",
        );
        expectSaid(failed, 1, contains("no network"));
        expect(
          scratch.listSync(),
          isEmpty,
          reason: "a half made folder would block the second try",
        );
        await made();
      });
    }

    test("keeps the empty folder it was given when it fails", () async {
      final given = Directory(p.join(scratch.path, "talks"))..createSync();
      await presentor.run(
        ["create", "talks"],
        folder: scratch.path,
        failing: "flutter pub get",
      );
      expect(
        given.listSync(),
        isEmpty,
        reason: "the folder was there before, so only what create made goes",
      );
    });

    test("makes nothing without Flutter", () async {
      final result = await presentor.run(
        ["create", "talks"],
        folder: scratch.path,
        flutter: false,
      );
      expectSaid(result, 1, contains("flutter"));
      expect(scratch.listSync(), isEmpty, reason: "no file should be made");
    });

    test("does not take a file for a folder", () async {
      file("talks").writeAsStringSync("mine");
      final result = await presentor.run([
        "create",
        "talks",
      ], folder: scratch.path);
      expectSaid(result, 64, contains("is a file"));
      expect(file("talks").readAsStringSync(), "mine", reason: "it is kept");
    });
  });

  group("presentor add", () {
    test("makes a talk that is its own in every file", () async {
      final folder = await made();
      final result = await presentor.run(["add", "routers"], folder: folder);
      expect(result.exitCode, 0, reason: "${result.stderr}");
      final files = Directory(p.join(folder, "talks", "routers"))
          .listSync(recursive: true)
          .whereType<File>()
          .map((file) => file.readAsStringSync())
          .join("\n");
      expect(
        files,
        allOf(contains("package:routers/"), isNot(contains("my_talk"))),
        reason: "no import or test should point at another talk",
      );
      expect(
        file("talks/launcher/lib/talks.g.dart").readAsStringSync(),
        allOf(contains("routersDeck"), contains("myTalkDeck")),
        reason: "the launcher should open both",
      );
    });

    test("leaves a workspace that finds the talk itself alone", () async {
      final folder = await made();
      final pubspec = File(p.join(folder, "pubspec.yaml"));
      final text = pubspec.readAsStringSync().replaceFirst(
        "talks/my_talk",
        "talks/*",
      );
      expect(text, contains("talks/*"), reason: "a glob should be there");
      pubspec.writeAsStringSync(text);
      final result = await presentor.run(["add", "second"], folder: folder);
      expect(result.exitCode, 0, reason: "${result.stderr}");
      expect(
        pubspec.readAsStringSync(),
        text,
        reason: "a talk listed twice is not a workspace",
      );
      expect(
        File(
          p.join(folder, "launcher", "lib", "talks.g.dart"),
        ).readAsStringSync(),
        contains("second"),
        reason: "the launcher should know the talk",
      );
    });

    test("leaves the folder as it was when it fails", () async {
      final folder = await made();
      final before = File(p.join(folder, "pubspec.yaml")).readAsStringSync();
      final result = await presentor.run(
        ["add", "routers"],
        folder: folder,
        failing: "dart pub add",
        says: "no network",
      );
      expectSaid(result, 1, contains("no network"));
      expect(
        (
          File(p.join(folder, "pubspec.yaml")).readAsStringSync(),
          Directory(p.join(folder, "talks", "routers")).existsSync(),
        ),
        (before, false),
        reason: "a half made talk would break every other command",
      );
    });
  });

  group("presentor upgrade", () {
    /// A folder whose talks were last moved to Presentor 0.1.0.
    Future<String> old() async {
      final folder = await made();
      final state = File(p.join(folder, ".presentor", "managed.json"));
      state.writeAsStringSync(
        jsonEncode(
          (jsonDecode(state.readAsStringSync()) as Map<String, Object?>)
            ..["version"] = "0.1.0"
            ..remove("migrated"),
        ),
      );
      return folder;
    }

    Future<ProcessResult> upgrade(
      String folder, {
      String failing = "nothing",
      String resolves = cliVersion,
    }) => presentor.run(
      ["upgrade"],
      folder: folder,
      failing: failing,
      resolves: resolves,
    );

    /// The version whose notes [folder] was last given.
    Object? migrated(String folder) =>
        (jsonDecode(
              File(
                p.join(folder, ".presentor", "managed.json"),
              ).readAsStringSync(),
            )
            as Map)["migrated"];

    final given = notesBetween("0.1.0", cliVersion);
    final notes = allOf([
      for (final (version, _) in given) contains("## Presentor $version"),
    ]);

    for (final step in ["flutter pub get", "dart fix"]) {
      test("gives the notes on the run after $step failed", () async {
        final folder = await old();
        final failed = await upgrade(folder, failing: step);
        expectSaid(failed, 1, contains("It broke."));
        expect(
          migrated(folder),
          isNot(cliVersion),
          reason: "the folder was not told how to move its talks yet",
        );
        final second = await upgrade(folder);
        expect(second.exitCode, 0, reason: "${second.stderr}");
        expect(
          second.stdout,
          notes,
          reason: "the notes say how to move the talks, so none may be lost",
        );
        expect(
          migrated(folder),
          cliVersion,
          reason: "the notes were given now",
        );
        final third = await upgrade(folder);
        expect(
          third.stdout,
          contains("Nothing left to do"),
          reason: "notes that were given are not given again",
        );
      });
    }

    test("changes nothing when a folder leads out of it", () async {
      final folder = await old();
      final outside = Directory(p.join(scratch.path, "outside"))..createSync();
      final skills = Directory(p.join(folder, ".claude", "skills"))
        ..deleteSync(recursive: true);
      Link(skills.path).createSync(outside.path);
      final runner = File(
        p.join(folder, "launcher", "macos", "Runner", "AppDelegate.swift"),
      )..writeAsStringSync("older");
      final before = File(p.join(folder, "pubspec.yaml")).readAsStringSync();
      expectSaid(
        await upgrade(folder),
        1,
        contains(p.join(".claude", "skills")),
      );
      expect(
        [
          runner.readAsStringSync(),
          File(p.join(folder, "pubspec.yaml")).readAsStringSync(),
          outside.listSync(),
        ],
        ["older", before, isEmpty],
        reason: "the whole plan is checked before the first step",
      );
      expect(
        presentor.calls,
        isNot(contains("flutter pub get")),
        reason: "an upgrade that cannot be finished should not start",
      );
    });

    test("still gives the notes after a sync of the skills", () async {
      final folder = await old();
      final synced = await presentor.run(["setup", "sync"], folder: folder);
      expect(synced.exitCode, 0, reason: "${synced.stderr}");
      expect(
        migrated(folder),
        "0.1.0",
        reason: "a sync moves no talk, so the upgrade is not done",
      );
      expect(
        (await upgrade(folder)).stdout,
        notes,
        reason: "a sync moves no talk, so its notes still wait",
      );
    });

    test("prints the notes again from a version on", () async {
      final result = await presentor.run([
        "upgrade",
        "--notes",
        "0.1.0",
      ], folder: scratch.path);
      expect(result.stdout, notes, reason: "an agent may have lost them");
    });

    test("changes nothing when pub gives another version", () async {
      final folder = await old();
      final runner = File(
        p.join(folder, "launcher", "macos", "Runner", "AppDelegate.swift"),
      )..writeAsStringSync("older");
      final result = await upgrade(folder, resolves: "0.1.1");
      expectSaid(result, 1, contains("0.1.1"));
      expect(
        runner.readAsStringSync(),
        "older",
        reason: "runner files of another version may not fit the framework",
      );
    });

    test("names a state file that does not read", () async {
      final folder = await made();
      File(p.join(folder, ".presentor", "managed.json")).writeAsStringSync("{");
      for (final command in [
        ["upgrade", "--check"],
        ["setup", "sync"],
      ]) {
        expectSaid(
          await presentor.run(command, folder: folder),
          1,
          contains("managed.json"),
        );
      }
    });
  });

  group("presentor deck", () {
    Future<ProcessResult> shoot(
      String folder, {
      String picture = "slide_01",
      String failing = "nothing",
      String says = "It broke.",
      int seconds = 0,
      List<String> options = const [],
    }) => presentor.run(
      ["deck", "shoot", "my_talk", "--jobs", "1", ...options],
      folder: folder,
      picture: picture,
      failing: failing,
      says: says,
      seconds: seconds,
    );

    Set<String> pictures(String folder) => {
      for (final file in Directory(
        p.join(folder, "build", "deck", "my_talk", "shoot"),
      ).listSync())
        if (file.path.endsWith(".png")) p.basename(file.path),
    };

    test("puts its results where it says they are", () async {
      final folder = await made();
      final result = await shoot(folder);
      expect(result.exitCode, 0, reason: "${result.stderr}");
      final path = RegExp("Made (.*)").firstMatch(result.stdout as String)![1]!;
      expect(
        File(path).existsSync(),
        isTrue,
        reason: "the report should name the picture where it ended up",
      );
      await shoot(folder, picture: "slide_02");
      expect(pictures(folder), {
        "slide_02.png",
      }, reason: "a next run replaces what the last one made");
    });

    for (final command in ["check", "lint"]) {
      for (final (problems, code) in [(2, 1), (0, 0)]) {
        test("$command exits $code with $problems problems, after its whole "
            "report", () async {
          final folder = await made();
          final results = p.join(folder, "build", "deck", "my_talk", command);
          for (final json in [false, true]) {
            final result = await presentor.run(
              ["deck", command, "my_talk", if (json) "--json"],
              folder: folder,
              problems: problems,
            );
            expect(
              result.exitCode,
              code,
              reason: "a script goes by it: ${result.stderr}",
            );
            expect(
              (result.stdout as String).trimRight(),
              File(
                p.join(results, json ? "report.json" : "report.txt"),
              ).readAsStringSync().trimRight(),
              reason: "the report is what there is to act on",
            );
            expect(
              File(p.join(results, "slide_01.png")).existsSync(),
              isTrue,
              reason: "the pictures show what is wrong",
            );
            expect(
              result.stderr,
              isEmpty,
              reason: "the report said it all, and nothing broke",
            );
          }
        });
      }
    }

    test("keeps what a person put in its folder", () async {
      final folder = await made();
      await shoot(folder);
      final results = p.join(folder, "build", "deck", "my_talk", "shoot");
      for (final name in ["mine.png", p.join("best", "one.png")]) {
        File(p.join(results, name))
          ..createSync(recursive: true)
          ..writeAsStringSync("mine");
      }
      await shoot(folder, picture: "slide_02");
      expect(pictures(folder), {
        "slide_02.png",
        "mine.png",
      }, reason: "only what an earlier run made is replaced");
      expect(
        File(p.join(results, "best", "one.png")).existsSync(),
        isTrue,
        reason: "a folder of the person's own stays too",
      );
    });

    for (final (name, path) in [
      ("next to the report", p.join("film", "mine.mp4")),
      ("where the last film was", p.join("film", "my_talk-light.mp4")),
      ("in a folder of its own", p.join("film", "good", "mine.mp4")),
    ]) {
      test("keeps the film it was asked to put $name", () async {
        final folder = await made();
        Future<ProcessResult> film(List<String> options) => presentor.run([
          ...["deck", "film", "my_talk", "--jobs", "1", ...options],
        ], folder: folder);
        await film([]);
        final output = p.join("build", "deck", "my_talk", path);
        final result = await film(["--output", output, "--captions"]);
        expect(result.exitCode, 0, reason: "${result.stderr}");
        final said = RegExp(
          "Film (.*)",
        ).firstMatch(result.stdout as String)![1]!;
        expect(said, p.join(folder, output), reason: "it says where it is");
        for (final file in [said, p.setExtension(said, ".srt")]) {
          expect(
            File(file).existsSync(),
            isTrue,
            reason: "finishing a run should not remove what it made: $file",
          );
        }
      });
    }

    test("a failed run keeps the pictures and names the reason", () async {
      final folder = await made();
      await shoot(folder);
      final failed = await shoot(
        folder,
        failing: "flutter test",
        says: [
          "talks/my_talk/lib/my_talk.dart:3:1: Error: Expected ';'",
          for (var line = 0; line < 100; line++) "warning: $line is unused",
        ].join("\n"),
      );
      expectSaid(
        failed,
        1,
        allOf(
          contains("my_talk.dart:3:1: Error: Expected ';'"),
          contains("shoot.log"),
          isNot(contains("warning: 50")),
        ),
      );
      expect(pictures(folder), {
        "slide_01.png",
      }, reason: "a typo should not cost the last good pictures");
      expect(
        File(
          p.join(folder, "build", "deck", "my_talk", "shoot.log"),
        ).readAsStringSync(),
        contains("warning: 99"),
        reason: "the whole log should be there to read",
      );
    });

    test("two runs on one talk both finish", () async {
      final folder = await made();
      final results = await Future.wait([
        shoot(folder, picture: "slide_01", seconds: 2),
        shoot(folder, picture: "slide_02", seconds: 1),
      ]);
      expect(
        [for (final result in results) result.exitCode],
        [0, 0],
        reason: [for (final result in results) result.stderr].join("\n"),
      );
      expect(pictures(folder), {
        "slide_01.png",
        "slide_02.png",
      }, reason: "neither run should remove what the other just made");
    });

    for (final command in ["shoot", "probe", "script", "handout", "film"]) {
      test("$command without a talk is no success", () async {
        final folder = await made();
        expectSaid(
          await presentor.run(["deck", command], folder: folder),
          64,
          contains("presentor deck $command my_talk"),
        );
      });
    }

    test("a take that is no recording is named", () async {
      final folder = await made();
      expectSaid(
        await presentor.run([
          ...["deck", "film", "my_talk", "--take", "bogus"],
        ], folder: folder),
        64,
        allOf(contains(p.join(folder, "bogus")), contains("take.jsonl")),
      );
    });

    test("an app that lost its main file is named", () async {
      final folder = await made();
      Directory(p.join(folder, "launcher", "lib")).deleteSync(recursive: true);
      expectSaid(
        await shoot(folder),
        1,
        contains(p.join(folder, "launcher", "lib", "main.dart")),
      );
    });
  });

  group("presentor doctor", () {
    test("answers before it builds, and fails when the talks do not", () async {
      final folder = await made();
      final result = await presentor.run(
        ["doctor"],
        folder: folder,
        failing: "flutter test",
        says: "talks/my_talk/lib/my_talk.dart:3:1: Error: Expected ';'",
      );
      expect(
        result.stdout,
        allOf(
          contains("my_talk.dart:3:1: Error: Expected ';'"),
          isNot(contains("No problems")),
          contains("Not checked, since this folder is not in git"),
        ),
        reason: "a talk that does not compile cannot be presented",
      );
      expect(result.exitCode, 1, reason: "a problem should fail the command");
    });
  });

  group("presentor studio", () {
    for (final (words, said) in [
      (["clip", "set", "my_talk"], "<id> is missing"),
      (["pin", "a", "b", "c", "d"], '"d" is one word too many'),
      (["clip", "sett", "my_talk"], "clip add, clip set, clip put, clip rm"),
      (["bogus"], '"bogus"'),
      (["merge", "a.db", "b.db", "c.db"], "base (a.db) does not exist"),
    ]) {
      test("${words.join(" ")} says what is wrong in a few lines", () async {
        final result = await presentor.run([
          "studio",
          ...words,
        ], folder: scratch.path);
        expectSaid(result, words.first == "merge" ? 2 : 64, contains(said));
        expect(
          LineSplitter.split(result.stderr as String).length,
          lessThan(8),
          reason: "the whole manual hides what is wrong",
        );
      });
    }
  });
}
