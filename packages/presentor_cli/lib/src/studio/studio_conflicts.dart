import "dart:convert";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/studio/studio_git.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";

/// The two commands that resolve a [StudioConflict]: one takes their side,
/// one keeps ours. Each, run as printed, resolves it.
typedef ConflictCommands = ({String takeTheirs, String keepOurs});

/// The commands that resolve [conflict] in the studio file at [path] of
/// [talk], from the table it is on, which owns them:
///
/// - a setting: `presentor studio set` with the key and `setting=value`,
///   or `unset` with `key:setting`, which name the cell, so they touch no
///   other setting of the key;
/// - a clip: `clip set` for one of its values, `clip put` with every value
///   for a whole clip, after taking that side's audio file from git (the
///   other side may have removed it with the clip), or `clip rm` for a
///   side without it;
/// - a sound: `presentor studio sound` with the side, which takes that
///   side's audio file from git and measures it again;
/// - anything else, such as a schema: `presentor studio resolve`, which
///   keeps ours, or `git checkout --theirs`, which takes their whole file.
///
/// Every word is quoted for a POSIX shell ([shellCommand]).
ConflictCommands studioConflictCommands(
  String talk,
  String path,
  StudioConflict conflict,
) =>
    switch (conflict.table) {
      StudioStore.settingsTable => _settingCommands(talk, conflict),
      StudioStore.clipsTable => _clipCommands(talk, path, conflict),
      StudioStore.soundsTable => _soundCommands(talk, conflict),
      _ => null,
    } ??
    _otherCommands(talk, path, conflict);

String _presentor(List<String> words) =>
    shellCommand(["presentor", "studio", ...words]);

ConflictCommands? _settingCommands(String talk, StudioConflict conflict) {
  final cell = conflict.setting;
  final setting = cell == null ? null : StudioSetting.named(cell.setting);
  if (cell == null || setting == null) return null;
  String command(Object? stored) => switch (setting.value.load(stored)) {
    null => _presentor(["unset", talk, "${cell.key}:${setting.name}"]),
    final value => _presentor([
      "set",
      talk,
      cell.key,
      "${setting.name}=${setting.value.show(value)}",
    ]),
  };
  return (
    takeTheirs: command(conflict.theirs),
    keepOurs: command(conflict.ours),
  );
}

ConflictCommands? _clipCommands(
  String talk,
  String path,
  StudioConflict conflict,
) {
  if (conflict.key case [final String id]) {
    final column = conflict.column;
    String? command(Object? side, String commit) {
      if (column != null) {
        final field = ClipField.ofColumn(column);
        final shown = field?.showStored(side);
        if (field == null || shown == null) return null;
        return _presentor(["clip", "set", talk, id, "${field.word}=$shown"]);
      }
      if (side == null) return _presentor(["clip", "rm", talk, id]);
      if (side is! Map<String, Object?>) return null;
      final words = ClipField.wordsOf(side);
      if (words == null) return null;
      final put = _presentor(["clip", "put", talk, id, ...words]);
      if (side[ClipField.sound.column] case final String sound) {
        final audio = p.posix.join(p.posix.dirname(path), sound);
        return "${shellCommand(["git", "checkout", commit, "--", audio])} "
            "&& $put";
      }
      return put;
    }

    final (takeTheirs, keepOurs) = (
      command(conflict.theirs, "MERGE_HEAD"),
      command(conflict.ours, "HEAD"),
    );
    if (takeTheirs == null || keepOurs == null) return null;
    return (takeTheirs: takeTheirs, keepOurs: keepOurs);
  }
  return null;
}

ConflictCommands? _soundCommands(String talk, StudioConflict conflict) {
  if (conflict.key case [final String file]) {
    return (
      takeTheirs: _presentor(["sound", talk, file, "--theirs"]),
      keepOurs: _presentor(["sound", talk, file, "--ours"]),
    );
  }
  return null;
}

ConflictCommands _otherCommands(
  String talk,
  String path,
  StudioConflict conflict,
) => (
  takeTheirs: shellCommand(["git", "checkout", "--theirs", "--", path]),
  keepOurs: _presentor([
    "resolve",
    talk,
    conflict.table,
    jsonEncode(conflict.key),
    ?conflict.column,
  ]),
);

/// [conflict] as people read it: what it is on, such as `S/1  hold` or
/// `clips tick gain_db`.
String conflictLabel(StudioConflict conflict) => switch (conflict) {
  StudioConflict(setting: (:final key, :final setting)) => "$key  $setting",
  StudioConflict(shape: ConflictShape.schema) => "${conflict.table}  schema",
  StudioConflict(:final table, :final key, :final column) =>
    "$table ${key.join(" ")}${column == null ? "" : "  $column"}",
};

/// A value of a side of [conflict] as people read it: a setting's value as
/// it is written, a clip's value or row as `clip set` writes it, or what
/// the file stores; `(none)` where the side has none.
String conflictValue(StudioConflict conflict, Object? side) {
  if (side == null) return StudioConflict.absent;
  if (conflict.setting case (key: _, :final setting)) {
    final kind = StudioSetting.named(setting)?.value;
    if (kind?.load(side) case final value?) return kind!.show(value);
  }
  if (conflict.table == StudioStore.clipsTable) {
    if (conflict.column case final column?) {
      if (ClipField.ofColumn(column)?.showStored(side) case final shown?) {
        return shown;
      }
    }
    if (side is Map<String, Object?>) {
      if (ClipField.wordsOf(side) case final words?) return words.join(" ");
    }
  }
  return switch (side) {
    final Map<String, Object?> row => [
      for (final MapEntry(:key, :value) in row.entries) "$key=$value",
    ].join(" "),
    _ => "$side",
  };
}

/// The report of [conflicts] in the studio file at [path] of [talk]: per
/// conflict what it is on, the base, our and their values, and the one
/// command that takes their side or keeps ours.
String studioConflictReport(
  String talk,
  String path,
  List<StudioConflict> conflicts,
) {
  final out = StringBuffer()
    ..writeln("CONFLICT in $path: both sides changed these differently.")
    ..writeln(
      "The file holds your side (ours), every clean change from theirs, and "
      "these conflicts in its ${StudioStore.conflictsTable} table.",
    )
    ..writeln();
  for (final conflict in conflicts) {
    final commands = studioConflictCommands(talk, path, conflict);
    out
      ..writeln(conflictLabel(conflict))
      ..writeln("  base   ${conflictValue(conflict, conflict.base)}")
      ..writeln(
        "  ours   ${conflictValue(conflict, conflict.ours)}   (kept now)",
      )
      ..writeln("  theirs ${conflictValue(conflict, conflict.theirs)}")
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

/// [conflict] and its [commands] as JSON, for `presentor studio show
/// --json`.
Map<String, Object?> conflictJson(
  StudioConflict conflict,
  ConflictCommands commands,
) => {
  ...conflict.toJson(),
  "takeTheirs": commands.takeTheirs,
  "keepOurs": commands.keepOurs,
};
