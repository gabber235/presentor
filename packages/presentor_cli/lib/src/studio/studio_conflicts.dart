import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/run_tool.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";

/// The commands that resolve a [StudioConflict]: one takes their side, one
/// keeps ours, and one takes each version a later merge added, or null for one
/// that only the Studio window takes. Each, run as printed, resolves it.
typedef ConflictCommands = ({
  String takeTheirs,
  String keepOurs,
  List<String?> takeMore,
});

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
  /// A pick's sound only a pin sets, so a conflict on the sound of a pick
  /// row, or on a whole pick row, takes their side with `presentor studio
  /// pin`, or `unpin` where theirs leaves it to the library, after a `clip
  /// put` of the rest of their row for a whole row; it keeps ours, which
  /// the file holds, with `presentor studio resolve`.
  ///
  /// A conflict on a value no command writes, such as a setting of a newer
  /// Presentor, keeps ours with `presentor studio resolve` or takes their
  /// whole file with `git checkout --theirs`. Every word is quoted for a
  /// POSIX shell ([shellCommand]).
  ConflictCommands commandsIn(String talk, String path) {
    final pick = _isPick(path);
    String? take(Object? side) =>
        (pick ? _pin(talk, side) : null) ??
        switch (_words(talk, side)) {
          final words? => _presentor(words),
          null => null,
        };
    final whole = shellCommand(["git", "checkout", "--theirs", "--", path]);
    final keep = _words(talk, ours);
    final takesTheirs = take(theirs);
    return (
      takeTheirs: takesTheirs ?? whole,
      keepOurs: pick || keep == null || takesTheirs == null
          ? _resolve(talk)
          : _presentor(keep),
      takeMore: [for (final side in more) take(side)],
    );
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

  String _resolve(String talk) =>
      _presentor(["resolve", talk, table, jsonEncode(key), ?column]);

  /// Whether this conflict is on the sound of a pick row or on a whole
  /// pick row: for a whole row its sides say the track, for a value the
  /// row the studio file at [path] holds does.
  bool _isPick(String path) {
    if (table != StudioTable.clips.name) return false;
    final track = ClipField.track.columnName;
    if (column == null) {
      return versions.any(
        (side) => side is Map<String, Object?> && side[track] == "pick",
      );
    }
    if (column != ClipField.sound.columnName) return false;
    if (!File(path).existsSync()) return false;
    return StudioStore.read(
      path,
      (store) => store.clips.any(
        (clip) => clip.id == "${key.first}" && clip.track == ClipTrack.pick,
      ),
    );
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
        "takeTheirs": commands.takeTheirs,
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
  /// which holds [rows], met by [meeting]: what ours and theirs are, per
  /// conflict what it is on, the base, our and their values, what was written
  /// over ours since, and the one command that takes their side or keeps ours,
  /// then the step that finishes [meeting].
  String reportIn(
    String talk,
    String path,
    GitMeeting meeting, {
    required StudioRows rows,
  }) {
    final out = StringBuffer()
      ..writeln(
        "CONFLICT in $path: both sides of the ${meeting.word} changed these "
        "differently.",
      )
      ..writeln(
        "The merge kept ours (${meeting.ours}) with every clean change from "
        "theirs (${meeting.theirs}), and these conflicts in its "
        "${StudioTable.conflicts.name} table.",
      )
      ..writeln();
    for (final conflict in this) {
      final commands = conflict.commandsIn(talk, path);
      final now = conflict.show(conflict.heldIn(rows));
      final ours = conflict.show(conflict.ours);
      final changed = now != ours;
      out
        ..writeln(conflict.label)
        ..writeln("  base   ${conflict.show(conflict.base)}")
        ..writeln("  ours   $ours${changed ? "" : "   (kept now)"}")
        ..writeln("  theirs ${conflict.show(conflict.theirs)}");
      for (final side in conflict.more) {
        out.writeln("  other  ${conflict.show(side)}   (of another merge)");
      }
      if (changed) out.writeln("  now    $now   (changed since the merge)");
      out
        ..writeln("  take theirs: ${commands.takeTheirs}")
        ..writeln("  keep ours:   ${commands.keepOurs}");
      for (final (index, take) in commands.takeMore.indexed) {
        out.writeln(
          "  take ${conflict.show(conflict.more[index])}: "
          "${take ?? "choose it in the Studio window"}",
        );
      }
      if (changed) out.writeln("  keep now:    ${conflict._resolve(talk)}");
      out.writeln();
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
