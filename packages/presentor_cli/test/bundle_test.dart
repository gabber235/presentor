import "dart:io";

import "package:presentor_cli/src/setup/bundle.g.dart";
import "package:presentor_cli/src/version.dart";
import "package:test/test.dart";
import "package:yaml/yaml.dart";

import "../tool/bundle.dart" as tool;

void main() {
  test("the bundled skills and notes match the repository", () {
    expect(
      File(tool.bundleFile).readAsStringSync(),
      tool.bundleSource(
        skills: tool.skillsFolder,
        migrations: tool.migrationsFolder,
        launcher: tool.launcherFolder,
      ),
      reason:
          "a skill in .claude/skills, a note in migrations/ or an icon in "
          "apps/launcher changed; run dart run tool/bundle.dart in "
          "packages/presentor_cli",
    );
  });

  test("the bundled starter sounds match starter_sounds", () {
    expect(
      File(tool.starterFile).readAsStringSync(),
      tool.starterSource(tool.starterFolder),
      reason:
          "a sound or sounds.json in starter_sounds changed; run dart run "
          "tool/bundle.dart in packages/presentor_cli",
    );
  });

  test("every bundled skill has a name and a description", () {
    for (final MapEntry(key: path, value: text) in bundledSkills.entries) {
      if (!path.endsWith("/SKILL.md")) continue;
      expect(
        text,
        matches(RegExp(r"^---\nname: \S+\ndescription: .+\n---\n")),
        reason: "$path needs frontmatter that every agent can read",
      );
    }
  });

  test("this release has notes and the version matches the pubspec", () {
    final pubspec = loadYaml(File("pubspec.yaml").readAsStringSync()) as Map;
    expect(
      cliVersion,
      pubspec["version"],
      reason: "cliVersion in lib/src/version.dart must follow the pubspec",
    );
    expect(
      migrationNotes.keys,
      contains(cliVersion),
      reason: "each release ships migrations/<version>.md, even when empty",
    );
  });
}
