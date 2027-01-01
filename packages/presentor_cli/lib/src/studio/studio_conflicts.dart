import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/run_tool.dart";
import "package:presentor_cli/src/studio/studio_git_setup.dart";
import "package:presentor_timing/presentor_timing.dart";

/// The commands that choose a version of a [StudioConflict], each null where no
/// command writes it. Each, run as printed, leaves that version in the file and
/// settles the conflict.
typedef ConflictCommands = ({
  /// Takes their version.
  String? takeTheirs,

  /// Has the file hold our version, also where it was edited since.
  String? keepOurs,

  /// Takes each version a later merge added.
  List<String?> takeMore,

  /// Keeps what the file holds now.
  String keepNow,

  /// Takes their whole file, for a value no command writes while git still
  /// has that file.
  String? replaceFile,
});

/// A conflict with the commands that settle it.
typedef PrintedConflict = (StudioConflict, ConflictCommands);

/// The commands that resolve a [StudioConflict], from the description of
/// the table it is on ([StudioTable]).
extension StudioConflictCommands on StudioConflict {
  /// The commands that resolve this conflict in the studio file at [path]
  /// of [talk], which holds [rows], as the table it is on writes its rows: for
  /// a value, the command that sets it (`presentor studio set` for a setting,
  /// `clip set` for a value of a clip); for a whole row, the command that
  /// writes it (`clip put`) or removes it (`clip rm`, `unset`) for a side
  /// without it.
  ///
  /// A pick's sound only a pin sets, so a version of the sound of a pick
  /// row, or of a whole pick row, is taken with `presentor studio pin`, or
  /// `unpin` where it leaves it to the library, after a `clip put` of the
  /// rest of the row for a whole row. A pin needs the sound in [library],
  /// where that is known.
  ///
  /// A version the file cannot hold any more ([unfitIn]) has no command, and
  /// neither has one no command writes, such as a setting of a newer
  /// Presentor. For their version of the latter there is `git checkout
  /// --theirs` where git [hasTheirs]. Every word is quoted for a POSIX shell
  /// ([shellCommand]).
  ConflictCommands commandsIn(
    String talk,
    String path, {
    required StudioRows rows,
    SoundLibrary? library,
    bool hasTheirs = false,
  }) {
    final pick = _isPick(rows);
    String? take(Object? side) {
      if (unfitIn(rows, side) != null || !_isWritten(rows, side, library)) {
        return null;
      }
      if (pick) return _pin(talk, side);
      return switch (_words(talk, side)) {
        final words? => _presentor(words),
        null => null,
      };
    }

    final keepNow = _presentor([
      "resolve",
      talk,
      table,
      jsonEncode(key),
      ?column,
    ]);
    final takeTheirs = take(theirs);
    return (
      takeTheirs: takeTheirs,
      keepOurs: isHeldIn(rows)
          ? (pick ? null : take(ours)) ?? keepNow
          : take(ours),
      takeMore: [for (final side in more) take(side)],
      keepNow: keepNow,
      replaceFile:
          hasTheirs && takeTheirs == null && unfitIn(rows, theirs) == null
          ? shellCommand(["git", "checkout", "--theirs", "--", path])
          : null,
    );
  }

  /// Whether the file with [rows] still holds what it held after the merge.
  bool isHeldIn(StudioRows rows) =>
      described == null || [heldIn(rows)].holds(ours);

  /// Why the file with [rows] cannot hold [side], one of the versions, or null
  /// where it can.
  String? unfitIn(StudioRows rows, Object? side) {
    if (described == null) return null;
    try {
      taking(side, rows: rows);
      return null;
    } on FormatException catch (error) {
      return error.message;
    }
  }

  /// Whether a command that is given [side] as people write it writes [side],
  /// beside the other [rows].
  bool _isWritten(StudioRows rows, Object? side, SoundLibrary? library) {
    final table = described;
    if (table == null) return false;
    if (side == null && column == null) return true;
    final row = switch (side) {
      final Map<String, Object?> row when column == null => row,
      _ => {...?rows.under(table, key).firstOrNull, ...rowWith(side)},
    };
    final written = [
      for (final field in table.columns)
        if (!field.isKey && (column == null || field.columnName == column))
          field,
    ];
    if (written.isEmpty || !written.every((field) => _reads(field, row))) {
      return false;
    }
    if (table.name != StudioTable.clips.name) return true;
    try {
      final clip = StudioClip.ofRow(row, rows.sounds)
        ..checkAttachment({
          for (final clip in rows.layer.clips)
            if (clip.id != "${key.first}") clip.id: clip,
        });
      if (library == null) return true;
      rows.layer.withLibrary(library).checkPickCut(clip);
      return switch (clip.sound) {
        PinnedSound(:final hash) => library.sounds.containsKey(hash),
        _ => true,
      };
    } on FormatException {
      return false;
    }
  }

  /// Whether the value of [field] in [row] is the same once it was written and
  /// read again.
  static bool _reads(StudioColumn field, Map<String, Object?> row) {
    final stored = row[field.columnName];
    if (stored == null) return field.optional;
    final kind = field.kindIn(row);
    final value = kind?.load(stored);
    if (kind == null || value == null) return false;
    final shown = kind.show(value);
    if (field.optional && shown == StudioTable.auto) return false;
    return [kind.parse(shown)].holds(value);
  }

  List<String>? _words(String talk, Object? side) => switch ((
    described,
    column,
  )) {
    (null, _) => null,
    (final table?, final column?) => table.cellWords(talk, key, column, side),
    (final table?, null) when side is Map<String, Object?> => table.putWords(
      talk,
      key,
      side,
    ),
    (final table?, null) when side == null => table.removeWords(talk, key),
    _ => null,
  };

  /// Whether this conflict is on the sound of a pick row or on a whole
  /// pick row: for a whole row its sides say the track, for a value the
  /// row among [rows] does.
  bool _isPick(StudioRows rows) {
    if (table != StudioTable.clips.name) return false;
    bool isPick(Object? row) =>
        row is Map<String, Object?> &&
        row[ClipField.track.columnName] == ClipTrack.pick.name;
    if (column == null) return versions.any(isPick);
    return column == ClipField.sound.columnName &&
        rows.under(StudioTable.clips, key).any(isPick);
  }

  /// The command that takes [side] of a conflict on a pick, or null where none
  /// does: its sound pinned or unpinned, after a `clip put` of the rest of the
  /// row for a whole row, or `clip rm` where [side] has no row.
  String? _pin(String talk, Object? side) {
    final id = "${key.first}";
    String pin(Object? hash) => _presentor([
      if (hash == null) ...[
        "unpin",
        talk,
        id,
      ] else ...[
        "pin",
        talk,
        id,
        "$hash",
      ],
    ]);
    if (column != null) return pin(side);
    if (side == null) return _presentor(["clip", "rm", talk, id]);
    if (side is! Map<String, Object?>) return null;
    final sound = ClipField.sound;
    final put = StudioTable.clips.putWords(talk, key, side);
    if (put == null) return null;
    final rest = [
      for (final word in put)
        if (!word.startsWith("${sound.word}=")) word,
    ];
    return "${_presentor(rest)} && ${pin(side[sound.columnName])}";
  }

  /// This conflict, its [commands] and what the file with [rows] holds there
  /// now as JSON, for `presentor studio show --json`.
  Map<String, Object?> toJsonWith(ConflictCommands commands, StudioRows rows) =>
      {
        ...toJson(),
        "now": heldIn(rows),
        "label": label,
        "takeTheirs": commands.takeTheirs ?? commands.replaceFile,
        "keepOurs": commands.keepOurs,
        if (more.isNotEmpty) "takeMore": commands.takeMore,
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
    ours: "your current branch",
    theirs: "the branch you're merging in",
    next: ["git", "commit", "--no-edit"],
  ),

  /// A rebase: ours is the branch rebased onto, with the commits replayed
  /// so far, and theirs the commit being replayed, your own.
  rebase(
    ours: "the new base plus commits already replayed",
    theirs: "your commit now being replayed",
    next: ["GIT_EDITOR=true", "git", "rebase", "--continue"],
  ),

  /// A cherry pick: ours is the branch checked out, theirs the commit
  /// picked.
  cherryPick(
    ours: "your current branch",
    theirs: "the commit you're applying",
    next: ["git", "cherry-pick", "--continue", "--no-edit"],
  ),

  /// A revert: ours is the branch checked out, theirs the undoing of the
  /// commit reverted.
  revert(
    ours: "your current branch",
    theirs: "the changes that undo the selected commit",
    next: ["git", "revert", "--continue", "--no-edit"],
  ),

  /// No operation is under way any more, such as when the merge was
  /// committed with the conflicts in the file.
  done(
    ours: "the version in use when this choice was recorded",
    theirs: "the other version recorded with it",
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
}

/// Whether git still has their whole version of the file [name] in [folder]:
/// it does until the file is added to the index, and never without git.
bool gitHasTheirs(String folder, String name) {
  if (!inGit(folder)) return false;
  final found = Process.runSync("git", [
    ...["ls-files", "--unmerged", "--", name],
  ], workingDirectory: folder);
  return "${found.stdout}".contains(" 3\t");
}

/// The report of studio conflicts for people.
extension StudioConflictReport on List<PrintedConflict> {
  /// The report of these conflicts in the studio file at [path] of [talk],
  /// which holds [rows], met by [meeting]: what ours and theirs are, per
  /// conflict what it is on, the base and every version, which of them is in
  /// use now, and the command that chooses each, then the step that finishes
  /// [meeting], for git's name of the file ([gitPath]).
  String reportIn(
    String talk,
    String path,
    GitMeeting meeting, {
    required StudioRows rows,
    String? gitPath,
  }) {
    final out = StringBuffer()
      ..writeln("Choose a version for each item in $path.")
      ..writeln(
        "Studio kept the changes it could combine. The "
        "`${StudioTable.conflicts.name}` table holds the versions below.",
      )
      ..writeln("ours = ${meeting.ours}")
      ..writeln("theirs = ${meeting.theirs}")
      ..writeln();
    for (final (conflict, commands) in this) {
      final isHeld = conflict.isHeldIn(rows);
      final keepsNow = commands.keepOurs == commands.keepNow;
      void use(String version, Object? side, String? command) {
        final unfit = conflict.unfitIn(rows, side);
        out
          ..writeln("  Use $version")
          ..writeln(switch (command) {
            final command? => "    $command",
            _ when unfit != null => "    This version is unavailable. $unfit",
            _ => "    Choose this version in Studio.",
          });
      }

      out
        ..writeln(conflict.label)
        ..writeln("  base   ${conflict.show(conflict.base)}")
        ..writeln(
          "  ours   ${conflict.show(conflict.ours)}"
          "${isHeld ? "   (current version)" : ""}",
        )
        ..writeln("  theirs ${conflict.show(conflict.theirs)}");
      for (final side in conflict.more) {
        out.writeln("  other  ${conflict.show(side)}");
      }
      if (!isHeld) {
        out.writeln(
          "  now    ${conflict.show(conflict.heldIn(rows))}   "
          "(current version)",
        );
      }
      use("theirs", conflict.theirs, commands.takeTheirs);
      if (commands.replaceFile case final replace?) {
        out
          ..writeln("  Replace the entire file with theirs")
          ..writeln("    $replace");
      }
      if (!keepsNow) use("ours", conflict.ours, commands.keepOurs);
      for (final (index, side) in conflict.more.indexed) {
        use(conflict.show(side), side, commands.takeMore[index]);
      }
      if (!isHeld || keepsNow) {
        out
          ..writeln("  Keep current version")
          ..writeln("    ${commands.keepNow}");
      }
      out.writeln();
    }
    out
      ..writeln(
        "Choose in Studio or run the command for the version you want. "
        "`${_presentor(["check", talk])}` fails while choices remain.",
      )
      ..writeln("Review the file before you finish the Git operation.")
      ..writeln(
        "${shellCommand(["git", "add", gitPath ?? path])} && "
        "${meeting.next.join(" ")}",
      );
    return out.toString();
  }
}
