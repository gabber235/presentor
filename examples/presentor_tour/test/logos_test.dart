import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:presentor_tour/logos.dart";

void main() {
  test("every logo draws the path of its official SVG, unchanged", () {
    final files = {
      Agent.claude: "claude",
      Agent.codex: "openai",
      Agent.gemini: "gemini",
    };
    for (final MapEntry(key: agent, value: file) in files.entries) {
      final svg = File("assets/logos/$file.svg").readAsStringSync();
      final paths = RegExp('<path d="([^"]*)"').allMatches(svg).toList();
      expect(paths, hasLength(1), reason: "$file.svg has one path");
      expect(agent.data, paths.single[1], reason: "$file.svg");
      expect(agent.path.getBounds().isEmpty, isFalse, reason: "$file.svg");
    }
  });
}
