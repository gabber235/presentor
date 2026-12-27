import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/upgrade_command.dart";
import "package:test/test.dart";

void main() {
  final root = p.normalize(p.absolute("../.."));
  final pages = [
    ...Directory(root)
        .listSync()
        .whereType<File>()
        .where((file) => file.path.endsWith(".md"))
        .where(
          (file) => !["AGENTS.md", "CLAUDE.md"].contains(p.basename(file.path)),
        ),
    for (final folder in [
      "doc",
      ".claude/skills",
      "packages/presentor_cli/migrations",
    ])
      ...Directory(p.join(root, folder))
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => file.path.endsWith(".md")),
    for (final package in Directory(
      p.join(root, "packages"),
    ).listSync().whereType<Directory>())
      if (File(p.join(package.path, "README.md")).existsSync())
        File(p.join(package.path, "README.md")),
  ];

  test("Dart recipes work with just the printed imports", () async {
    final samples = Directory(root).createTempSync("recipes_");
    addTearDown(() => samples.deleteSync(recursive: true));
    File(
      p.join(samples.path, "analysis_options.yaml"),
    ).writeAsStringSync("{}\n");
    final fence = RegExp(
      r"^ *```dart *\r?\n([\s\S]*?)^ *``` *\r?$",
      multiLine: true,
    );
    var count = 0;
    for (final page in pages) {
      final text = page.readAsStringSync();
      final name = p
          .relative(page.path, from: root)
          .replaceAll(RegExp(r"\W"), "_");
      for (final block in fence.allMatches(text)) {
        final line = "\n".allMatches(text.substring(0, block.start)).length + 1;
        File(
          p.join(samples.path, "${name}_$line.dart"),
        ).writeAsStringSync(block[1]!);
        count++;
      }
    }
    expect(count, isPositive, reason: "The guide must have Dart examples");
    final analysis = await Process.run(Platform.resolvedExecutable, [
      "analyze",
      samples.path,
    ]);
    expect(
      analysis.exitCode,
      0,
      reason:
          "Each recipe must stand alone.\n${analysis.stdout}\n${analysis.stderr}",
    );
  }, timeout: const Timeout(Duration(minutes: 2)));

  test("the examples for reading the 1.0 migration include it", () {
    final command = RegExp(r"presentor upgrade --notes (\d+\.\d+\.\d+)");
    for (final page in pages) {
      for (final match in command.allMatches(page.readAsStringSync())) {
        expect(
          notesBetween(match[1], "1.0.0").map((entry) => entry.$1),
          contains("1.0.0"),
          reason: "${page.path} should show the notes for 1.0",
        );
      }
    }
  });

  test("relative links lead to files shipped with the guide", () {
    final link = RegExp(r"\]\(([^)#\s]+)");
    final omitted = File(p.join(root, ".pubignore"))
        .readAsLinesSync()
        .where((line) => line.startsWith("/"))
        .map((line) => line.substring(1))
        .toList();
    for (final page in pages) {
      if (p.isWithin(p.join(root, ".claude"), page.path)) continue;
      for (final match in link.allMatches(page.readAsStringSync())) {
        final target = Uri.parse(match[1]!);
        if (target.hasScheme) continue;
        final file = File.fromUri(page.uri.resolveUri(target));
        expect(
          file.existsSync(),
          isTrue,
          reason: "${page.path} links to $target",
        );
        final path = p.posix.joinAll(
          p.split(p.relative(file.path, from: root)),
        );
        expect(
          path.split("/").any((part) => part.startsWith(".")),
          isFalse,
          reason: "${page.path} links to $path, hidden from pub",
        );
        for (final entry in omitted) {
          expect(
            entry.endsWith("/") ? path.startsWith(entry) : path == entry,
            isFalse,
            reason: "${page.path} links to $path, omitted by /$entry",
          );
        }
      }
    }
  });
}
