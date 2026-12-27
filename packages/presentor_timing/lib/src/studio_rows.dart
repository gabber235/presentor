import "package:collection/collection.dart";
import "package:meta/meta.dart";
import "package:presentor_timing/src/overrides.dart";
import "package:presentor_timing/src/studio_change.dart";
import "package:presentor_timing/src/studio_clip.dart";
import "package:presentor_timing/src/studio_layer.dart";
import "package:presentor_timing/src/studio_note.dart";
import "package:presentor_timing/src/studio_setting.dart";
import "package:presentor_timing/src/studio_sound.dart";
import "package:presentor_timing/src/studio_table.dart";

/// The rows of a talk's studio file by table, as the file stores them:
/// what a [StudioChange] is written onto ([apply]).
///
/// Writing a change has one meaning, this pure function, which the store
/// of a studio file writes in its transaction and the launcher's studio
/// plays on the rows the file gave it to show an edit before the file
/// gives its rows back, so the studio never shows an edit or an undo the
/// file then skips.
@immutable
class StudioRows {
  /// The rows of each table, by its name ([StudioTable.name]), as the file
  /// stores them; a table without rows may be left out.
  StudioRows(Map<String, List<Map<String, Object?>>> tables)
    : _tables = {
        for (final MapEntry(:key, :value) in tables.entries)
          key: List.unmodifiable(value),
      };

  /// The rows a file that holds [layer] stores, such as the layer a build
  /// carries: every setting and clip of it, with the sounds the clips play.
  factory StudioRows.of(StudioLayer layer) =>
      empty.apply(StudioLayer.none.changeTo(layer)).rows;

  /// The rows of a file without rows, such as one that is not there yet.
  static final empty = StudioRows(const {});

  final Map<String, List<Map<String, Object?>>> _tables;

  static const _keys = ListEquality<Object?>();

  static const _equality = DeepCollectionEquality();

  @override
  bool operator ==(Object other) =>
      other is StudioRows &&
      _equality.equals(
        {
          for (final MapEntry(:key, :value) in other._tables.entries)
            if (value.isNotEmpty) key: value,
        },
        {
          for (final MapEntry(:key, :value) in _tables.entries)
            if (value.isNotEmpty) key: value,
        },
      );

  @override
  int get hashCode => _equality.hash({
    for (final MapEntry(:key, :value) in _tables.entries)
      if (value.isNotEmpty) key: value,
  });

  /// Every row of [table].
  List<Map<String, Object?>> rowsOf(StudioTable table) =>
      _tables[table.name] ?? const [];

  /// The rows of [table] whose key starts with [key].
  List<Map<String, Object?>> under(StudioTable table, List<Object?> key) => [
    for (final row in rowsOf(table))
      if (_keys.equals(table.keyOf(row).take(key.length).toList(), key)) row,
  ];

  /// Whether [table] holds the row of [key], one that reads or not.
  bool holds(StudioTable table, List<Object?> key) =>
      under(table, key).isNotEmpty;

  /// The row of [key] in [table] as a deck reads it, or null when there is
  /// none or it does not read.
  Map<String, Object?>? held(StudioTable table, List<Object?> key) =>
      switch (under(table, key)) {
        [final row] => readable(table, row),
        _ => null,
      };

  /// [row] of [table] as a deck reads it, or null when it does not read,
  /// such as a clip whose sound is gone or whose cut lies past its sound's
  /// end ([unreadable]).
  Map<String, Object?>? readable(StudioTable table, Map<String, Object?> row) =>
      _read(table, row).row;

  /// Why [row] of [table] does not read, or null when it reads
  /// ([readable]).
  String? unreadable(StudioTable table, Map<String, Object?> row) =>
      _read(table, row).why;

  ({Map<String, Object?>? row, String? why}) _read(
    StudioTable table,
    Map<String, Object?> row,
  ) {
    try {
      if (table.name == StudioTable.sounds.name) {
        return (row: StudioSound.ofRow(row).toRow(), why: null);
      }
      if (table.name == StudioTable.clips.name) {
        final sound = switch (row[ClipField.sound.columnName]) {
          final String hash => this.sound(hash),
          _ => null,
        };
        return (
          row: StudioClip.ofRow(row, {?sound?.hash: ?sound}).toRow(),
          why: null,
        );
      }
      if (table.name == StudioTable.notes.name) {
        return (row: StudioNote.ofRow(row).toRow(), why: null);
      }
      return (row: table.rowOf(table.valuesOf(row)), why: null);
    } on FormatException catch (error) {
      return (row: null, why: error.message);
    }
  }

  /// Every row of the settings, the sounds, the clips and the notes that
  /// does not read, in that order, with why ([unreadable]).
  late final List<({StudioTable table, Map<String, Object?> row, String why})>
  unread = [
    for (final table in <StudioTable>[
      StudioTable.settings,
      StudioTable.sounds,
      StudioTable.clips,
      StudioTable.notes,
    ])
      for (final row in rowsOf(table))
        if (unreadable(table, row) case final why?)
          (table: table, row: row, why: why),
  ];

  /// Every sound that reads, by hash.
  late final Map<String, StudioSound> sounds = {
    for (final row in rowsOf(StudioTable.sounds))
      if (readable(StudioTable.sounds, row) case final row?)
        "${row[SoundField.hash.columnName]}": StudioSound.ofRow(row),
  };

  /// The sound of [hash], or null when there is none that reads.
  StudioSound? sound(String hash) {
    final row = held(StudioTable.sounds, [hash]);
    return row == null ? null : StudioSound.ofRow(row);
  }

  /// Whether a row of another table, one that reads or not, names the row
  /// of [key] in [table] ([StudioColumn.referencesIn]), such as a clip that
  /// plays a sound of its talk.
  bool referenced(StudioTable table, List<Object?> key) => [
    for (final other in {...StudioTable.all, ...StudioTable.library})
      for (final column in other.columns)
        for (final row in rowsOf(other))
          if (column.referencesIn(row) == table.name) row[column.columnName],
  ].contains(key.first);

  /// What the rows hold as a deck plays it: every setting and clip that
  /// reads, the clips by id.
  late final StudioLayer layer = _readLayer();

  StudioLayer _readLayer() {
    final settings = <StudioCell, Object>{};
    for (final row in rowsOf(StudioTable.settings)) {
      if (readable(StudioTable.settings, row) == null) continue;
      final values = StudioTable.settings.valuesOf(row);
      final setting = StudioSetting.named("${values[SettingField.setting]}");
      if (setting == null) continue;
      settings[setting.on("${values[SettingField.key]}")] =
          values[SettingField.value]!;
    }
    final clips = [
      for (final row in rowsOf(StudioTable.clips))
        if (readable(StudioTable.clips, row) != null)
          StudioClip.ofRow(row, sounds),
    ]..sort((a, b) => a.id.compareTo(b.id));
    return StudioLayer(Overrides(settings), clips);
  }

  /// Writes [change] onto these rows, as a studio file writes it: what the
  /// rows hold after, the writes that make them ([RowWrite]), the change
  /// that undoes what it wrote, what it skipped, and how many rows it put
  /// or removed.
  ///
  /// An edit that expects what is held ([RowEdit.were]) is skipped where
  /// something else is held. A patch ([RowEdit.patch]) is written onto the
  /// row held, and skipped where none is held or the row it makes does not
  /// read, such as a cut past the end of a sound another process set. A
  /// removal of a row another row names, such as a sound a clip plays, is
  /// skipped. A row that names a row of another table, such as a clip its
  /// sound, brings that row from [StudioChange.brings] where none is held.
  ///
  /// Throws a [FormatException] for a setting its key cannot hold
  /// ([StudioSetting.check]) or a value it cannot hold, and for a whole row
  /// that names a row that is neither held nor brought, such as a clip of
  /// a sound the file does not hold.
  StudioApplied apply(StudioChange change) {
    final tables = {
      for (final MapEntry(:key, :value) in _tables.entries) key: [...value],
    };
    var rows = this;
    final writes = <RowWrite>[];
    final undo = <RowEdit>[];
    final skipped = <RowEdit>[];
    final written = <RowEdit>[];
    final undoSounds = <String, StudioSound>{};
    var count = 0;

    void put(StudioTable table, Map<String, Object?> row, Set<String>? only) {
      final list = tables[table.name] ??= [];
      final key = table.keyOf(row);
      final at = list.indexWhere(
        (held) => _keys.equals(table.keyOf(held), key),
      );
      if (at < 0) {
        list.add(row);
      } else {
        list[at] = row;
      }
      writes.add(RowPut(table, row, columns: only));
      rows = StudioRows(tables);
    }

    int remove(StudioTable table, List<Object?> key) {
      final list = tables[table.name] ?? [];
      final before = list.length;
      list.removeWhere(
        (held) =>
            _keys.equals(table.keyOf(held).take(key.length).toList(), key),
      );
      writes.add(RowRemoval(table, key));
      rows = StudioRows(tables);
      return before - list.length;
    }

    void remember(StudioTable table, Map<String, Object?>? row) {
      if (row == null || table.name != StudioTable.clips.name) return;
      if (rows.sound("${row[ClipField.sound.columnName]}") case final sound?) {
        undoSounds[sound.hash] = sound;
      }
    }

    final brings = change.brings;
    for (final edit in change.edits) {
      final table = edit.table;
      if (!edit.isRow) {
        for (final held in rows.under(table, edit.key)) {
          final key = table.keyOf(held);
          if (written.any((done) => done.writes(table, key))) continue;
          final readable = rows.readable(table, held);
          if (readable == null) continue;
          remember(table, readable);
          undo.add(RowEdit(table, key, readable, were: (row: null)));
        }
        count += remove(table, edit.key);
        written.add(edit);
        continue;
      }
      final held = rows.held(table, edit.key);
      if (!edit.expects(held)) {
        skipped.add(edit);
        continue;
      }
      final next = switch (edit.row) {
        null => null,
        final row when edit.patch => held == null ? null : {...held, ...row},
        final row => row,
      };
      if (edit.patch && next == null) {
        skipped.add(edit);
        continue;
      }
      if (next != null) {
        _check(table, next);
        if (!rows._names(table, next, brings)) {
          if (edit.patch) {
            skipped.add(edit);
            continue;
          }
          throw FormatException(rows._missing(table, next));
        }
        if (edit.patch &&
            rows._bringing(table, next, brings).readable(table, next) == null) {
          skipped.add(edit);
          continue;
        }
      }
      final columns = edit.patch ? edit.row!.keys.toSet() : null;
      if (next != null && RowEdit.same(next, held)) {
        writes.add(RowResolve(table, edit.key, columns: columns));
        continue;
      }
      if (next == null) {
        if (rows.referenced(table, edit.key)) {
          skipped.add(edit);
          continue;
        }
        final removed = remove(table, edit.key);
        count += removed;
        if (held == null || removed == 0) continue;
      } else {
        for (final sound in rows._brought(table, next, brings)) {
          put(StudioTable.sounds, sound.toRow(), null);
        }
        put(table, next, columns);
        count++;
      }
      remember(table, held);
      undo.add(switch ((held, next)) {
        (null, _) => RowEdit(table, edit.key, null, were: (row: next)),
        (final held?, null) => RowEdit(
          table,
          edit.key,
          held,
          were: (row: null),
        ),
        (final held?, final next?) when edit.patch => RowEdit.patch(
          table,
          edit.key,
          {for (final column in columns!) column: held[column]},
          were: (row: {for (final column in columns) column: next[column]}),
        ),
        (final held?, final next?) => RowEdit(
          table,
          edit.key,
          held,
          were: (row: next),
        ),
      });
      written.add(edit);
    }
    return (
      rows: rows,
      writes: writes,
      undo: StudioChange(undo, brings: undoSounds),
      skipped: StudioChange(skipped, brings: brings),
      count: count,
    );
  }

  /// Throws a [FormatException] for a setting [row] of the settings table
  /// that its key cannot hold, or whose value does not read.
  static void _check(StudioTable table, Map<String, Object?> row) {
    if (table.name != StudioTable.settings.name) return;
    final values = StudioTable.settings.valuesOf(row);
    final key = "${values[SettingField.key]}";
    final setting = StudioSetting.named("${values[SettingField.setting]}");
    if (setting == null) return;
    setting.check(key);
    final value = values[SettingField.value];
    if (value != null && setting.value.plays(value)) return;
    throw FormatException(
      "$value is no ${setting.value.name} for the ${setting.name} of $key",
    );
  }

  /// Whether every row [row] of [table] names in another table is held or
  /// in [brings].
  bool _names(
    StudioTable table,
    Map<String, Object?> row,
    Map<String, StudioSound> brings,
  ) => _missingOf(table, row, brings) == null;

  /// What [row] of [table] names that is neither held nor in [brings], as
  /// [_missingOf] says it.
  String _missing(StudioTable table, Map<String, Object?> row) =>
      _missingOf(table, row, const {})!;

  String? _missingOf(
    StudioTable table,
    Map<String, Object?> row,
    Map<String, StudioSound> brings,
  ) {
    for (final column in table.columns) {
      final target = switch (column.referencesIn(row)) {
        final name? => StudioTable.called(name),
        null => null,
      };
      final named = row[column.columnName];
      if (target == null || named == null || holds(target, [named])) continue;
      if (target.name == StudioTable.sounds.name && brings.containsKey(named)) {
        continue;
      }
      return "The ${table.name} row ${table.keyOf(row).join(" ")} names the "
          "${column.word} $named, which the ${target.name} table does not hold";
    }
    return null;
  }

  /// The sounds of [brings] that [row] of [table] names and these rows do
  /// not hold.
  List<StudioSound> _brought(
    StudioTable table,
    Map<String, Object?> row,
    Map<String, StudioSound> brings,
  ) => [
    for (final column in table.columns)
      if (column.referencesIn(row) == StudioTable.sounds.name)
        if (brings["${row[column.columnName]}"] case final sound?)
          if (!holds(StudioTable.sounds, [sound.hash])) sound,
  ];

  /// These rows with the sounds [row] of [table] brings from [brings].
  StudioRows _bringing(
    StudioTable table,
    Map<String, Object?> row,
    Map<String, StudioSound> brings,
  ) {
    final brought = _brought(table, row, brings);
    if (brought.isEmpty) return this;
    return StudioRows({
      ..._tables,
      StudioTable.sounds.name: [
        ...rowsOf(StudioTable.sounds),
        for (final sound in brought) sound.toRow(),
      ],
    });
  }
}

/// What [StudioRows.apply] did: the [rows] after it, the [writes] that make
/// them from the rows before, the change that [undo]es what it wrote, what
/// it [skipped], and how many rows it put or removed ([count]).
typedef StudioApplied = ({
  StudioRows rows,
  List<RowWrite> writes,
  StudioChange undo,
  StudioChange skipped,
  int count,
});

/// One write of the rows of a studio file that [StudioRows.apply] worked
/// out, in order: what a store writes in its transaction.
@immutable
sealed class RowWrite {
  const RowWrite(this.table);

  /// The table it writes.
  final StudioTable table;
}

/// Puts [row] whole in place of the row of its key, and resolves the
/// conflicts a merge left on it: on the whole row, and on [columns], or on
/// any column without them.
final class RowPut extends RowWrite {
  /// Puts [row] into [table].
  const RowPut(super.table, this.row, {this.columns});

  /// The row, by column as the file stores it.
  final Map<String, Object?> row;

  /// The columns whose conflicts it resolves, or null for every one.
  final Set<String>? columns;
}

/// Removes every row whose key starts with [key], and every conflict on
/// them.
final class RowRemoval extends RowWrite {
  /// Removes the rows under [key] from [table].
  const RowRemoval(super.table, this.key);

  /// The key, or the start of the keys, of the rows it removes.
  final List<Object?> key;
}

/// Changes no row, and resolves the conflicts a merge left on the row of
/// [key]: on the whole row, and on [columns], or on any column without
/// them. What an edit of the value the file already holds does.
final class RowResolve extends RowWrite {
  /// Resolves the conflicts on the row of [key] in [table].
  const RowResolve(super.table, this.key, {this.columns});

  /// The row's key.
  final List<Object?> key;

  /// The columns whose conflicts it resolves, or null for every one.
  final Set<String>? columns;
}
