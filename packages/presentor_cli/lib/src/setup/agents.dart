import "dart:io";

import "package:path/path.dart" as p;

/// Where one coding agent reads Presentor's skills from in a talks folder.
///
/// Supporting a new agent is one entry in [agents].
class AgentTarget {
  /// An agent named [name], present in a folder when any of [markers]
  /// exists, that reads a skill's files below [skillsFolder] as
  /// `<skill>/<file>`, unless [skillPath] places them otherwise. [convert]
  /// rewrites a file's text, such as its frontmatter, and [pointerFile]
  /// names the agent's own instructions file, which gets a line that pulls
  /// in `AGENTS.md`.
  const AgentTarget({
    required this.name,
    required this.markers,
    required this.skillsFolder,
    this.skillPath,
    this.convert,
    this.pointerFile,
  });

  /// The name `--agent` takes.
  final String name;

  /// Files or folders below the root whose presence shows the agent is used.
  final List<String> markers;

  /// The folder below the root that holds the agent's skills.
  final String skillsFolder;

  /// The path below [skillsFolder] of [file] (such as `SKILL.md`) of
  /// [skill], when it is not `<skill>/<file>`.
  final String Function(String skill, String file)? skillPath;

  /// [text] at [path] (`<skill>/<file>`) as this agent reads it.
  final String Function(String path, String text)? convert;

  /// The agent's own instructions file, which should point to `AGENTS.md`,
  /// or `null` when the agent reads `AGENTS.md` itself.
  final String? pointerFile;

  /// The files this agent gets for [skills] (by `<skill>/<file>`, as in the
  /// repository's `.claude/skills`), by their path below the root.
  Map<String, String> filesFor(Map<String, String> skills) => {
    for (final MapEntry(key: path, value: text) in skills.entries)
      _place(path): convert?.call(path, text) ?? text,
  };

  /// Whether [path] (below the root, with `/`) is one of this agent's
  /// skill files.
  bool owns(String path) => path.startsWith("$skillsFolder/");

  /// Whether the folder at [root] shows this agent is used.
  bool presentIn(String root) => markers.any(
    (marker) =>
        FileSystemEntity.typeSync(p.join(root, marker)) !=
        FileSystemEntityType.notFound,
  );

  String _place(String path) {
    final slash = path.indexOf("/");
    final skill = path.substring(0, slash);
    final file = path.substring(slash + 1);
    return "$skillsFolder/${skillPath?.call(skill, file) ?? "$skill/$file"}";
  }
}

/// Every agent Presentor writes skills for, by name.
final agents = {
  for (final agent in const [
    AgentTarget(
      name: "claude",
      markers: [".claude", "CLAUDE.md"],
      skillsFolder: ".claude/skills",
      pointerFile: "CLAUDE.md",
    ),
    AgentTarget(
      name: "codex",
      markers: [".codex", ".agents", "AGENTS.md"],
      skillsFolder: ".agents/skills",
    ),
    AgentTarget(
      name: "gemini",
      markers: [".gemini", "GEMINI.md"],
      skillsFolder: ".gemini/skills",
      pointerFile: "GEMINI.md",
    ),
    AgentTarget(
      name: "cursor",
      markers: [".cursor", ".cursorrules"],
      skillsFolder: ".cursor/rules",
      skillPath: _cursorPath,
      convert: _cursorRule,
    ),
  ])
    agent.name: agent,
};

/// The agents named by [requested] (with `all` for every one), or, when it
/// is empty, the ones in [known] plus those present in the folder at
/// [root]; every agent when that finds none. Throws a [FormatException] for
/// an unknown name.
Set<String> pickAgents(
  String root, {
  Iterable<String> requested = const [],
  Iterable<String> known = const [],
}) {
  final names = {
    for (final entry in requested)
      for (final name in entry.split(","))
        if (name.trim().isNotEmpty) name.trim(),
  };
  for (final name in names) {
    if (name != "all" && !agents.containsKey(name)) {
      throw FormatException(
        'Unknown agent "$name"; pick ${agents.keys.join(", ")} or all.',
      );
    }
  }
  if (names.contains("all")) return agents.keys.toSet();
  if (names.isNotEmpty) return {...known, ...names};
  final found = {
    ...known.where(agents.containsKey),
    for (final agent in agents.values)
      if (agent.presentIn(root)) agent.name,
  };
  return found.isEmpty ? agents.keys.toSet() : found;
}

String _cursorPath(String skill, String file) =>
    file == "SKILL.md" ? "$skill.mdc" : "$skill/$file";

/// A skill's `SKILL.md` as a Cursor rule: the frontmatter keeps the
/// description, which Cursor uses to decide when to apply it.
String _cursorRule(String path, String text) {
  if (p.posix.basename(path) != "SKILL.md") return text;
  final match = RegExp(r"^---\n(.*?)\n---\n", dotAll: true).firstMatch(text);
  if (match == null) return text;
  final description = RegExp(
    r"^description:\s*(.*)$",
    multiLine: true,
  ).firstMatch(match.group(1)!)?.group(1);
  final body = text.substring(match.end).replaceAllMapped(
    RegExp(r"\]\(([^)]+)\)"),
    (link) {
      final target = Uri.tryParse(link[1]!);
      if (target == null ||
          target.hasScheme ||
          target.hasAbsolutePath ||
          target.path.isEmpty) {
        return link[0]!;
      }
      return "](${p.posix.dirname(path)}/$target)";
    },
  );
  return "---\n"
      "description: ${description ?? ""}\n"
      "globs:\n"
      "alwaysApply: false\n"
      "---\n"
      "$body";
}
