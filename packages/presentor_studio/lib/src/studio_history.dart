import "dart:io";

import "package:path/path.dart" as p;

/// A file as a commit of git holds it: [commit], and [path] from the top of
/// the repository.
typedef GitVersion = ({String commit, String path});

/// What git can bring back of the files in this folder, such as the audio of a
/// sound a prune on another branch removed.
extension FilesOfGit on Directory {
  /// The last version of [file], a path in this folder, the commit checked out
  /// here has or once had, or null where git knows none.
  GitVersion? lastVersionOf(String file) {
    final name = p.posix.joinAll(p.split(file));
    final commit = _git(["rev-list", "-1", "HEAD", "--", name]);
    if (commit == null) return null;
    for (final source in [commit, "$commit^"]) {
      final held = _git([
        ...["ls-tree", "--full-name", "--name-only", source, "--", name],
      ]);
      if (held != null) return (commit: source, path: held);
    }
    return null;
  }

  /// Puts the last version of [file] back in this folder and leaves what is to
  /// be committed as it is ([lastVersionOf]). Returns whether it is there.
  bool bringBack(String file) {
    if (lastVersionOf(file) case (:final commit, path: final held)) {
      _git(["restore", "--source=$commit", "--worktree", "--", ":/$held"]);
    }
    return File(p.join(path, file)).existsSync();
  }

  String? _git(List<String> arguments) {
    final ProcessResult result;
    try {
      result = Process.runSync("git", arguments, workingDirectory: path);
    } on ProcessException {
      return null;
    }
    final out = "${result.stdout}".trim();
    return result.exitCode == 0 && out.isNotEmpty ? out : null;
  }
}
