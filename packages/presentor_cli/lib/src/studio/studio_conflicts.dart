import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/studio/studio_git.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";

/// The two commands that resolve a [StudioConflict]: one takes their side,
/// one keeps ours. Each, run as printed, resolves it.
typedef ConflictCommands = ({String takeTheirs, String keepOurs});

/// The commands that resolve a [StudioConflict], from the description of
/// the table it is on ([StudioTable]).
extension StudioConflictCommands on StudioConflict {
  /// The commands that resolve this conflict in the studio file at [path]
  /// of [talk], as the table it is on writes its rows: for a value, the
  /// command that sets it (`presentor studio set` for a setting, `clip set`
  /// for a value of a clip); for a whole row, the command that writes it
  /// (`clip put`) or removes it (`clip rm`, `unset`) for a side without
  /// it.
  ///
  /// A conflict on a value no command writes, such as a setting of a newer
  /// Presentor, keeps ours with `presentor studio resolve` or takes their
  /// whole file with `git checkout --theirs`. Every word is quoted for a
  /// POSIX shell ([shellCommand]).
  ConflictCommands commandsIn(String talk, String path) {
    final table = described;
    List<String>? words(Object? side) => switch (column) {
      _ when table == null => null,
      final column? => table.cellWords(talk, key, column, side),
      null when side is Map<String, Object?> => table.putWords(talk, key, side),
      null when side == null => table.removeWords(talk, key),
      null => null,
    };
    final (theirs, ours) = (words(this.theirs), words(this.ours));
    if (theirs != null && ours != null) {
      return (takeTheirs: _presentor(theirs), keepOurs: _presentor(ours));
    }
    return (
      takeTheirs: shellCommand(["git", "checkout", "--theirs", "--", path]),
      keepOurs: _presentor([
        "resolve",
        talk,
        this.table,
        jsonEncode(key),
        ?column,
      ]),
    );
  }

  /// This conflict and its [commands] as JSON, for `presentor studio show
  /// --json`.
  Map<String, Object?> toJsonWith(ConflictCommands commands) => {
    ...toJson(),
    "label": label,
    "takeTheirs": commands.takeTheirs,
    "keepOurs": commands.keepOurs,
  };
}

String _presentor(List<String> words) =>
    shellCommand(["presentor", "studio", ...words]);

/// The git operation that met the two sides of a studio file, which names
/// what ours and theirs are and the step that finishes it once every
/// conflict is resolved.
enum GitMeeting {
  /// A merge: ours is the branch checked out, theirs the one merged in.
  merge(
    ours: "the branch you are on",
    theirs: "the branch being merged",
    next: ["git", "commit", "--no-edit"],
  ),

  /// A rebase: ours is the branch rebased onto, with the commits replayed
  /// so far, and theirs the commit being replayed, your own.
  rebase(
    ours: "the branch being rebased onto, with the commits replayed so far",
    theirs: "your commit being replayed",
    next: ["GIT_EDITOR=true", "git", "rebase", "--continue"],
  ),

  /// A cherry pick: ours is the branch checked out, theirs the commit
  /// picked.
  cherryPick(
    ours: "the branch you are on",
    theirs: "the commit being picked",
    next: ["git", "cherry-pick", "--continue", "--no-edit"],
  ),

  /// A revert: ours is the branch checked out, theirs the undoing of the
  /// commit reverted.
  revert(
    ours: "the branch you are on",
    theirs: "the undoing of the commit being reverted",
    next: ["git", "revert", "--continue", "--no-edit"],
  ),

  /// No operation is under way any more, such as when the merge was
  /// committed with the conflicts in the file.
  done(
    ours: "what was checked out",
    theirs: "what was merged in",
    next: ["git", "commit"],
  );

  const GitMeeting({
    required this.ours,
    required this.theirs,
    required this.next,
  });

  /// What ours is.
  final String ours;

  /// What theirs is.
  final String theirs;

  /// The words of the step that finishes the operation, after `git add`.
  final List<String> next;

  /// The operation under way in the git checkout of [folder]. With
  /// [driving], as the merge driver asks while git runs it: a merge and a
  /// rebase are seen then, and a cherry pick is assumed for the rest, since
  /// git writes what it picks only after the driver returns.
  static GitMeeting of(String folder, {bool driving = false}) {
    final found = Process.runSync("git", [
      "rev-parse",
      "--absolute-git-dir",
    ], workingDirectory: folder);
    if (found.exitCode != 0) return done;
    final dir = "${found.stdout}".trim();
    bool has(String name) =>
        FileSystemEntity.typeSync(p.join(dir, name)) !=
        FileSystemEntityType.notFound;
    if (has("rebase-merge") || has("rebase-apply")) return rebase;
    if (has("MERGE_HEAD")) return merge;
    if (has("CHERRY_PICK_HEAD")) return cherryPick;
    if (has("REVERT_HEAD")) return revert;
    if (!driving) return done;
    final action = Platform.environment["GIT_REFLOG_ACTION"] ?? "";
    if (action.startsWith("merge") || action.startsWith("pull")) return merge;
    return cherryPick;
  }

  /// The name people call it by.
  String get word => switch (this) {
    merge => "merge",
    rebase => "rebase",
    cherryPick => "cherry pick",
    revert => "revert",
    done => "merge",
  };
}

/// The report of studio conflicts for people.
extension StudioConflictReport on List<StudioConflict> {
  /// The report of these conflicts in the studio file at [path] of [talk],
  /// met by [meeting]: what ours and theirs are, per conflict what it is on,
  /// the base, our and their values, and the one command that takes their
  /// side or keeps ours, then the step that finishes [meeting].
  String reportIn(String talk, String path, GitMeeting meeting) {
    final out = StringBuffer()
      ..writeln(
        "CONFLICT in $path: both sides of the ${meeting.word} changed these "
        "differently.",
      )
      ..writeln(
        "The file holds ours (${meeting.ours}) with every clean change from "
        "theirs (${meeting.theirs}), and these conflicts in its "
        "${StudioTable.conflicts.name} table.",
      )
      ..writeln();
    for (final conflict in this) {
      final commands = conflict.commandsIn(talk, path);
      out
        ..writeln(conflict.label)
        ..writeln("  base   ${conflict.show(conflict.base)}")
        ..writeln("  ours   ${conflict.show(conflict.ours)}   (kept now)")
        ..writeln("  theirs ${conflict.show(conflict.theirs)}")
        ..writeln("  take theirs: ${commands.takeTheirs}")
        ..writeln("  keep ours:   ${commands.keepOurs}")
        ..writeln();
    }
    out
      ..writeln(
        "Run one command per conflict; presentor studio check $talk fails "
        "until none are left.",
      )
      ..writeln(
        "Then: ${shellCommand(["git", "add", path])} && "
        "${meeting.next.join(" ")}",
      );
    return out.toString();
  }
}
