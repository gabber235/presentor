import "package:presentor_cli/src/studio/studio_change.dart";
import "package:presentor_cli/src/studio/studio_keys.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";

/// One cell `presentor studio set` writes: a key, the setting it names
/// and the value as written, such as `6s`.
typedef StudioAssignment = ({String key, StudioSetting setting, String text});

/// The cells [words] name, as `presentor studio set` takes them after the
/// talk: a key, then one or more `<setting>=<value>` for it, then the next
/// key, such as `Launch/intro hold=6s Launch/intro/rise length=1.4s`.
///
/// Throws a [FormatException] saying what is wrong: no words, a setting
/// before any key, a key without a setting, or a setting no one knows.
List<StudioAssignment> parseStudioSet(List<String> words) {
  final cells = <StudioAssignment>[];
  String? key;
  var named = true;
  for (final word in words) {
    final assignment = _assignment.firstMatch(word);
    if (assignment == null) {
      if (!named) throw _unnamed(key!);
      key = word;
      named = false;
      continue;
    }
    final name = assignment[1]!;
    final setting =
        StudioSetting.named(name) ??
        (throw FormatException(
          'No setting is called "$name"; the settings are '
          "${StudioSetting.values.map((setting) => setting.name).join(", ")}",
        ));
    if (key == null) {
      throw FormatException(
        'The setting "$word" comes before any key; name the key first, such '
        "as <key> $word",
      );
    }
    cells.add((key: key, setting: setting, text: assignment[2]!));
    named = true;
  }
  if (key == null) {
    throw const FormatException("Name at least one key and its setting");
  }
  if (!named) throw _unnamed(key);
  return cells;
}

final _assignment = RegExp(r"^([A-Za-z]\w*)=(.*)$");

FormatException _unnamed(String key) => FormatException(
  'Name the setting of "$key", such as $key hold=6s; the settings are '
  "${StudioSetting.values.map((setting) => setting.name).join(", ")}",
);

/// The cells [words] name, as `presentor studio unset` takes them after
/// the talk: a key alone for every setting of it, or `<key>:<setting>` for
/// one, such as `Launch/intro:hold`.
List<(String, StudioSetting?)> parseStudioUnset(List<String> words) => [
  for (final word in words)
    switch (word.lastIndexOf(":")) {
      final at when at > 0 => switch (StudioSetting.named(
        word.substring(at + 1),
      )) {
        final setting? => (word.substring(0, at), setting),
        null => (word, null),
      },
      _ => (word, null),
    },
];

/// What a studio file itself says there is to set.
extension NamedCells on StudioRows {
  /// Whether [cell] needs no play to know of it: a merge left versions of it to
  /// choose from, or it is a setting the talk defines that has a value.
  bool names(StudioCell cell) =>
      conflicts.any(
        (conflict) =>
            conflict.table == StudioTable.settings.name &&
            conflict.key.first == cell.key &&
            conflict.key.last == cell.setting.name,
      ) ||
      cell.setting == StudioSetting.knob &&
          holds(StudioTable.settings, [cell.key, cell.setting.name]);
}

/// Writes [cells] into the studio file [db] in one transaction, after
/// checking that the play reaches each key with a kind that takes its
/// setting ([StudioKeys.check]), unless the file names it itself
/// ([NamedCells]), and reading each value. Writing a cell
/// settles its conflict from a merge, and says so ([SaySettled]). Makes the file when the talk has
/// none yet, and brings an older one up to date. Returns what it wrote, in
/// the order given.
///
/// Throws a [FormatException], and writes nothing, for a key no play
/// reaches, a setting its kind does not take, or a value that does not
/// read as one.
Map<StudioCell, Object> studioSet(
  String db,
  StudioKeys keys,
  List<StudioAssignment> cells,
) {
  final values = <StudioCell, Object>{};
  final rows = StudioStore.read(db, (store) => store.rows);
  for (final (:key, :setting, :text) in cells) {
    if (!rows.names(setting.on(key))) keys.check(key, setting);
    values[setting.on(key)] = setting.value.parse(text);
  }
  final store = StudioStore.create(db);
  try {
    store
        .update(
          (held) => StudioChange([
            for (final MapEntry(key: cell, :value) in values.entries)
              RowEdit.cell(cell, value),
          ]).settlingIn(held.rows),
        )
        .saySettled();
  } finally {
    store.close();
  }
  return values;
}

/// Removes [cells] from the studio file [db], each a key with one setting
/// or with null every setting of the key (also those this Presentor does
/// not know), and settles their conflicts and says so ([SaySettled]), in one
/// change ([StudioStore.apply]), after bringing an older file up to date; returns
/// how many settings it removed. A talk without a studio file has none to
/// remove.
int studioUnset(String db, List<(String, StudioSetting?)> cells) {
  if (!StudioStore.exists(db)) return 0;
  final store = StudioStore.create(db);
  try {
    final applied = store.update(
      (held) => StudioChange([
        for (final (key, setting) in cells)
          if (setting != null) RowEdit.cell(setting.on(key), null),
        for (final (key, setting) in cells)
          if (setting == null) RowEdit.unset(key),
      ]).settlingIn(held.rows),
    )..saySettled();
    return applied.count;
  } finally {
    store.close();
  }
}
