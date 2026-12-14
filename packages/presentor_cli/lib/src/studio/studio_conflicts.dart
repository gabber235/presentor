import "dart:convert";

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
  /// (`clip put`, which brings back the clip's audio from git when it is
  /// gone) or removes it (`clip rm`, `unset`) for a side without it.
  ///
  /// A conflict no table writes, such as one on a schema, keeps ours with
  /// `presentor studio resolve` or takes their whole file with `git
  /// checkout --theirs`. Every word is quoted for a POSIX shell
  /// ([shellCommand]).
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

/// The report of studio conflicts for people.
extension StudioConflictReport on List<StudioConflict> {
  /// The report of these conflicts in the studio file at [path] of [talk]:
  /// per conflict what it is on, the base, our and their values, and the
  /// one command that takes their side or keeps ours.
  String reportIn(String talk, String path) {
    final out = StringBuffer()
      ..writeln("CONFLICT in $path: both sides changed these differently.")
      ..writeln(
        "The file holds your side (ours), every clean change from theirs, "
        "and these conflicts in its ${StudioTable.conflicts.name} table.",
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
      ..writeln("Then: ${shellCommand(["git", "add", path])} && git commit");
    return out.toString();
  }
}
