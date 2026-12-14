import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/talks_folder.dart";
import "package:yaml/yaml.dart";

/// The `.gitattributes` line that has git merge, add and diff every
/// studio file through `presentor studio`.
const studioAttributes =
    "studio.db -text merge=presentor-studio diff=presentor-studio "
    "filter=presentor-studio";

/// The `.gitignore` lines of a studio file's side files: SQLite's journal
/// while a write by hand (such as with `sqlite3`) is halfway. Presentor
/// keeps its own journal in memory, and a merge keeps its conflicts in the
/// file.
const studioIgnores = ["studio.db-journal"];

/// The local git config that defines the merge driver, the merge of
/// criss cross bases, the clean filter and the diff of studio files.
const studioGitConfig = {
  "merge.presentor-studio.name": "Presentor studio row merge",
  "merge.presentor-studio.driver": "presentor studio merge %O %A %B %P",
  "merge.presentor-studio.recursive": "presentor-studio-inner",
  "merge.presentor-studio-inner.name": "Presentor studio merge of merge bases",
  "merge.presentor-studio-inner.driver":
      "presentor studio merge-inner %O %A %B",
  "filter.presentor-studio.clean": "presentor studio clean %f",
  "diff.presentor-studio.textconv": "presentor studio textconv",
};

/// What the talks folder at [root] lacks of the git setup of studio files,
/// one line each, such as `.gitignore: studio.db-journal` or
/// `git config filter.presentor-studio.clean`; empty when it has it all or
/// is not in a git repository.
List<String> missingStudioGit(String root) {
  if (!_inGit(root)) return const [];
  return [
    if (!_lines(root, ".gitattributes").contains(studioAttributes))
      ".gitattributes: $studioAttributes",
    for (final line in studioIgnores)
      if (!_lines(root, ".gitignore").contains(line)) ".gitignore: $line",
    for (final MapEntry(:key, :value) in studioGitConfig.entries)
      if (_config(root, key) != value) "git config $key",
  ];
}

/// Writes what [missingStudioGit] finds missing: the lines into
/// `.gitattributes` and `.gitignore` at [root], after what they hold, and
/// the values into the repository's local git config. Returns what it
/// wrote.
List<String> syncStudioGit(String root) {
  final missing = missingStudioGit(root);
  if (missing.isEmpty) return const [];
  for (final (file, lines) in [
    (".gitattributes", [studioAttributes]),
    (".gitignore", studioIgnores),
  ]) {
    final have = _lines(root, file);
    final add = [
      for (final line in lines)
        if (!have.contains(line)) line,
    ];
    if (add.isEmpty) continue;
    final target = File(p.join(root, file));
    final before = target.existsSync() ? target.readAsStringSync() : "";
    final joint = before.isEmpty || before.endsWith("\n") ? "" : "\n";
    target.writeAsStringSync("$before$joint${add.join("\n")}\n");
  }
  for (final MapEntry(:key, :value) in studioGitConfig.entries) {
    if (_config(root, key) == value) continue;
    final result = Process.runSync("git", [
      "config",
      "--local",
      key,
      value,
    ], workingDirectory: root);
    if (result.exitCode != 0) {
      throw StateError("git config $key failed: ${result.stderr}");
    }
  }
  return missing;
}

/// The `.gitattributes` lines that store the audio of the talks at
/// [talks], their folders relative to the talks folder, in Git LFS: the
/// files under a talk's `audio` folder. One line per top folder that holds
/// talks, such as `talks/**/audio/** filter=lfs ...`, so a talk in a course
/// folder below it, or a new one, is covered too; `talks` when there are
/// none.
List<String> audioAttributesFor(Iterable<String> talks) {
  final tops = {
    for (final talk in talks)
      if (p.split(p.normalize(talk)) case [final top, ...] when top != ".") top,
  };
  return [
    for (final top in tops.isEmpty ? const ["talks"] : (tops.toList()..sort()))
      "$top/**/audio/** filter=lfs diff=lfs merge=lfs -text",
  ];
}

/// The `.gitattributes` lines that store the audio of the talks of the
/// talks folder at [root] in Git LFS ([audioAttributesFor]).
List<String> audioAttributes(String root) {
  final List<String> talks;
  try {
    talks = [
      for (final talk in TalksFolder.read(root).talks)
        p.relative(talk.package.path, from: root),
    ];
  } on Object catch (error) {
    if (error is! FileSystemException &&
        error is! YamlException &&
        error is! TalksFolderException) {
      rethrow;
    }
    return audioAttributesFor(const []);
  }
  return audioAttributesFor(talks);
}

/// The local git config of the Git LFS filter: plain `git-lfs` commands,
/// found on the path, as `git lfs install` writes them. A filter that runs
/// git-lfs from a fixed path, such as one of a Nix store, breaks once that
/// path is gone.
const lfsFilterConfig = {
  "filter.lfs.process": "git-lfs filter-process",
  "filter.lfs.clean": "git-lfs clean -- %f",
  "filter.lfs.smudge": "git-lfs smudge -- %f",
  "filter.lfs.required": "true",
};

/// What the talks folder at [root] lacks to keep its audio in Git LFS, one
/// line each: the [audioAttributes] lines, git-lfs itself, the
/// [lfsFilterConfig] entries its local git config does not hold as they
/// are, and the pre-push hook in the folder's hooks folder that uploads the
/// audio a push needs. Empty when it has it all or is not in a git
/// repository.
List<String> missingAudioLfs(String root) {
  if (!_inGit(root)) return const [];
  final installed = _lfsInstalled(root);
  final have = _lines(root, ".gitattributes");
  return [
    for (final line in audioAttributes(root))
      if (!have.contains(line)) ".gitattributes: $line",
    if (!installed) "git-lfs: not installed",
    if (installed)
      for (final MapEntry(:key, :value) in lfsFilterConfig.entries)
        if (_localConfig(root, key) != value) "git config $key: $value",
    if (installed && !_pushesLfs(root)) "pre-push hook: git lfs pre-push",
  ];
}

/// Writes what [missingAudioLfs] finds missing and can write: the lines
/// into `.gitattributes` at [root], after what it holds, the
/// [lfsFilterConfig] entries into the local git config, and the hooks of
/// `git lfs install --local`, which leaves the hooks the folder has alone.
/// Returns what it wrote; git-lfs itself it cannot install.
List<String> syncAudioLfs(String root) {
  final missing = missingAudioLfs(root);
  const prefix = ".gitattributes: ";
  final written = [
    for (final line in missing)
      if (line.startsWith(prefix)) line,
  ];
  if (written.isNotEmpty) {
    _append(root, ".gitattributes", [
      for (final line in written) line.substring(prefix.length),
    ]);
  }
  final hooks = [
    for (final line in missing)
      if (line.startsWith("pre-push")) line,
  ];
  if (hooks.isNotEmpty) {
    _git(root, ["lfs", "install", "--local"]);
  }
  final filter = [
    for (final line in missing)
      if (line.startsWith("git config")) line,
  ];
  for (final MapEntry(:key, :value) in lfsFilterConfig.entries) {
    if (filter.contains("git config $key: $value")) {
      _git(root, ["config", "--local", key, value]);
    }
  }
  return [...written, ...hooks, ...filter];
}

void _git(String root, List<String> arguments) {
  final result = Process.runSync("git", arguments, workingDirectory: root);
  if (result.exitCode != 0) {
    throw StateError("git ${arguments.join(" ")} failed: ${result.stderr}");
  }
}

String? _localConfig(String root, String key) {
  final result = Process.runSync("git", [
    "config",
    "--local",
    "--get",
    key,
  ], workingDirectory: root);
  return result.exitCode == 0 ? (result.stdout as String).trim() : null;
}

void _append(String root, String file, List<String> lines) {
  final target = File(p.join(root, file));
  final before = target.existsSync() ? target.readAsStringSync() : "";
  final joint = before.isEmpty || before.endsWith("\n") ? "" : "\n";
  target.writeAsStringSync("$before$joint${lines.join("\n")}\n");
}

bool _lfsInstalled(String root) {
  try {
    return Process.runSync("git", [
          "lfs",
          "version",
        ], workingDirectory: root).exitCode ==
        0;
  } on ProcessException {
    return false;
  }
}

/// Whether the pre-push hook git runs in [root] (in `core.hooksPath` when
/// set) uploads LFS files.
bool _pushesLfs(String root) {
  final result = Process.runSync("git", [
    "rev-parse",
    "--git-path",
    "hooks",
  ], workingDirectory: root);
  if (result.exitCode != 0) return false;
  final hooks = p.join(root, (result.stdout as String).trim());
  final hook = File(p.join(hooks, "pre-push"));
  return hook.existsSync() &&
      hook.readAsStringSync().contains("git lfs pre-push");
}

bool _inGit(String root) =>
    Process.runSync("git", [
      "rev-parse",
      "--git-dir",
    ], workingDirectory: root).exitCode ==
    0;

List<String> _lines(String root, String file) {
  final target = File(p.join(root, file));
  if (!target.existsSync()) return const [];
  return [for (final line in target.readAsLinesSync()) line.trim()];
}

String? _config(String root, String key) {
  final result = Process.runSync("git", [
    "config",
    "--local",
    "--get",
    key,
  ], workingDirectory: root);
  return result.exitCode == 0 ? (result.stdout as String).trim() : null;
}
