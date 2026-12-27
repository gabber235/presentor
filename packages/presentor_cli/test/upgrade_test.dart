import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/upgrade/update_check.dart";
import "package:presentor_cli/src/upgrade/versions.dart";
import "package:presentor_cli/src/upgrade_command.dart";
import "package:presentor_cli/src/version.dart";
import "package:test/test.dart";

void main() {
  group("isNewer", () {
    for (final (candidate, current, newer) in [
      ("0.2.0", "0.1.0", true),
      ("0.1.1", "0.1.0", true),
      ("1.0.0", "0.9.9", true),
      ("0.1.0", "0.1.0", false),
      ("0.1.0", "0.2.0", false),
      ("0.2.0", "0.2.0-dev.1", true),
      ("0.2.0-dev.1", "0.1.0", true),
      ("0.10.0", "0.9.0", true),
    ]) {
      test("$candidate against $current", () {
        expect(
          isNewer(candidate, current),
          newer,
          reason: "versions compare by semantic version, not as text",
        );
      });
    }

    test("is false for anything that is no version", () {
      expect(isNewer(null, "0.1.0"), isFalse, reason: "no answer is no news");
      expect(
        isNewer("banana", "0.1.0"),
        isFalse,
        reason: "a broken answer is no news",
      );
    });
  });

  test("latestVersionOf reads pub.dev's answer", () {
    expect(
      latestVersionOf(
        jsonEncode({
          "name": "presentor",
          "latest": {"version": "0.3.1"},
        }),
      ),
      "0.3.1",
      reason: "the latest version sits under latest.version",
    );
    expect(
      latestVersionOf("<html>"),
      isNull,
      reason: "an answer that is no JSON gives no version",
    );
  });

  group("frameworkUseOf", () {
    test("tells hosted, path and git apart", () {
      expect(
        frameworkUseOf("name: a\ndependencies:\n  presentor: ^0.1.0\n"),
        isA<HostedUse>().having((use) => use.floor, "floor", "0.1.0"),
        reason: "a version constraint means pub.dev",
      );
      expect(
        frameworkUseOf(
          "name: a\ndependencies:\n  presentor:\n    path: ../p\n",
        ),
        isA<PathUse>(),
        reason: "a path entry means a checkout",
      );
      expect(
        frameworkUseOf(
          "name: a\ndependencies:\n  presentor:\n    git:\n      url: x\n",
        ),
        isA<GitUse>(),
        reason: "a git entry means a repository",
      );
      expect(
        frameworkUseOf(
          "name: a\ndependencies:\n  flutter:\n    sdk: flutter\n",
        ),
        isNull,
        reason: "a package without presentor does not use it",
      );
    });

    test("an override counts before the version a talk asks for", () {
      const asks = "name: a\ndependencies:\n  presentor: ^0.1.0\n";
      expect(
        frameworkUseOf(
          "${asks}dependency_overrides:\n  presentor:\n    path: ../p\n",
        ),
        isA<PathUse>(),
        reason: "pub takes the checkout, so no version should be raised",
      );
      expect(
        frameworkUseOf(
          "${asks}dependency_overrides:\n  presentor:\n    git: {url: x}\n",
        ),
        isA<GitUse>(),
        reason: "pub takes the repository",
      );
    });
  });

  test("bumpFramework sets hosted framework packages and keeps the rest", () {
    const before = """
name: launcher
# keep this comment
dependencies:
  flutter:
    sdk: flutter
  presentor: ^0.1.0
  presentor_launcher: ^0.1.0
  my_talk:
    path: ../talks/my_talk
dev_dependencies:
  presentor_test: ^0.1.0
""";
    final after = bumpFramework(before, "0.2.0");
    expect(
      after,
      before.replaceAll("^0.1.0", "^0.2.0"),
      reason: "only the three constraints change, comments and order stay",
    );
    const byPath = "name: a\ndependencies:\n  presentor:\n    path: ../p\n";
    expect(
      bumpFramework(byPath, "0.2.0"),
      byPath,
      reason: "a path dependency is not a version to bump",
    );
  });

  test("bumpFramework moves every package of the framework", () {
    const before = """
name: my_talk
dependencies:
  presentor_video: ^0.1.0 # moving pictures
  presentor_timing:
    hosted: https://pub.example.org
    version: ^0.1.0
  presentor_studio:
    git: {url: https://example.org/p.git}
  my_package: ^0.1.0
""";
    expect(
      bumpFramework(before, "0.2.0"),
      before
          .replaceFirst("presentor_video: ^0.1.0", "presentor_video: ^0.2.0")
          .replaceFirst("    version: ^0.1.0", "    version: ^0.2.0"),
      reason: "a package left behind could not be resolved with the others",
    );
  });

  test("notesBetween gives the notes of the releases crossed", () {
    const notes = {
      "0.1.0": "",
      "0.2.0": "Rename foo to bar.",
      "0.3.0": "Run dart fix.",
      "0.4.0": "Not yet.",
    };
    expect(notesBetween("0.1.0", "0.3.0", notes), [
      ("0.2.0", "Rename foo to bar."),
      ("0.3.0", "Run dart fix."),
    ], reason: "releases after the old one up to this one, oldest first");
    expect(notesBetween(null, "0.2.0", notes), [
      ("0.2.0", "Rename foo to bar."),
    ], reason: "an unsynced folder gets every note so far; empty ones drop");
    expect(
      notesBetween("0.3.0", "0.3.0", notes),
      isEmpty,
      reason: "no release crossed, no notes",
    );
  });

  group("UpgradePlan", () {
    test("moves a hosted folder to a newer release", () {
      final plan = UpgradePlan(const HostedUse("^0.0.1"), cliVersion);
      expect(
        plan.target,
        cliVersion,
        reason: "pub.dev has a release above the folder's floor",
      );
    });

    for (final (name, pubspec, installed, target) in [
      (
        "any version, on an older release",
        "presentor: any",
        {"presentor": "0.0.1"},
        cliVersion,
      ),
      (
        "no version, on an older release",
        "presentor:",
        {"presentor": "0.0.1"},
        cliVersion,
      ),
      (
        "any version, on this release",
        "presentor: any",
        {"presentor": cliVersion},
        null,
      ),
      (
        "any version, not fetched yet",
        "presentor: any",
        const <String, String>{},
        cliVersion,
      ),
      (
        "an older version of one package",
        "presentor: ^$cliVersion\n  presentor_video: ^0.0.1",
        {"presentor": cliVersion, "presentor_video": "0.0.1"},
        cliVersion,
      ),
      (
        "no version of one package, on an older release",
        "presentor: ^$cliVersion\n  presentor_video:",
        {"presentor": cliVersion, "presentor_video": "0.0.1"},
        cliVersion,
      ),
      (
        "another server and no version",
        "presentor: {hosted: https://pub.example.org}",
        {"presentor": "0.0.1"},
        cliVersion,
      ),
    ]) {
      test("looks at a folder that asks for $name", () {
        final text = "name: a\ndependencies:\n  $pubspec\n";
        final plan = UpgradePlan(
          frameworkUseOf(text),
          cliVersion,
          asked: hostedFrameworkOf(text),
          installed: installed,
        );
        expect(
          plan.target,
          target,
          reason: "every package should come to this release, and stay there",
        );
        if (target == null) return;
        expect(
          {
            for (final (_, use) in hostedFrameworkOf(
              bumpFramework(text, target),
            ))
              use.constraint,
          },
          {"^$target"},
          reason: "pub keeps an old version that a pubspec still allows",
        );
      });
    }

    test("stops when the command line itself is behind", () {
      final plan = UpgradePlan(const HostedUse("^0.1.0"), "99.0.0");
      expect(plan.cliBehind, isTrue, reason: "pub.dev is ahead of the CLI");
      expect(
        plan.target,
        isNull,
        reason: "an old CLI must not write a newer framework's folder",
      );
    });

    test("keeps a path folder's source", () {
      expect(
        const UpgradePlan(PathUse(), null).target,
        isNull,
        reason: "a checkout is re-synced, never given a version",
      );
    });
  });

  group("updateNotice", () {
    late Directory root;
    final now = DateTime.utc(2026, 12, 11, 9);

    setUp(() => root = Directory.systemTemp.createTempSync("update_test"));
    tearDown(() => root.deleteSync(recursive: true));

    test("says so once when a newer version is out", () async {
      final notice = await updateNotice(
        root.path,
        now: now,
        current: "0.1.0",
        latest: () async => "0.2.0",
      );
      expect(
        notice,
        contains("0.2.0"),
        reason: "the line names the new version",
      );
      expect(
        notice,
        contains("presentor upgrade"),
        reason: "the line says what to run",
      );
    });

    test("asks at most once a day", () async {
      var asked = 0;
      Future<String?> latest() async {
        asked++;
        return "0.2.0";
      }

      await updateNotice(root.path, now: now, current: "0.1.0", latest: latest);
      final later = await updateNotice(
        root.path,
        now: now.add(const Duration(hours: 23)),
        current: "0.1.0",
        latest: latest,
      );
      expect(asked, 1, reason: "a second ask within a day uses the cache");
      expect(
        later,
        contains("0.2.0"),
        reason: "the cached answer still gives the line",
      );
      await updateNotice(
        root.path,
        now: now.add(const Duration(hours: 25)),
        current: "0.1.0",
        latest: latest,
      );
      expect(asked, 2, reason: "after a day it asks again");
    });

    test("is silent on failure and when up to date", () async {
      expect(
        await updateNotice(
          root.path,
          now: now,
          current: "0.1.0",
          latest: () async => null,
        ),
        isNull,
        reason: "no network means no line",
      );
      expect(
        File(p.join(root.path, updateCacheFile)).existsSync(),
        isTrue,
        reason: "a failed ask still counts, so it is not retried each command",
      );
      expect(
        await updateNotice(
          root.path,
          now: now.add(const Duration(days: 2)),
          current: "0.2.0",
          latest: () async => "0.2.0",
        ),
        isNull,
        reason: "an up to date folder hears nothing",
      );
    });
  });
}
