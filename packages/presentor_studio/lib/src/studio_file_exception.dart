import "package:presentor_studio/src/studio_backup.dart";

/// Why a studio file cannot be read or written.
enum StudioFileProblem {
  /// The file has a schema of a newer Presentor.
  newer,

  /// The file has an older schema, which this Presentor does not read.
  older,

  /// SQLite finds the file's pages broken, such as after a save that was
  /// stopped halfway.
  damaged,

  /// The file is there but no whole SQLite file: cut short, or no SQLite
  /// file at all, or not there when a write needs it.
  notWhole,

  /// The file is there and holds nothing, for longer than git takes to write
  /// one, such as after a copy to a full disk.
  empty,

  /// SQLite could not read the file for another reason, such as an error
  /// of the disk.
  unreadable,

  /// Another program held the lock of the file for longer than a connection
  /// waits ([StudioStore.busyTimeout]). It says nothing about the file.
  locked;

  /// Whether nothing in the file can be read any more, so putting another
  /// file in its place ([StudioBackup.restore]) loses nothing.
  bool get isLost => switch (this) {
    damaged || notWhole || empty => true,
    newer || older || unreadable || locked => false,
  };
}

/// A studio file that cannot be read or written, with a [message] that
/// says what is wrong and the command that fixes it.
class StudioFileException implements Exception {
  /// Creates the report that the studio file at [path] has [problem], with
  /// what SQLite or the store found as [detail].
  const StudioFileException(this.path, this.problem, this.detail);

  /// The path of the studio file.
  final String path;

  /// What is wrong with it.
  final StudioFileProblem problem;

  /// What was found, such as `schema 3, this Presentor knows 2`.
  final String detail;

  /// What is wrong, in one sentence.
  String get summary => switch (problem) {
    StudioFileProblem.newer =>
      "The studio file $path is of a newer Presentor ($detail).",
    StudioFileProblem.older =>
      "The studio file $path has an older schema ($detail).",
    StudioFileProblem.damaged =>
      "The studio file $path is damaged ($detail), as a save that was "
          "stopped halfway can leave it.",
    StudioFileProblem.notWhole => "No whole studio file is at $path ($detail).",
    StudioFileProblem.empty =>
      "The studio file $path is empty, as a full disk or a stopped copy can "
          "leave it.",
    StudioFileProblem.unreadable =>
      "The studio file $path cannot be read ($detail).",
    StudioFileProblem.locked =>
      "Another program is writing the studio file $path ($detail).",
  };

  /// What is wrong and how to fix it, in one or two sentences.
  String get message => switch (problem) {
    StudioFileProblem.newer =>
      "$summary Upgrade Presentor to read it: presentor upgrade.",
    StudioFileProblem.older =>
      "$summary Open it with the Presentor that made it, or move it away: "
          "the next edit makes a new one.",
    StudioFileProblem.damaged ||
    StudioFileProblem.notWhole ||
    StudioFileProblem.empty => "$summary $_restore",
    StudioFileProblem.unreadable =>
      "$summary Try again; if it stays, restore the last committed copy: "
          "git checkout -- $path",
    StudioFileProblem.locked => "$summary Try again once it is done.",
  };

  String get _restore {
    final backup = StudioBackup(path);
    final committed = "estore the last committed copy: git checkout -- $path";
    final kept = switch (backup.made) {
      final made? =>
        "Studio kept a copy on ${"$made".split(".").first}: copy "
            "${backup.file.path} over it, or r$committed",
      null => "R$committed",
    };
    if (problem != StudioFileProblem.empty) return kept;
    return "$kept. If you never committed it, delete it and the next edit "
        "makes a new one.";
  }

  @override
  String toString() => message;
}
