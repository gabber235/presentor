import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_cli/src/version.dart";
import "package:yaml/yaml.dart";

/// The `.gitattributes` line that has git merge, add and diff every
/// studio file through `presentor studio`.
const studioAttributes =
    "studio.db -text merge=presentor-studio diff=presentor-studio "
    "filter=presentor-studio";

/// The `.gitattributes` line that has git merge, add and diff the folder's
/// sound library, `sounds/library.db`, as a studio file: by row.
const libraryAttributes =
    "sounds/library.db -text merge=presentor-studio diff=presentor-studio "
    "filter=presentor-studio";

/// The `.gitignore` lines of a studio file's side files, and the sound
/// library's: SQLite's journal while a write by hand (such as with
/// `sqlite3`) is halfway. Presentor keeps its own journal in memory, and a
/// merge keeps its conflicts in the file.
const studioIgnores = ["studio.db-journal", "sounds/library.db-journal"];

/// The local git config that defines the merge driver, the merge of
/// criss cross bases, the clean filter and the diff of studio files.
///
/// git runs them in its own shell. On Windows `dart install` puts a batch file on the path, and
/// that shell only finds one by its whole name.
///
/// The filter is required: git then refuses to add a studio file when the
/// filter fails, where it would store the file as it is, which may be
/// halfway a save. A required filter needs a command to check a file out
/// with too, which here changes nothing.
///
/// The filter says how to install presentor when the shell finds none, which
/// is its exit code 127. Asking the shell first does not work on Windows: it
/// runs a batch file, and says there is none.
Map<String, String> studioGitConfig({bool? windows}) {
  final presentor = windows ?? Platform.isWindows
      ? "presentor.bat"
      : "presentor";
  return {
    "merge.presentor-studio.name": "Presentor studio row merge",
    "merge.presentor-studio.driver": "$presentor studio merge %O %A %B %P",
    "merge.presentor-studio.recursive": "presentor-studio-inner",
    "merge.presentor-studio-inner.name":
        "Presentor studio merge of merge bases",
    "merge.presentor-studio-inner.driver":
        "$presentor studio merge-inner %O %A %B",
    "filter.presentor-studio.clean":
        "$presentor studio clean %f || { "
        r"code=$?; [ $code != 127 ] || "
        "echo 'presentor is not installed, and git needs it to add a studio "
        "file. Install it with: $cliUpdateCommand' >&2; "
        r"exit $code; }",
    "filter.presentor-studio.smudge": "cat",
    "filter.presentor-studio.required": "true",
    "diff.presentor-studio.textconv": "$presentor studio textconv",
  };
}

/// What the talks folder at [root] lacks of the git setup of studio files
/// ([studioGitRequirements]); empty when it has it all or is not in a git
/// repository.
List<GitRequirement> missingStudioGit(String root) =>
    _unmet(root, studioGitRequirements);

/// Writes what [missingStudioGit] finds missing: the lines into
/// `.gitattributes` and `.gitignore` at [root], after what they hold, and
/// the values into the repository's local git config. Returns what it
/// wrote.
List<GitRequirement> syncStudioGit(String root) =>
    _sync(root, studioGitRequirements);

/// What git needs in the talks folder at [root] to merge, add and diff
/// studio files through `presentor studio`.
List<GitRequirement> studioGitRequirements(String root) => [
  const GitLine(".gitattributes", studioAttributes),
  const GitLine(".gitattributes", libraryAttributes),
  for (final line in studioIgnores) GitLine(".gitignore", line),
  for (final MapEntry(:key, :value) in studioGitConfig().entries)
    GitConfig(key, value),
];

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

/// The `.gitattributes` line that stores the audio of the folder's sound
/// library, under `sounds/audio`, in Git LFS.
const libraryAudioAttributes =
    "sounds/audio/** filter=lfs diff=lfs merge=lfs -text";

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

/// What git needs in the talks folder at [root] to keep the audio of its
/// talks and its sound library in Git LFS: the [audioAttributes] lines and
/// [libraryAudioAttributes], git-lfs itself, and once
/// it is there the [lfsFilterConfig] entries as they are and the pre-push
/// hook that uploads the audio a push needs ([LfsPushHook]).
List<GitRequirement> audioLfsRequirements(String root) => [
  for (final line in audioAttributes(root)) GitLine(".gitattributes", line),
  const GitLine(".gitattributes", libraryAudioAttributes),
  if (!_lfsInstalled(root))
    const LfsInstalled()
  else ...[
    for (final MapEntry(:key, :value) in lfsFilterConfig.entries)
      GitConfig(key, value),
    const LfsPushHook(),
  ],
];

/// What the talks folder at [root] lacks to keep its audio in Git LFS
/// ([audioLfsRequirements]); empty when it has it all or is not in a git
/// repository.
List<GitRequirement> missingAudioLfs(String root) =>
    _unmet(root, audioLfsRequirements);

/// Writes what [missingAudioLfs] finds missing and can write: the lines
/// into `.gitattributes` at [root], the [lfsFilterConfig] entries into the
/// local git config, and the pre-push hook where the folder has none of
/// its own. Returns what it wrote; git-lfs itself, and a line in a push
/// hook of the folder's own, are left to the presenter ([GitRequirement.byHandIn]).
List<GitRequirement> syncAudioLfs(String root) =>
    _sync(root, audioLfsRequirements);

List<GitRequirement> _unmet(
  String root,
  List<GitRequirement> Function(String root) requirements,
) => [
  if (inGit(root))
    for (final requirement in requirements(root))
      if (!requirement.metIn(root)) requirement,
];

List<GitRequirement> _sync(
  String root,
  List<GitRequirement> Function(String root) requirements,
) => [
  for (final requirement in _unmet(root, requirements))
    if (requirement.byHandIn(root) == null) requirement..writeIn(root),
];

/// One thing a talks folder's git checkout needs, which `presentor check` checks
/// ([metIn]) and `presentor setup sync` writes ([writeIn]), or which the
/// presenter does by hand ([byHandIn]).
sealed class GitRequirement {
  const GitRequirement();

  /// What it is, as `presentor check` names it when it is missing, such as
  /// `.gitignore: studio.db-journal`.
  String get line;

  /// Whether the checkout at [root] has it.
  bool metIn(String root);

  /// What the presenter does by hand to meet it in the checkout at [root],
  /// or null when [writeIn] can.
  String? byHandIn(String root) => null;

  /// Writes it into the checkout at [root].
  ///
  /// Throws a [StateError] when git refuses it.
  void writeIn(String root);

  @override
  String toString() => line;
}

/// A [line] of the [file] at the root of the folder, such as
/// `.gitattributes`, added after the lines it holds.
class GitLine extends GitRequirement {
  /// The line [line] of [file].
  const GitLine(this.file, this.text);

  /// The file, relative to the root of the folder.
  final String file;

  /// The line.
  final String text;

  @override
  String get line => "$file: $text";

  @override
  bool metIn(String root) => _lines(root, file).contains(text);

  @override
  void writeIn(String root) {
    final target = File(p.join(root, file));
    final before = target.existsSync() ? target.readAsStringSync() : "";
    final end = before.contains("\r\n") ? "\r\n" : "\n";
    final joint = before.isEmpty || before.endsWith("\n") ? "" : end;
    target.writeAsStringSync("$before$joint$text$end");
  }
}

/// An entry of the checkout's local git config.
class GitConfig extends GitRequirement {
  /// The entry [key] set to [value].
  const GitConfig(this.key, this.value);

  /// The key, such as `filter.lfs.clean`.
  final String key;

  /// The value it needs.
  final String value;

  @override
  String get line => "git config $key: $value";

  @override
  bool metIn(String root) {
    final result = Process.runSync("git", [
      ...["config", "--local", "--get", key],
    ], workingDirectory: root);
    return result.exitCode == 0 && "${result.stdout}".trim() == value;
  }

  @override
  void writeIn(String root) => _git(root, ["config", "--local", key, value]);
}

/// git-lfs on the path, which no sync can install.
class LfsInstalled extends GitRequirement {
  /// git-lfs, installed.
  const LfsInstalled();

  @override
  String get line => "git-lfs: not installed";

  @override
  bool metIn(String root) => _lfsInstalled(root);

  @override
  String? byHandIn(String root) =>
      "Install git-lfs (https://git-lfs.com), then run presentor setup sync.";

  @override
  void writeIn(String root) {}
}

/// The pre-push hook git runs in the checkout (in `core.hooksPath` when
/// set), running `git lfs pre-push` so a push uploads the audio it needs.
/// Where the checkout has no pre-push hook, the sync writes the one `git
/// lfs install` writes; a pre-push hook of the folder's own is never
/// changed, since `git lfs pre-push` reads the refs git gives the hook on
/// its input, which the own hook reads too: the presenter adds it there.
class LfsPushHook extends GitRequirement {
  /// The pre-push hook, running Git LFS.
  const LfsPushHook();

  /// The line of the hook that runs Git LFS.
  static const run = r'git lfs pre-push "$@"';

  /// The hook `git lfs install` writes when the checkout has none.
  static const hook =
      "#!/bin/sh\n"
      "command -v git-lfs >/dev/null 2>&1 || { printf >&2 \"\\n%s\\n\\n\" "
      "\"This repository is configured for Git LFS but 'git-lfs' was not "
      "found on your path. If you no longer wish to use Git LFS, remove "
      "this hook by deleting the 'pre-push' file in the hooks directory "
      "(set by 'core.hookspath'; usually '.git/hooks').\"; exit 2; }\n"
      "$run\n";

  @override
  String get line => "pre-push hook: git lfs pre-push";

  @override
  bool metIn(String root) {
    final hook = _hookIn(root);
    return hook != null &&
        hook.existsSync() &&
        hook.readAsStringSync().contains("git lfs pre-push");
  }

  @override
  String? byHandIn(String root) {
    final hook = _hookIn(root);
    if (hook == null || !hook.existsSync()) return null;
    return "The pre-push hook ${hook.path} is the folder's own: add the line "
        "$run to it, so that it gets the refs git gives the hook on its "
        "input (git lfs update --manual shows it), then run presentor "
        "check again.";
  }

  @override
  void writeIn(String root) {
    final hook = _hookIn(root);
    if (hook == null) throw StateError("git finds no hooks folder in $root");
    hook
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(LfsPushHook.hook);
    if (!Platform.isWindows) Process.runSync("chmod", ["+x", hook.path]);
  }

  /// The pre-push hook file git runs in [root], or null outside git.
  static File? _hookIn(String root) {
    final result = Process.runSync("git", [
      ...["rev-parse", "--git-path", "hooks"],
    ], workingDirectory: root);
    if (result.exitCode != 0) return null;
    return File(p.join(p.join(root, "${result.stdout}".trim()), "pre-push"));
  }
}

void _git(String root, List<String> arguments) {
  final result = Process.runSync("git", arguments, workingDirectory: root);
  if (result.exitCode == 0) return;
  throw StateError("git ${arguments.join(" ")} failed: ${result.stderr}");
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

/// Whether the folder at [root] is in a git repository, and there is a git to
/// ask.
bool inGit(String root) {
  try {
    return Process.runSync("git", [
          "rev-parse",
          "--git-dir",
        ], workingDirectory: root).exitCode ==
        0;
  } on ProcessException {
    return false;
  }
}

List<String> _lines(String root, String file) {
  final target = File(p.join(root, file));
  if (!target.existsSync()) return const [];
  return [for (final line in target.readAsLinesSync()) line.trim()];
}
