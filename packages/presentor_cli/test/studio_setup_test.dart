import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/doctor/doctor_finding.dart";
import "package:presentor_cli/src/doctor/studio_checks.dart";
import "package:presentor_cli/src/studio/studio_git_setup.dart";
import "package:test/test.dart";

void main() {
  late Directory root;
  String read(String name) => File(p.join(root.path, name)).readAsStringSync();
  String? config(String key) {
    final result = Process.runSync("git", [
      "config",
      "--local",
      "--get",
      key,
    ], workingDirectory: root.path);
    return result.exitCode == 0 ? (result.stdout as String).trim() : null;
  }

  setUp(() {
    root = Directory.systemTemp.createTempSync("studio_setup");
    Process.runSync("git", ["init", "-q"], workingDirectory: root.path);
  });
  tearDown(() => root.deleteSync(recursive: true));

  test(
    "doctor writes gitattributes and gitignore and checks the git config",
    () {
      File(p.join(root.path, ".gitignore")).writeAsStringSync("build/\n");
      File(
        p.join(root.path, ".gitattributes"),
      ).writeAsStringSync("*.png binary\n");

      final before = studioGitFinding(root.path);
      expect(
        before.level,
        DoctorLevel.problem,
        reason: "nothing is set up yet",
      );
      expect(
        before.fix,
        contains("presentor setup sync"),
        reason: "the fix should be the setup command",
      );
      expect(
        [
          for (final requirement in missingStudioGit(root.path))
            requirement.line,
        ],
        containsAll([
          ".gitattributes: $studioAttributes",
          ".gitattributes: $libraryAttributes",
          for (final line in studioIgnores) ".gitignore: $line",
          for (final MapEntry(:key, :value) in studioGitConfig().entries)
            "git config $key: $value",
        ]),
        reason: "every missing part should be named",
      );

      final written = syncStudioGit(root.path);

      expect(written, isNotEmpty, reason: "the sync should say what it wrote");
      expect(
        read(".gitattributes"),
        "*.png binary\n$studioAttributes\n$libraryAttributes\n",
        reason: "the lines should be added after the folder's own",
      );
      expect(
        read(".gitignore"),
        "build/\n${studioIgnores.join("\n")}\n",
        reason: "the side files should be ignored after the folder's own lines",
      );
      for (final MapEntry(:key, :value) in studioGitConfig().entries) {
        expect(config(key), value, reason: "git config $key should be set");
      }
      expect(
        studioGitFinding(root.path).level,
        DoctorLevel.ok,
        reason: "doctor should be content once it is set up",
      );
      expect(
        syncStudioGit(root.path),
        isEmpty,
        reason: "a second sync should change nothing",
      );

      Process.runSync("git", [
        "config",
        "--local",
        "filter.presentor-studio.clean",
        "cat",
      ], workingDirectory: root.path);
      expect(
        [
          for (final requirement in missingStudioGit(root.path))
            requirement.line,
        ],
        [
          "git config filter.presentor-studio.clean: "
              "${studioGitConfig()["filter.presentor-studio.clean"]}",
        ],
        reason: "a changed git config value should be found",
      );
    },
  );

  test("on Windows git runs the batch file that pub installs", () {
    final config = studioGitConfig(windows: true);
    expect(
      [
        for (final MapEntry(:key, :value) in config.entries)
          if (value.contains("presentor.bat studio ")) key,
      ],
      [
        "merge.presentor-studio.driver",
        "merge.presentor-studio-inner.driver",
        "filter.presentor-studio.clean",
        "diff.presentor-studio.textconv",
      ],
      reason: "git's shell finds no presentor without its extension",
    );
    expect(
      config.values,
      everyElement(isNot(contains("presentor studio "))),
      reason: "no command should call presentor by its bare name",
    );
  });

  group("git add of a studio file", () {
    late Directory tools;

    setUp(() {
      tools = Directory.systemTemp.createTempSync("studio_setup_tools");
      syncStudioGit(root.path);
      File(p.join(root.path, "studio.db")).writeAsStringSync("rows");
    });
    tearDown(() => tools.deleteSync(recursive: true));

    ProcessResult git(List<String> arguments) => Process.runSync(
      "git",
      ["-c", "user.name=t", "-c", "user.email=t@example.com", ...arguments],
      workingDirectory: root.path,
      environment: {"PATH": "${tools.path}:/usr/bin:/bin"},
    );

    void presentor(String script) {
      final file = File(p.join(tools.path, "presentor"))
        ..writeAsStringSync("#!/bin/sh\n$script\n");
      Process.runSync("chmod", ["+x", file.path]);
    }

    test("refuses the file when the filter fails", () {
      presentor("cat >/dev/null; echo locked >&2; exit 1");
      final added = git(["add", "studio.db"]);
      expect(
        added.exitCode,
        isNot(0),
        reason: "git should not store a file that may be halfway a save",
      );
      expect(
        "${git(["ls-files"]).stdout}",
        isEmpty,
        reason: "nothing should be staged",
      );
    });

    test("says how to install presentor where it is missing", () {
      final added = git(["add", "studio.db"]);
      expect(
        added.exitCode,
        isNot(0),
        reason: "git should not store the file unchecked",
      );
      expect(
        "${added.stderr}",
        contains("dart pub global activate presentor_cli"),
        reason: "the presenter should read what to do",
      );
    });

    test("stores and checks out what the filter gives", () {
      presentor("cat");
      expect(
        git(["add", "studio.db"]).exitCode,
        0,
        reason: "a filter that works should let git add the file",
      );
      git(["commit", "-qm", "studio"]);
      File(p.join(root.path, "studio.db")).deleteSync();
      final restored = git(["checkout", "--", "studio.db"]);
      expect(
        (restored.exitCode, read("studio.db")),
        (0, "rows"),
        reason: "a required filter should not stop a checkout",
      );
    });
  }, testOn: "!windows");

  test("a folder outside git needs no git setup", () {
    final plain = Directory.systemTemp.createTempSync("studio_plain");
    addTearDown(() => plain.deleteSync(recursive: true));
    expect(
      missingStudioGit(plain.path),
      isEmpty,
      reason: "without git there is nothing to merge",
    );
    expect(
      studioGitFinding(plain.path).level,
      DoctorLevel.ok,
      reason: "doctor should not fail a folder that is not in git",
    );
  });

  test("audio lines cover the top folders that hold talks", () {
    expect(
      audioAttributesFor([
        "talks/bits_and_binary",
        "talks/networking/routers",
        "examples/starlink",
      ]),
      [
        "examples/**/audio/** filter=lfs diff=lfs merge=lfs -text",
        "talks/**/audio/** filter=lfs diff=lfs merge=lfs -text",
      ],
      reason: "one line per top folder covers every talk below it",
    );
    expect(audioAttributesFor(const []), [
      "talks/**/audio/** filter=lfs diff=lfs merge=lfs -text",
    ], reason: "a folder without talks yet makes them under talks");
  });

  test("audio files tracked by Git LFS and checked by doctor", () {
    final audioAttributes = audioAttributesFor(const []).single;
    final hooks = Directory(p.join(root.path, "hooks"))..createSync();
    File(p.join(hooks.path, "pre-commit"))
      ..writeAsStringSync("#!/bin/sh\nexit 0\n")
      ..setLastModifiedSync(DateTime(2026));
    Process.runSync("git", [
      "config",
      "--local",
      "core.hooksPath",
      hooks.path,
    ], workingDirectory: root.path);

    final before = audioLfsFinding(root.path);
    expect(
      before.level,
      DoctorLevel.problem,
      reason: "audio is not routed through LFS yet",
    );
    expect(
      [for (final requirement in missingAudioLfs(root.path)) requirement.line],
      containsAll([
        ".gitattributes: $audioAttributes",
        "pre-push hook: git lfs pre-push",
      ]),
      reason: "the attribute line and the push hook should be named",
    );

    final written = syncAudioLfs(root.path);

    expect(written, isNotEmpty, reason: "the sync should say what it wrote");
    expect(
      read(".gitattributes"),
      contains(audioAttributes),
      reason: "the LFS line should be written",
    );
    expect(
      File(p.join(hooks.path, "pre-push")).readAsStringSync(),
      contains("git lfs pre-push"),
      reason: "the push hook in the hooks folder should upload the audio",
    );
    expect(
      File(p.join(hooks.path, "pre-commit")).readAsStringSync(),
      "#!/bin/sh\nexit 0\n",
      reason: "a hook the folder has should be left alone",
    );
    final attribute = Process.runSync("git", [
      "check-attr",
      "filter",
      "talks/intro/audio/intro.wav",
      "talks/networking/routers/audio/sub/tick.wav",
      "talks/intro/studio.db",
    ], workingDirectory: root.path);
    expect("${attribute.stdout}".trim().split("\n"), [
      "talks/intro/audio/intro.wav: filter: lfs",
      "talks/networking/routers/audio/sub/tick.wav: filter: lfs",
      "talks/intro/studio.db: filter: unspecified",
    ], reason: "audio of any talk, also one in a course folder, goes to LFS");
    expect(
      audioLfsFinding(root.path).level,
      DoctorLevel.ok,
      reason: "doctor should be content once audio goes through LFS",
    );
    expect(
      syncAudioLfs(root.path),
      isEmpty,
      reason: "a second sync should change nothing",
    );
  });

  group("a checkout with hooks of its own", () {
    late Directory hooks;

    setUp(() {
      hooks = Directory(p.join(root.path, "own_hooks"))..createSync();
      Process.runSync("git", [
        "config",
        "--local",
        "core.hooksPath",
        hooks.path,
      ], workingDirectory: root.path);
    });

    test("an own pre-push hook is named with the line to add, never "
        "overwritten", () {
      const own = "#!/bin/sh\necho checking before the push\n";
      final prePush = File(p.join(hooks.path, "pre-push"))
        ..writeAsStringSync(own);

      final written = syncAudioLfs(root.path);

      expect(
        prePush.readAsStringSync(),
        own,
        reason: "the folder's own push hook should be left as it is",
      );
      expect(
        [for (final requirement in written) requirement.line],
        isNot(contains(startsWith("pre-push"))),
        reason: "the sync should not claim it wrote the push hook",
      );
      final finding = audioLfsFinding(root.path);
      expect(
        "${finding.level} ${finding.message}",
        allOf(startsWith("${DoctorLevel.problem}"), contains("pre-push")),
        reason: "doctor should still name the push hook that lacks LFS",
      );
      expect(
        finding.fix,
        allOf(contains(prePush.path), contains(r'git lfs pre-push "$@"')),
        reason: "the fix should name the hook and the line to add to it",
      );

      prePush.writeAsStringSync(
        "$own"
        r'git lfs pre-push "$@"'
        "\n",
      );

      expect(
        audioLfsFinding(root.path).level,
        DoctorLevel.ok,
        reason: "doctor should be content once the hook runs LFS",
      );
    });

    test("an own hook of another name leaves the push hook to the sync", () {
      const own = "#!/bin/sh\necho checked out\n";
      final postCheckout = File(p.join(hooks.path, "post-checkout"))
        ..writeAsStringSync(own);

      syncAudioLfs(root.path);

      expect(
        File(p.join(hooks.path, "pre-push")).readAsStringSync(),
        contains(r'git lfs pre-push "$@"'),
        reason: "the sync should write the push hook next to the own hook",
      );
      expect(
        postCheckout.readAsStringSync(),
        own,
        reason: "the own hook should be left as it is",
      );
      expect(
        audioLfsFinding(root.path).level,
        DoctorLevel.ok,
        reason: "doctor should be content with the push hook written",
      );
    });
  });

  test("git lfs config holds no nix store path", () {
    const store = "/nix/store/0000-git-lfs-3.8.1/bin/git-lfs";
    syncAudioLfs(root.path);
    for (final (key, command) in [
      ("filter.lfs.process", "filter-process"),
      ("filter.lfs.clean", "clean -- %f"),
      ("filter.lfs.smudge", "smudge -- %f"),
    ]) {
      Process.runSync("git", [
        "config",
        "--local",
        key,
        "$store $command",
      ], workingDirectory: root.path);
    }

    expect(
      [for (final requirement in missingAudioLfs(root.path)) requirement.line],
      contains("git config filter.lfs.process: git-lfs filter-process"),
      reason:
          "a filter that runs git-lfs from one store path breaks once that "
          "path is gone, so doctor should name it",
    );

    syncAudioLfs(root.path);

    expect(
      {for (final key in lfsFilterConfig.keys) key: config(key)},
      lfsFilterConfig,
      reason: "the sync should write plain git-lfs commands, found on the path",
    );
    expect(
      audioLfsFinding(root.path).level,
      DoctorLevel.ok,
      reason: "doctor should be content with plain git-lfs commands",
    );
  });

  test(
    "doctor names a worktree whose own hooks folder lacks the push hook",
    () {
      void git(List<String> arguments, {String? at}) {
        final result = Process.runSync(
          "git",
          arguments,
          workingDirectory: at ?? root.path,
        );
        if (result.exitCode != 0) fail("git $arguments: ${result.stderr}");
      }

      syncAudioLfs(root.path);
      git(["add", "-A"]);
      git([
        "-c",
        "user.name=t",
        "-c",
        "user.email=t@example.com",
        "commit",
        "-q",
        "--allow-empty",
        "-m",
        "base",
      ]);
      final worktree = p.join(root.path, "..", "${p.basename(root.path)}_wt");
      addTearDown(() {
        if (Directory(worktree).existsSync()) {
          Directory(worktree).deleteSync(recursive: true);
        }
      });
      git(["worktree", "add", "-q", worktree]);
      final hooks = Directory(p.join(worktree, "hooks"))..createSync();
      git(["config", "extensions.worktreeConfig", "true"]);
      git(["config", "--worktree", "core.hooksPath", hooks.path], at: worktree);

      expect(
        audioLfsFinding(root.path).level,
        DoctorLevel.ok,
        reason: "the main checkout has its push hook",
      );
      expect(
        [for (final requirement in missingAudioLfs(worktree)) requirement.line],
        ["pre-push hook: git lfs pre-push"],
        reason: "the worktree's own hooks folder has no push hook",
      );
      expect(
        audioLfsFinding(worktree).level,
        DoctorLevel.problem,
        reason: "doctor should report the missing hook in the worktree",
      );

      syncAudioLfs(worktree);

      expect(
        File(p.join(hooks.path, "pre-push")).readAsStringSync(),
        contains("git lfs pre-push"),
        reason: "the sync should write the hook into the worktree's folder",
      );
      expect(
        audioLfsFinding(worktree).level,
        DoctorLevel.ok,
        reason: "doctor should be content once the worktree has its hook",
      );
    },
  );
}
