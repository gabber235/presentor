import "dart:io";

import "package:presentor_studio/presentor_studio.dart";

import "knob_studio.dart";

/// What one side of a git merge writes into the studio file of a talk.
typedef StudioWrites = void Function(StudioStore store);

/// Real git merges of a talk's studio file, with the merge driver a talks
/// folder has.
class StudioGit {
  /// Builds the command line git runs as its merge driver.
  factory StudioGit() {
    final scratch = Directory.systemTemp.createTempSync("studio_git");
    final built = Process.runSync("dart", [
      ...["build", "cli", "-t", "bin/presentor.dart", "-o", scratch.path],
    ], workingDirectory: "../presentor_cli");
    if (built.exitCode != 0) throw StateError("${built.stderr}");
    return StudioGit._(scratch);
  }

  const StudioGit._(this._scratch);

  final Directory _scratch;

  /// Removes the command line again.
  void delete() => _scratch.deleteSync(recursive: true);

  /// Has two branches change the studio file [base] made in [folder] and
  /// brings them together: [theirs] merged into the branch of [ours], or with
  /// [rebase] replayed on it.
  void meet(
    TalkFolder folder, {
    required StudioWrites base,
    required StudioWrites ours,
    required StudioWrites theirs,
    bool rebase = false,
  }) {
    final path = "${_scratch.path}/bundle/bin:${Platform.environment["PATH"]}";
    int git(List<String> arguments, {bool conflicts = false}) {
      final done = Process.runSync(
        "git",
        arguments,
        workingDirectory: folder.path,
        environment: {"PATH": path},
      );
      if ((done.exitCode != 0) == conflicts) return done.exitCode;
      throw StateError("git ${arguments.join(" ")}: ${done.stderr}");
    }

    void commit(StudioWrites writes) {
      final store = StudioStore.open(folder.db);
      writes(store);
      store.close();
      git(["add", "-A"]);
      git(["commit", "-qm", "write"]);
    }

    git(["init", "-qb", "main"]);
    for (final MapEntry(:key, :value) in {
      "user.name": "studio",
      "user.email": "studio@example.com",
      "merge.studio.driver": "presentor studio merge %O %A %B %P",
    }.entries) {
      git(["config", key, value]);
    }
    File(
      "${folder.path}/.gitattributes",
    ).writeAsStringSync("studio.db -text merge=studio\n");
    commit(base);
    git(["checkout", "-qb", "other"]);
    commit(theirs);
    git(["checkout", "-q", "main"]);
    commit(ours);
    if (rebase) git(["checkout", "-q", "other"]);
    git(rebase ? ["rebase", "main"] : ["merge", "other"], conflicts: true);
  }
}
