import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/setup/agents.dart";
import "package:test/test.dart";

void main() {
  const skills = {
    "talk/SKILL.md":
        "---\nname: talk\ndescription: Plan a talk.\n---\n\n# Talk\n",
    "talk/notes.md": "extra",
  };

  test("every agent names where its skills go", () {
    expect(
      agents.keys,
      containsAll(["claude", "codex", "gemini", "cursor"]),
      reason: "the four agents of the first release are in the table",
    );
    expect(agents["claude"]!.filesFor(skills).keys, [
      ".claude/skills/talk/SKILL.md",
      ".claude/skills/talk/notes.md",
    ], reason: "Claude reads skills as folders under .claude/skills");
    expect(
      agents["codex"]!.filesFor(skills).keys.first,
      ".agents/skills/talk/SKILL.md",
      reason: "Codex reads skills from .agents/skills",
    );
    expect(
      agents["gemini"]!.filesFor(skills).keys.first,
      ".gemini/skills/talk/SKILL.md",
      reason: "Gemini reads skills from .gemini/skills",
    );
  });

  test("Cursor gets a rule with its own frontmatter", () {
    final files = agents["cursor"]!.filesFor(skills);
    expect(files.keys, [
      ".cursor/rules/talk.mdc",
      ".cursor/rules/talk/notes.md",
    ], reason: "SKILL.md becomes <skill>.mdc; other files keep a folder");
    expect(
      files[".cursor/rules/talk.mdc"],
      "---\ndescription: Plan a talk.\nglobs:\nalwaysApply: false\n---\n\n# Talk\n",
      reason: "the rule keeps the description and is applied on demand",
    );
    expect(
      files[".cursor/rules/talk/notes.md"],
      "extra",
      reason: "only SKILL.md is converted",
    );
  });

  group("pickAgents", () {
    late Directory root;

    setUp(() => root = Directory.systemTemp.createTempSync("agents_test"));
    tearDown(() => root.deleteSync(recursive: true));

    test("finds the agents a folder uses", () {
      Directory(p.join(root.path, ".cursor")).createSync();
      File(p.join(root.path, "GEMINI.md")).writeAsStringSync("");
      expect(pickAgents(root.path), {
        "cursor",
        "gemini",
      }, reason: "a .cursor folder and a GEMINI.md show those agents");
    });

    test("every agent when none is found", () {
      expect(
        pickAgents(root.path),
        agents.keys.toSet(),
        reason: "without a sign of any agent all of them get the skills",
      );
    });

    test("named agents add to the known ones", () {
      expect(
        pickAgents(root.path, requested: ["codex,gemini"], known: ["claude"]),
        {"claude", "codex", "gemini"},
        reason: "a comma list adds to what the folder already has",
      );
      expect(
        pickAgents(root.path, requested: ["all"]),
        agents.keys.toSet(),
        reason: "all names every agent",
      );
    });

    test("refuses an unknown agent", () {
      expect(
        () => pickAgents(root.path, requested: ["notepad"]),
        throwsFormatException,
        reason: "a typo must not pass silently",
      );
    });
  });
}
