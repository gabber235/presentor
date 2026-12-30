import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/studio/studio_git_setup.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";

/// A git repository with one studio file, merged by the driver a talks
/// folder has.
class StudioRepository {
  /// Makes the repository in a folder of its own, with [environment] for git
  /// to find `presentor` by.
  StudioRepository(this.environment)
    : folder = Directory.systemTemp.createTempSync("studio_repository") {
    for (final arguments in [
      ["init", "-q", "-b", "main"],
      ["config", "user.email", "studio@example.com"],
      ["config", "user.name", "studio"],
      ["config", "core.editor", "true"],
      for (final MapEntry(:key, :value) in studioGitConfig().entries)
        ["config", key, value],
    ]) {
      git(arguments);
    }
    File(
      p.join(folder.path, ".gitattributes"),
    ).writeAsStringSync("$studioAttributes\n");
    StudioStore.create(file).close();
  }

  /// Where git finds `presentor`.
  final Map<String, String> environment;

  /// The folder of the repository.
  final Directory folder;

  /// The studio file.
  String get file => p.join(folder.path, StudioStore.file);

  /// Removes the repository.
  void delete() => folder.deleteSync(recursive: true);

  /// Runs git, and throws when it does not end as [stops] says: a merge that
  /// leaves something open stops.
  void git(List<String> arguments, {bool stops = false}) {
    final done = Process.runSync(
      "git",
      arguments,
      workingDirectory: folder.path,
      environment: environment,
    );
    if ((done.exitCode != 0) == stops) return;
    throw StateError(
      "git ${arguments.join(" ")} ${stops ? "should stop" : "failed"}: "
      "${done.stdout}${done.stderr}",
    );
  }

  /// What the file holds.
  StudioRows get rows => StudioStore.read(file, (store) => store.rows);

  /// Writes what [change] makes of what the file holds.
  AppliedChange write(StudioChange Function(StudioRows rows) change) {
    final store = StudioStore.open(file);
    try {
      return store.update((held) => change(held.rows));
    } finally {
      store.close();
    }
  }

  /// Commits everything, after writing [change].
  void commit([StudioChange? change]) {
    if (change != null) write((_) => change);
    git(["add", "-A"]);
    git(["commit", "-q", "--allow-empty", "-m", "write"]);
  }

  /// Starts the branch [name] at [from] and goes to it.
  void branch(String name, {String from = "main"}) =>
      git(["checkout", "-q", "-b", name, from]);

  /// Goes to the branch [name].
  void on(String name) => git(["checkout", "-q", name]);
}
