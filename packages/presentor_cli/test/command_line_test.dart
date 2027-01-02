@TestOn("!windows")
library;

import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/upgrade_command.dart";
import "package:presentor_cli/src/version.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:test/test.dart";

import "command_line_files.dart";
import "studio_test_files.dart";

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
          matches(RegExp(r"\n  list .*\n  check .*\n  shoot .*\n  film ")),
          isNot(contains("\n  app ")),
        ),
        reason: "help should name the version and what an agent needs",
      );
    });

    test("answers a command that is gone with those there are", () async {
      for (final command in [
        ["deck", "lint", "my_talk"],
        ["talks"],
        ["doctor"],
        ["rehearsals"],
      ]) {
        final result = await presentor.run(command, folder: scratch.path);
        expectSaid(
          result,
          64,
          allOf(
            contains('Unknown command "${command.first}"'),
            contains("\n  check "),
          ),
        );
      }
    });

    for (final command in ["list", "generate", "check", "upgrade"]) {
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
      for (final command in ["check", "list"]) {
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

  group("what looks at slides", () {
    Future<ProcessResult> shoot(
      String folder, {
      String picture = "slide_01",
      String failing = "nothing",
      String says = "It broke.",
      int seconds = 0,
      List<String> options = const [],
    }) => presentor.run(
      ["shoot", "my_talk", "--jobs", "1", ...options],
      folder: folder,
      picture: picture,
      failing: failing,
      says: says,
      seconds: seconds,
    );

    Set<String> pictures(String folder) => {
      for (final file in Directory(
        p.join(folder, "build", "shoot", "my_talk"),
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

    test("keeps what a person put in its folder", () async {
      final folder = await made();
      await shoot(folder);
      final results = p.join(folder, "build", "shoot", "my_talk");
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
      ("next to the report", "mine.mp4"),
      ("where the last film was", "my_talk-light.mp4"),
      ("in a folder of its own", p.join("good", "mine.mp4")),
    ]) {
      test("keeps the film it was asked to put $name", () async {
        final folder = await made();
        Future<ProcessResult> film(List<String> options) => presentor.run([
          ...["film", "my_talk", "--jobs", "1", ...options],
        ], folder: folder);
        await film([]);
        final output = p.join("build", "film", "my_talk", path);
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

    group("draws 3D for", () {
      const flags = "--enable-impeller --enable-flutter-gpu";
      const commands = [
        ["shoot", "my_talk"],
        ["build", "my_talk", "pdf"],
        ["film", "my_talk"],
        ["check", "my_talk"],
      ];

      /// Has the talk of [folder] depend on [name] next to what it has.
      void depend(String folder, String name) {
        final pubspec = File(
          p.join(folder, "talks", "my_talk", "pubspec.yaml"),
        );
        pubspec.writeAsStringSync(
          pubspec.readAsStringSync().replaceFirst(
            "\ndependencies:\n",
            "\ndependencies:\n  $name: any\n",
          ),
        );
      }

      /// Whether Flutter drew 3D for every run of [arguments].
      Future<bool> draws(String folder, List<String> arguments) async {
        presentor.forgetCalls();
        final result = await presentor.run([
          ...arguments,
          if (arguments.first != "build") ...["--jobs", "1"],
        ], folder: folder);
        if (arguments.first != "check") {
          expect(result.exitCode, 0, reason: "${result.stderr}");
        }
        final tests = [
          for (final call in presentor.calls)
            if (call.startsWith("flutter test")) call,
        ];
        expect(tests, isNotEmpty, reason: "$arguments should draw something");
        return tests.every((call) => call.contains(flags));
      }

      test("a talk that uses it, and not for a plain one", () async {
        final folder = await made();
        for (final command in commands) {
          expect(
            await draws(folder, command),
            isFalse,
            reason: "A plain talk is drawn as before by $command",
          );
        }
        depend(folder, "presentor_3d");
        for (final command in commands) {
          expect(
            await draws(folder, command),
            isTrue,
            reason: "$command cannot draw 3D without the two switches",
          );
        }
      });

      test("a talk that uses it through a package", () async {
        final folder = await made();
        depend(folder, "set_kit");
        File(p.join(folder, ".dart_tool", "package_graph.json"))
          ..createSync(recursive: true)
          ..writeAsStringSync(
            jsonEncode({
              "packages": [
                {
                  "name": "set_kit",
                  "dependencies": ["lamp_kit"],
                },
                {
                  "name": "lamp_kit",
                  "dependencies": ["presentor_3d"],
                },
              ],
            }),
          );
        expect(
          await draws(folder, ["shoot", "my_talk"]),
          isTrue,
          reason: "The 3D of a kit is in the talk as much as its own",
        );
      });

      test("a sketch that uses it", () async {
        final folder = await made();
        final sketch = File(p.join(folder, "sketch.dart"));
        for (final (package, drawn) in [
          ("presentor", false),
          ("presentor_3d", true),
        ]) {
          sketch.writeAsStringSync(
            'import "package:$package/$package.dart";\n'
            'Deck get deck => Deck(title: "One", slides: []);\n',
          );
          expect(
            await draws(folder, ["shoot", "sketch.dart"]),
            drawn,
            reason: "What $package needs is what the sketch needs",
          );
        }
      });

      test("a sketch whose other files use it", () async {
        final folder = await made();
        void write(String path, String text) => File(p.join(folder, path))
          ..createSync(recursive: true)
          ..writeAsStringSync(text);
        write(
          "sketch.dart",
          "export\n    'scenes/room.dart'\n    show sketch;\n",
        );
        for (final (package, drawn) in [
          ("presentor", false),
          ("presentor_3d", true),
        ]) {
          write(
            "scenes/room.dart",
            'import "../sketch.dart";\n'
                'import "gone.dart";\n'
                'import "flat.dart" if (dart.library.io) "deep.dart";\n'
                "Deck get sketch => look();\n",
          );
          write("scenes/flat.dart", "Deck look() => Deck();\n");
          write(
            "scenes/deep.dart",
            'import "package:$package/$package.dart";\n'
                "Deck look() => Deck();\n",
          );
          expect(
            await draws(folder, ["shoot", "sketch.dart"]),
            drawn,
            reason: "$package comes in through files that name each other",
          );
        }
      });

      test("a sketch by its directives alone", () async {
        final folder = await made();
        File(p.join(folder, "room.dart")).writeAsStringSync(
          'import "package:presentor_3d/presentor_3d.dart";\n',
        );
        for (final (text, drawn) in [
          ('export r"room.dart";\n', true),
          (r'export "\u0072oom.dart";', true),
          ('@Badge<int>()\nlibrary;\nexport "room.dart";\n', true),
          ("const help = '''\nimport \"room.dart\";\n''';\n", false),
        ]) {
          File(p.join(folder, "sketch.dart")).writeAsStringSync(text);
          expect(
            await draws(folder, ["shoot", "sketch.dart"]),
            drawn,
            reason: "Dart decides what $text takes in",
          );
        }
      });

      test("a sketch of which the top cannot be read", () async {
        final folder = await made();
        File(p.join(folder, "sketch.dart")).writeAsStringSync(
          '@Badge("\${name("a")}")\nlibrary;\n'
          'import "package:presentor_3d/presentor_3d.dart";\n',
        );
        expect(
          await draws(folder, ["shoot", "sketch.dart"]),
          isTrue,
          reason: "Flat slides also draw with the switches, and 3D only so",
        );
      });
    });

    group("a film of a talk with choices that are still open", () {
      const one =
          "1 choice left in this talk. The video uses the current version.";
      const three =
          "3 choices left in this talk. The video uses the current versions.";

      Future<String> open(int count) async {
        final folder = await made();
        StudioStore.create(p.join(folder, "talks", "my_talk", "studio.db"))
          ..apply(
            StudioChange([
              for (var at = 0; at < count; at++)
                if (StudioConflict(
                      table: StudioTable.settings.name,
                      key: ["knob$at", StudioSetting.knob.name],
                      column: SettingField.value.columnName,
                      base: "1.0",
                      ours: "2.0",
                      theirs: "3.0",
                    )
                    case final conflict)
                  RowEdit(
                    StudioTable.conflicts,
                    conflict.spot,
                    conflict.toRow(),
                  ),
            ]),
          )
          ..close();
        return folder;
      }

      Future<ProcessResult> film(
        String folder, {
        String failing = "nothing",
        List<String> options = const [],
        String? studioJob,
      }) => presentor.run(
        ["film", "my_talk", "--jobs", "1", ...options],
        folder: folder,
        failing: failing,
        studioJob: studioJob,
      );

      for (final (count, said) in [(0, ""), (1, "$one\n"), (3, "$three\n")]) {
        test("says so once, with $count", () async {
          final result = await film(await open(count), options: ["--json"]);
          expect(
            result.stderr,
            said,
            reason: "it should be all it says beside the report",
          );
          expect(
            jsonDecode(result.stdout as String),
            isA<Map<String, Object?>>(),
            reason: "a script should still read the report",
          );
          expect(result.exitCode, 0, reason: "an open choice is no failure");
        });
      }

      test("keeps the exit code of a film that failed", () async {
        final result = await film(await open(3), failing: "flutter test");
        expectSaid(result, 1, startsWith("$three\n"));
        expect(
          three.allMatches(result.stderr as String),
          hasLength(1),
          reason: "it should be said once",
        );
      });

      test("leaves it to Studio when that makes the film", () async {
        const job = ".presentor-export-1-2-3";
        final folder = await open(3);
        final result = await film(
          folder,
          options: ["--output", p.join(folder, "$job.mp4")],
          studioJob: job,
        );
        expect(
          (result.exitCode, result.stderr),
          (0, ""),
          reason: "the export window says it before the film starts",
        );
      });

      test("says nothing where no film is made", () async {
        final result = await shoot(await open(3));
        expect(result.exitCode, 0, reason: "it should be no failure");
        expect(
          result.stderr,
          isNot(contains("choice")),
          reason: "the sentence is about a film",
        );
      });
    });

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
          contains(p.join("shoot", "my_talk.log")),
          isNot(contains("warning: 50")),
        ),
      );
      expect(pictures(folder), {
        "slide_01.png",
      }, reason: "a typo should not cost the last good pictures");
      expect(
        File(
          p.join(folder, "build", "shoot", "my_talk.log"),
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

    test("two commands that start at once let Flutter fill its folder one "
        "after the other", () async {
      final folder = await made();
      final results = await Future.wait([
        for (final command in ["check", "shoot"])
          presentor.run(
            [command, "my_talk", "--jobs", "1"],
            folder: folder,
            secondsToStart: 1.5,
          ),
      ]);
      expect(
        [for (final result in results) result.exitCode],
        [0, 0],
        reason: [for (final result in results) result.stderr].join("\n"),
      );
      expect(
        presentor.calls,
        isNot(contains(contains("twice"))),
        reason: "Two that fill it at once leave files nobody can read",
      );
      expect(
        [
          for (final result in results)
            ...const LineSplitter().convert("${result.stderr}"),
        ],
        contains("Waiting for another presentor command that is starting."),
        reason: "The second should say why it takes longer",
      );
    });

    group("the timeline runs in the package", () {
      Future<List<String>> testsOf(String folder, List<String> command) async {
        presentor.forgetCalls();
        await presentor.run(command, folder: folder);
        return [
          for (final call in presentor.calls)
            if (call.startsWith("flutter test"))
              p.posix.joinAll(
                p.split(p.relative(call.split(" ")[2], from: folder)).take(2),
              ),
        ];
      }

      test("of its talk, which needs no library that plays sound", () async {
        final folder = await made();
        expect(
          await testsOf(folder, [
            "studio",
            "set",
            "my_talk",
            "none",
            "hold=1s",
          ]),
          ["talks/my_talk"],
          reason: "The launcher takes minutes to build the first time",
        );
        expect(await testsOf(folder, ["shoot", "my_talk", "--jobs", "1"]), [
          "launcher/build",
        ], reason: "What draws finds the pictures of a talk only there");
      });

      test("of the launcher when the talk has no presentor_test", () async {
        final folder = await made();
        final pubspec = File(
          p.join(folder, "talks", "my_talk", "pubspec.yaml"),
        );
        pubspec.writeAsStringSync(
          pubspec.readAsStringSync().replaceFirst(
            RegExp(r"\n  presentor_test:[^\n]*(\n    [^\n]*)*"),
            "",
          ),
        );
        expect(
          await testsOf(folder, [
            "studio",
            "set",
            "my_talk",
            "none",
            "hold=1s",
          ]),
          ["launcher/build"],
          reason: "The talk cannot run the test itself",
        );
      });
    });

    for (final command in ["shoot", "film"]) {
      test("$command without a talk is no success", () async {
        final folder = await made();
        expectSaid(
          await presentor.run([command], folder: folder),
          64,
          contains("presentor $command my_talk"),
        );
      });
    }

    test("a take that is no recording is named", () async {
      final folder = await made();
      expectSaid(
        await presentor.run([
          ...["film", "my_talk", "--take", "bogus"],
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

  group("presentor check", () {
    test("fails when the talks do not build, and tells of the folder "
        "too", () async {
      final folder = await made();
      final result = await presentor.run(
        ["check"],
        folder: folder,
        failing: "flutter test",
        says: "talks/my_talk/lib/my_talk.dart:3:1: Error: Expected ';'",
      );
      expect(
        result.stdout,
        allOf(
          contains("my_talk.dart:3:1: Error: Expected ';'"),
          contains("1 problem."),
          contains("not checked: Git"),
        ),
        reason: "a talk that does not compile cannot be presented",
      );
      expect(result.exitCode, 1, reason: "a problem should fail the command");
    });

    test("passes a talk with nothing wrong, and says what it did", () async {
      final folder = await made();
      final result = await presentor.run(["check"], folder: folder);
      expect(
        result.stdout,
        contains("Checked the only stage, in "),
        reason: "what was looked at is part of the answer",
      );
      expect(result.exitCode, 0, reason: "${result.stdout}${result.stderr}");
    });

    test("says how to restore a studio file that is damaged", () async {
      final folder = await made();
      final file = p.join(folder, "talks", "my_talk", StudioStore.file);
      StudioStore.create(file).close();
      damageStudioFile(file);
      final result = await presentor.run(["check"], folder: folder);
      expect(
        result.stdout,
        allOf(
          contains("problem  my_talk"),
          contains("git checkout -- "),
          contains("Checked the folder"),
        ),
        reason: "the rest of the folder is checked all the same",
      );
      expect(result.exitCode, 1, reason: "nothing plays this file");
    });

    test("gives all it says as JSON to a script", () async {
      final folder = await made();
      final result = await presentor.run([
        ...["check", "my_talk", "--json"],
      ], folder: folder);
      expect(
        jsonDecode(result.stdout as String),
        containsPair(
          "talks",
          containsPair(
            "my_talk",
            allOf(containsPair("looked", 1), containsPair("stages", 1)),
          ),
        ),
        reason: "a script should not have to read the text",
      );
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
