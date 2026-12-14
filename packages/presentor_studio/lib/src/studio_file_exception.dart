/// Why a studio file cannot be read or written.
enum StudioFileProblem {
  /// The file has a schema of a newer Presentor.
  newer,

  /// The file has an older schema, which a write brings up to date.
  older,

  /// SQLite finds the file's pages broken, such as after a save that was
  /// stopped halfway.
  damaged,

  /// The file is there but no whole SQLite file: cut short, or no SQLite
  /// file at all, or not there when a write needs it.
  notWhole,

  /// SQLite could not read the file for another reason, such as a lock
  /// held past the busy timeout or an error of the disk.
  unreadable,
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

  /// What is wrong and how to fix it, in one or two sentences.
  String get message => switch (problem) {
    StudioFileProblem.newer =>
      "The studio file $path is of a newer Presentor ($detail). Upgrade "
          "Presentor to read it: presentor upgrade.",
    StudioFileProblem.older =>
      "The studio file $path has an older schema ($detail). Any presentor "
          "studio set or presentor studio unset of its talk brings it up to "
          "date.",
    StudioFileProblem.damaged =>
      "The studio file $path is damaged ($detail), as a save that was "
          "stopped halfway can leave it. Restore the last committed copy: "
          "git checkout -- $path",
    StudioFileProblem.notWhole =>
      "No whole studio file is at $path ($detail). If no git checkout is "
          "writing it, restore the last committed copy: "
          "git checkout -- $path",
    StudioFileProblem.unreadable =>
      "The studio file $path cannot be read ($detail). Try again; if it "
          "stays, restore the last committed copy: git checkout -- $path",
  };

  @override
  String toString() => message;
}
