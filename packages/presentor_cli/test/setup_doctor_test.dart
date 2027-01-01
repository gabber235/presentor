import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/create/folder_template.dart";
import "package:presentor_cli/src/create/framework_source.dart";
import "package:presentor_cli/src/create/space_runner_files.dart";
import "package:presentor_cli/src/create_command.dart";
import "package:presentor_cli/src/doctor/doctor_finding.dart";
import "package:presentor_cli/src/doctor/folder_checks.dart";
import "package:presentor_cli/src/generate_command.dart";
import "package:presentor_cli/src/setup/bundle.g.dart";
import "package:presentor_cli/src/setup/managed_files.dart";
import "package:presentor_cli/src/setup/marker_block.dart";
import "package:presentor_cli/src/setup/runner_sync.dart";
import "package:presentor_cli/src/setup/setup_sync.dart";
import "package:presentor_cli/src/studio/studio_files.dart";
import "package:presentor_cli/src/talk_style.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:sqlite3/sqlite3.dart";
import "package:test/test.dart";
import "package:yaml/yaml.dart";
import "package:yaml_edit/yaml_edit.dart";

import "studio_test_files.dart";

void main() {
  late Directory root;
  String read(String path) => File(p.join(root.path, path)).readAsStringSync();
  void write(String path, String text) => File(p.join(root.path, path))
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(text);
  bool exists(String path) => File(p.join(root.path, path)).existsSync();

  setUp(() => root = Directory.systemTemp.createTempSync("setup_test"));
  tearDown(() => root.deleteSync(recursive: true));

  group("syncSetup", () {
    test("writes skills, the AGENTS.md block and pointers", () {
      final report = syncSetup(root.path, agents: ["claude", "codex"]);
      expect(report.agents, {
        "claude",
        "codex",
      }, reason: "the named agents get the skills");
      for (final skill in bundledSkills.keys) {
        expect(
          read(".claude/skills/$skill"),
          bundledSkills[skill],
          reason: "Claude's copy of $skill is the bundled one",
        );
        expect(
          exists(".agents/skills/$skill"),
          isTrue,
          reason: "Codex gets $skill too",
        );
      }
      expect(
        exists(".gemini"),
        isFalse,
        reason: "agents that were not asked for get nothing",
      );
      expect(
        readMarkedBlock(read(agentsFile)),
        agentsBlock.trim(),
        reason: "AGENTS.md holds the Presentor block",
      );
      expect(
        read("CLAUDE.md"),
        startsWith(pointerLine),
        reason: "a new CLAUDE.md pulls in AGENTS.md",
      );
      expect(
        ManagedState.read(root.path).version,
        isNotNull,
        reason: "the sync records the version that wrote it",
      );
    });

    test("keeps the person's own words in AGENTS.md and CLAUDE.md", () {
      write(agentsFile, "# House rules\n\nSpeak slowly.\n");
      write("CLAUDE.md", "Be brief.\n");

      syncSetup(root.path, agents: ["claude"]);
      syncSetup(root.path);

      expect(
        read(agentsFile),
        startsWith("# House rules\n\nSpeak slowly.\n\n$blockBegin"),
        reason: "text outside the markers stays, the block goes after it",
      );
      expect(
        read("CLAUDE.md"),
        "Be brief.\n\n$pointerLine\n",
        reason: "an existing CLAUDE.md only gets the pointer, once",
      );
    });

    test("leaves a skill the person changed and proposes the new one", () {
      syncSetup(root.path, agents: ["claude"]);
      final skill = bundledSkills.keys.first;
      final path = ".claude/skills/$skill";
      write(path, "my own version");
      final state = ManagedState.read(root.path);
      state.files[path] = const ManagedRecord.fresh("an older template");
      state.write(root.path);

      final report = syncSetup(root.path);

      expect(
        report.changes.firstWhere((change) => change.path == path).outcome,
        ManagedOutcome.needsMerge,
        reason: "a changed skill with a newer template needs a merge",
      );
      expect(read(path), "my own version", reason: "the change is kept");
      expect(
        read("$path$proposalSuffix"),
        bundledSkills[skill],
        reason: "the new skill waits next to it",
      );
    });
  });

  group("doctorFolder", () {
    void makeFolder() {
      final template = FolderTemplate(
        talk: "intro",
        framework: PathFramework("/src/presentor"),
      );
      writeFiles(root.path, template.files);
      final launcher = p.join(root.path, FolderTemplate.launcherFolder);
      write(".dart_tool/package_config.json", "{}");
      final folder = TalksFolder.read(root.path);
      File(
        p.join(launcher, talksFile),
      ).writeAsStringSync(talksSource(folder.talks));
      for (final talk in folder.talks) {
        File(
          p.join(talk.package.path, TalkStyle.file),
        ).writeAsStringSync(folder.styleOf(talk).source);
      }
      syncRunnerFiles(TalksFolder.read(root.path));
      syncSetup(root.path, agents: ["claude"]);
    }

    List<DoctorFinding> problems(List<DoctorFinding> findings) => [
      for (final finding in findings)
        if (finding.level == DoctorLevel.problem) finding,
    ];

    test("finds nothing wrong when a glob lists the talks", () {
      makeFolder();
      final pubspec = read("pubspec.yaml");
      write("pubspec.yaml", pubspec.replaceFirst("talks/intro", "talks/*"));
      expect(read("pubspec.yaml"), isNot(pubspec), reason: "a glob is there");
      expect(
        problems(doctorFolder(root.path, flutterVersion: "3.50.3")),
        isEmpty,
        reason: "pub finds the talk, so the folder is healthy",
      );
    });

    test("says which line of the managed files leads out of the folder", () {
      makeFolder();
      final list = "$stateFolder/managed.json";
      write(
        list,
        read(list).replaceFirst('"launcher/', '"launcher/../../launcher/'),
      );
      expect(
        problems(
          doctorFolder(root.path, flutterVersion: "3.50.3"),
        ).map((finding) => finding.message),
        contains(contains("launcher/../../launcher/")),
        reason: "doctor should name it and not crash",
      );
    });

    test("finds nothing wrong in a fresh folder", () {
      makeFolder();
      final findings = doctorFolder(root.path, flutterVersion: "3.50.3");
      expect(
        problems(findings),
        isEmpty,
        reason: "a folder as presentor create makes it is healthy",
      );
      expect(
        findings.map((finding) => finding.check),
        containsAll([
          "Flutter",
          "Folder",
          "Launcher",
          "Talks",
          "Generated files",
          "Runner files",
          "Skills",
        ]),
        reason: "every check reports, also when all is well",
      );
    });

    test("a style file that generate would rewrite is out of date", () {
      makeFolder();
      final talk = TalksFolder.read(root.path).talks.single;
      for (final pubspec in [
        File(p.join(root.path, "pubspec.yaml")),
        File(p.join(talk.package.path, "pubspec.yaml")),
      ]) {
        final editor = YamlEditor(pubspec.readAsStringSync());
        if (editor.parseAt(["presentor"]) case YamlMap(
          keys: final keys,
        ) when keys.contains("style")) {
          editor.remove(["presentor", "style"]);
          pubspec.writeAsStringSync("$editor");
        }
      }
      final folder = TalksFolder.read(root.path);
      expect(
        folder.hasStyle(folder.talks.single),
        isFalse,
        reason: "The folder should say nothing about style here",
      );
      File(
        p.join(talk.package.path, TalkStyle.file),
      ).writeAsStringSync("const old = 1;");
      expect(
        problems(
          doctorFolder(root.path, flutterVersion: "3.50.3"),
        ).map((finding) => finding.check),
        contains("Generated files"),
        reason: "doctor should look at every file that generate writes",
      );
    });

    test("a Linux video talk needs GStreamer headers to build", () {
      makeFolder();
      const path = "talks/intro/pubspec.yaml";
      write(
        path,
        read(path).replaceFirst(
          "dependencies:",
          "dependencies:\n  presentor_video: any",
        ),
      );
      final findings = doctorFolder(root.path, flutterVersion: "3.50.3");
      expect(
        findings.map((finding) => finding.check),
        contains("GStreamer"),
        reason: "a video talk needs to know whether it can build and play",
      );
    }, skip: !Platform.isLinux);

    group("a talk with 3D", () {
      const linux = "launcher/linux/runner/my_application.cc";
      void useSpace() {
        const path = "talks/intro/pubspec.yaml";
        write(
          path,
          read(
            path,
          ).replaceFirst("dependencies:", "dependencies:\n  presentor_3d: any"),
        );
      }

      Iterable<DoctorFinding> spaceFindings() => doctorFolder(
        root.path,
        flutterVersion: "3.50.3",
      ).where((finding) => finding.check == "3D");

      test("is fine with the runner files Presentor writes", () {
        makeFolder();
        useSpace();
        syncRunnerFiles(TalksFolder.read(root.path));
        expect(
          spaceFindings().single.level,
          DoctorLevel.ok,
          reason: "every desktop runner switches on Flutter GPU",
        );
      });

      for (final off in [
        for (final value in ["FALSE", "0", "false", "(FALSE)"])
          "fl_dart_project_set_enable_flutter_gpu(project, $value);",
        "// fl_dart_project_set_enable_flutter_gpu(project, TRUE);",
      ]) {
        test(
          "needs Flutter GPU in every runner the launcher has, not $off",
          () {
            makeFolder();
            useSpace();
            syncRunnerFiles(TalksFolder.read(root.path));
            write(linux, read(linux).replaceFirst(gpuSwitch(linuxRunner), off));
            final finding = spaceFindings().single;
            expect(
              finding.level,
              DoctorLevel.problem,
              reason: "without Flutter GPU the talk has no 3D",
            );
            expect(
              finding.message,
              "A talk needs 3D. Presentor couldn't find the Flutter GPU "
              "settings in $linux.",
              reason: "only the runner without the switch is named",
            );
            expect(
              finding.fix,
              allOf(contains("amd_lost_depth.h"), endsWith("doctor` again.")),
              reason: "the Linux runner needs a second thing by hand",
            );
          },
        );
      }

      test("says nothing of Linux where another runner lacks it", () {
        makeFolder();
        useSpace();
        syncRunnerFiles(TalksFolder.read(root.path));
        const windows = "launcher/windows/runner/main.cpp";
        write(windows, "// my own runner");
        final finding = spaceFindings().single;
        expect(
          finding.message,
          endsWith("settings in $windows."),
          reason: "only that runner lacks it",
        );
        expect(
          finding.fix,
          "Run `presentor upgrade`. For each affected file, copy the Flutter "
          "GPU settings from its `.presentor-new` file if one was created. "
          "Then run `presentor doctor` again.",
          reason: "nothing has to be done for Linux",
        );
      });

      test("should keep blocks of depth on an AMD card", () {
        makeFolder();
        useSpace();
        syncRunnerFiles(TalksFolder.read(root.path));
        write(
          linux,
          read(linux).replaceFirst("  KeepDepthOnAmdCards();\n", ""),
        );
        final finding = spaceFindings().single;
        expect(
          finding.level,
          DoctorLevel.warning,
          reason: "the talk has 3D, with a fault on some cards",
        );
        expect(
          finding.fix,
          allOf(contains("amd_lost_depth.h"), contains("KeepDepthOnAmdCards")),
          reason: "a presenter with a runner of their own copies both by hand",
        );
      });

      test("is not asked about in a folder without one", () {
        makeFolder();
        expect(
          spaceFindings(),
          isEmpty,
          reason: "a folder without 3D hears nothing about it",
        );
        write(linux, "// my own runner");
        final changes = syncRunnerFiles(TalksFolder.read(root.path));
        expect(
          changes.map((change) => change.path),
          isNot(contains(linux)),
          reason: "the Linux runner of a plain launcher is the presenter's own",
        );
      });

      group("that is gone, where the Linux runner was changed here", () {
        const header = "launcher/$amdHeader";
        late String plainPubspec;
        DoctorFinding runnerFinding() => doctorFolder(
          root.path,
          flutterVersion: "3.50.3",
        ).where((finding) => finding.check == "Runner files").single;

        setUp(() {
          makeFolder();
          write(linux, plainLinuxRunner);
          plainPubspec = read("talks/intro/pubspec.yaml");
          useSpace();
          syncRunnerFiles(TalksFolder.read(root.path));
          write(linux, "${read(linux)}\nint own = 1;\n");
          write("talks/intro/pubspec.yaml", plainPubspec);
        });

        test("keeps the header until the runner no longer includes it", () {
          syncRunnerFiles(TalksFolder.read(root.path));
          syncRunnerFiles(TalksFolder.read(root.path));
          expect(
            exists(header),
            isTrue,
            reason: "the runner that was kept does not build without it",
          );
          expect(
            read("$linux$proposalSuffix"),
            plainLinuxRunner,
            reason: "the plain runner waits to be merged",
          );
          expect(
            spaceFindings(),
            isEmpty,
            reason: "no talk of the folder has 3D",
          );
          final waiting = runnerFinding();
          expect(
            waiting.level,
            DoctorLevel.problem,
            reason: "doctor says that a merge waits, without any 3D",
          );
          expect(
            waiting.message,
            contains(linux),
            reason: "the file to merge is named",
          );

          File(p.join(root.path, header)).deleteSync();
          syncRunnerFiles(TalksFolder.read(root.path));
          expect(
            exists(header),
            isTrue,
            reason: "what the kept runner includes comes back",
          );

          write(linux, "$plainLinuxRunner\nint own = 1;\n");
          File(p.join(root.path, "$linux$proposalSuffix")).deleteSync();
          expect(
            runnerFinding().message,
            contains(header),
            reason: "doctor says that the header can go now",
          );
          syncRunnerFiles(TalksFolder.read(root.path));
          expect(
            exists(header),
            isFalse,
            reason: "nothing includes it any more",
          );
          expect(
            runnerFinding().level,
            DoctorLevel.ok,
            reason: "then doctor is content",
          );
        });

        for (final (writing, include) in const [
          ("another path", '# include "./amd_lost_depth.h"'),
          (
            "a name of its own",
            '#define AMD_HEADER "amd_lost_depth.h"\n#include AMD_HEADER',
          ),
          ("a file of its own", '#include "hardware.h"'),
        ]) {
          test("keeps the header that the runner includes by $writing", () {
            const own = "launcher/linux/runner/hardware.h";
            const direct = '#include "amd_lost_depth.h"';
            if (include.contains("hardware")) write(own, "$direct\n");
            write(linux, read(linux).replaceFirst(direct, include));
            final runner = read(linux);
            syncRunnerFiles(TalksFolder.read(root.path));
            syncRunnerFiles(TalksFolder.read(root.path));
            expect(
              (read(linux), exists(header)),
              (runner, true),
              reason: "the runner that was kept does not build without it",
            );
          });
        }

        test("keeps the header when the plain runner is turned down", () {
          syncRunnerFiles(TalksFolder.read(root.path));
          File(p.join(root.path, "$linux$proposalSuffix")).deleteSync();
          syncRunnerFiles(TalksFolder.read(root.path));
          expect(
            read(linux).namesAmdHeader && exists(header),
            isTrue,
            reason: "the runner still includes it, so it still has to build",
          );
          expect(
            runnerFinding().level,
            DoctorLevel.ok,
            reason: "what was decided is not asked again",
          );
        });
      });

      test("is gone from runners with the line endings of Windows", () {
        makeFolder();
        write(linux, plainLinuxRunner);
        final plainPubspec = read("talks/intro/pubspec.yaml");
        useSpace();
        syncRunnerFiles(TalksFolder.read(root.path));
        final files = [
          for (final path in spaceRunnerFiles.keys) "launcher/$path",
        ];
        for (final path in files) {
          write(path, read(path).replaceAll("\n", "\r\n"));
        }
        write("talks/intro/pubspec.yaml", plainPubspec);
        syncRunnerFiles(TalksFolder.read(root.path));
        for (final path in files) {
          expect(
            exists(path) &&
                read(path).contains(
                  RegExp("lutter_?gpu|amd_lost", caseSensitive: false),
                ),
            isFalse,
            reason: "$path was only written anew by git, not changed here",
          );
          expect(
            exists("$path$proposalSuffix"),
            isFalse,
            reason: "nobody has to merge $path by hand",
          );
        }
      });

      test("changes the runners when it comes and when it goes", () {
        makeFolder();
        write(linux, plainLinuxRunner);
        const files = {
          linux,
          "launcher/linux/runner/amd_lost_depth.h",
          "launcher/macos/Runner/Info.plist",
          "launcher/windows/runner/main.cpp",
        };
        Map<String, String?> runners() => {
          for (final path in files)
            path: File(p.join(root.path, path)).existsSync()
                ? read(path)
                : null,
        };
        Iterable<String> stale() => [
          for (final finding in doctorFolder(
            root.path,
            flutterVersion: "3.50.3",
          ))
            if (finding.level != DoctorLevel.ok) finding.check,
        ];
        final plain = runners();
        final plainPubspec = read("talks/intro/pubspec.yaml");
        final before = stale();

        useSpace();
        expect(
          stale(),
          containsAll(["3D", "Runner files"]),
          reason: "doctor says that the launcher cannot draw the talk yet",
        );
        syncRunnerFiles(TalksFolder.read(root.path));
        expect(runners(), {
          for (final path in files)
            path: spaceRunnerFiles[path.substring("launcher/".length)],
        }, reason: "an upgrade switches 3D on in every runner");
        expect(stale(), before, reason: "then doctor is content");

        write("talks/intro/pubspec.yaml", plainPubspec);
        expect(
          stale(),
          contains("Runner files"),
          reason: "doctor says that the launcher still has what 3D needed",
        );
        syncRunnerFiles(TalksFolder.read(root.path));
        expect(runners(), plain, reason: "the launcher is plain again");
        expect(stale(), before, reason: "then doctor is content");
      });
    });

    test("names each problem with a fix", () {
      makeFolder();
      write(
        "${FolderTemplate.launcherFolder}/macos/Runner/AppDelegate.swift",
        "// my own runner\n",
      );
      final state = ManagedState.read(root.path);
      state.files["${FolderTemplate.launcherFolder}/macos/Runner/AppDelegate.swift"] =
          const ManagedRecord.fresh("an older template");
      state.write(root.path);
      write("${FolderTemplate.launcherFolder}/$talksFile", "// stale\n");
      write(agentsFile, "no block any more\n");

      final found = {
        for (final finding in problems(
          doctorFolder(root.path, flutterVersion: "3.40.0"),
        ))
          finding.check: finding,
      };

      expect(
        found.keys,
        containsAll(["Flutter", "Generated files", "Runner files", "Skills"]),
        reason:
            "an old Flutter, a stale talk list, a changed runner file "
            "and a missing block are all problems",
      );
      expect(
        found["Generated files"]!.fix,
        contains("presentor generate"),
        reason: "a stale talk list is fixed by generating",
      );
      expect(
        found["Runner files"]!.message,
        contains("AppDelegate.swift"),
        reason: "the file to merge is named",
      );
      expect(
        found["Skills"]!.fix,
        contains("presentor setup sync"),
        reason: "a missing block is fixed by syncing",
      );
      for (final finding in found.values) {
        expect(
          finding.fix,
          isNotNull,
          reason: "${finding.check} must say how to fix it",
        );
      }
    });

    test("reports a talk with open studio conflicts", () {
      makeFolder();
      final talk = TalksFolder.read(root.path).talks.single;
      final store = StudioStore.create(talk.studioFile)
        ..apply(
          StudioChange([
            RowEdit.cell(StudioSetting.hold.on("Intro/title"), 6000.ms),
          ]),
        );
      addTearDown(store.close);
      DoctorFinding conflicts() => doctorFolder(
        root.path,
        flutterVersion: "3.50.3",
      ).where((finding) => finding.check == "Studio choices").single;
      expect(
        conflicts().level,
        DoctorLevel.ok,
        reason: "a studio file without conflicts is fine",
      );
      final db = sqlite3.open(talk.studioFile);
      StudioStore.putConflict(
        db,
        StudioConflict(
          table: "settings",
          key: ["Intro/title", "hold"],
          column: "value",
          base: 1,
          ours: 2,
          theirs: 3,
        ),
      );
      db.close();

      final found = conflicts();
      expect(
        found.level,
        DoctorLevel.problem,
        reason: "a merge left a conflict in the studio file",
      );
      expect(
        found.message,
        contains(talk.id),
        reason: "the talk with conflicts should be named",
      );
      expect(
        found.fix,
        contains("presentor studio show ${talk.id}"),
        reason: "the fix should point at the command that lists them",
      );

      store.update(
        (held) => StudioChange([
          RowEdit.cell(StudioSetting.hold.on("Intro/title"), 3.ms),
        ]).settlingIn(held.rows),
      );
      expect(
        conflicts().level,
        DoctorLevel.ok,
        reason: "a settled conflict should be gone",
      );
    });

    test("names unplayed sounds and how to prune them, as a note", () {
      makeFolder();
      final talk = TalksFolder.read(root.path).talks.single;
      final sound = StudioSound(
        hash: "a" * 64,
        name: "take",
        format: "wav",
        length: 1.seconds,
      );
      final store = StudioStore.create(talk.studioFile)
        ..apply(
          StudioChange([
            for (final clip in [
              StudioClip(
                track: ClipTrack.voice,
                key: "Intro/title",
                sound: TalkSound(sound),
              ),
            ])
              RowEdit.clip(clip.id, clip),
          ]),
        );
      addTearDown(store.close);
      DoctorFinding sounds() => doctorFolder(
        root.path,
        flutterVersion: "3.50.3",
      ).where((finding) => finding.check == "Studio sounds").single;
      expect(
        sounds().message,
        isNot(contains("sound prune")),
        reason: "a played sound needs no prune",
      );

      store.apply(StudioChange([RowEdit.clip("Intro/title", null)]));

      final found = sounds();
      expect(
        found.level,
        DoctorLevel.ok,
        reason: "an unplayed sound is a note, no failure",
      );
      expect(
        found.message,
        allOf(
          contains("${talk.id} (1)"),
          contains("presentor studio sound prune ${talk.id}"),
        ),
        reason: "the note should name the talk and the command that lists them",
      );
    });

    test("reports a damaged studio file with how to restore it", () {
      makeFolder();
      final talk = TalksFolder.read(root.path).talks.single;
      StudioStore.create(talk.studioFile)
        ..apply(
          StudioChange([
            RowEdit.cell(StudioSetting.hold.on("Intro/title"), 6.seconds),
          ]),
        )
        ..close();
      damageStudioFile(talk.studioFile);

      final found = doctorFolder(
        root.path,
        flutterVersion: "3.50.3",
      ).where((finding) => finding.check == "Studio choices").single;
      expect(
        found.level,
        DoctorLevel.problem,
        reason: "a damaged studio file is a problem",
      );
      expect(
        found.fix,
        allOf(contains(talk.id), contains("git checkout -- ")),
        reason: "the fix should name the talk and how to restore the file",
      );
    });

    test("warns about hard to read custom colours", () {
      makeFolder();
      final pubspec = read("pubspec.yaml");
      write(
        "pubspec.yaml",
        pubspec.replaceFirst(
          RegExp(r"    colors: \w+\n"),
          '    colors:\n      from: ocean\n      ink: "#9AA0A6"\n',
        ),
      );
      final folder = TalksFolder.read(root.path);
      for (final talk in folder.talks) {
        write(
          p.relative(
            p.join(talk.package.path, TalkStyle.file),
            from: root.path,
          ),
          folder.styleOf(talk).source,
        );
      }

      final findings = doctorFolder(root.path, flutterVersion: "3.50.3");
      final style = findings.where((finding) => finding.check == "Style");
      expect(
        style.map((finding) => finding.level),
        everyElement(DoctorLevel.warning),
        reason: "weak contrast is worth a look, not a broken folder",
      );
      expect(
        style.map((finding) => finding.message).join(),
        contains("ink #9AA0A6 on paper #F2F7F8"),
        reason: "grey ink on ocean's paper is named",
      );
      expect(
        problems(findings),
        isEmpty,
        reason: "the generated file is current, so nothing else is wrong",
      );
    });

    test("reports a bad colour as a problem", () {
      makeFolder();
      write(
        "pubspec.yaml",
        read("pubspec.yaml").replaceFirst(
          RegExp(r"    colors: \w+\n"),
          '    colors:\n      ink: "blue"\n',
        ),
      );
      final style = doctorFolder(
        root.path,
        flutterVersion: "3.50.3",
      ).where((finding) => finding.check == "Style").single;
      expect(
        style.level,
        DoctorLevel.problem,
        reason: "a style that cannot be read breaks generate",
      );
      expect(style.message, contains('Bad colour "blue"'), reason: "says why");
    });

    test("warns about a Flutter this Presentor was not checked with", () {
      makeFolder();
      DoctorFinding flutter(String version) => doctorFolder(
        root.path,
        flutterVersion: version,
      ).firstWhere((finding) => finding.check == "Flutter");
      final pinned = File("../../.flutter-version").readAsStringSync().trim();
      expect(
        flutter(pinned).level,
        DoctorLevel.ok,
        reason: "The release the checks run with is one that was checked",
      );
      final next = flutter("3.51.0");
      expect(
        next.level,
        DoctorLevel.warning,
        reason: "A newer Flutter may work, so it is no problem yet",
      );
      expect(
        next.fix,
        contains("presentor upgrade"),
        reason: "A newer Presentor is the way to a newer Flutter",
      );
    });

    test("reports a missing Flutter, launcher and talks", () {
      write("pubspec.yaml", "name: empty\nworkspace: []\n");
      final found = {
        for (final finding in problems(
          doctorFolder(root.path, flutterVersion: null),
        ))
          finding.check,
      };
      expect(
        found,
        containsAll(["Flutter", "Launcher", "Talks", "Managed files"]),
        reason: "an empty workspace without Flutter fails these checks",
      );
    });
  });
}
