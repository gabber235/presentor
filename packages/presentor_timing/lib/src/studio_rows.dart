import "dart:collection";

import "package:collection/collection.dart";
import "package:meta/meta.dart";
import "package:presentor_timing/src/overrides.dart";
import "package:presentor_timing/src/studio_change.dart";
import "package:presentor_timing/src/studio_clip.dart";
import "package:presentor_timing/src/studio_conflict.dart";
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
    : this._({
        for (final MapEntry(key: name, value: rows) in tables.entries)
          name: _byKey(_tableOf(name), rows),
      });

  StudioRows._(this._tables);

  /// The rows a file that holds [layer] stores, such as the layer a build
  /// carries: every setting and clip of it, with the sounds the clips play.
  factory StudioRows.of(StudioLayer layer) =>
      empty.apply(StudioLayer.none.changeTo(layer)).rows;

  /// The rows of a file without rows, such as one that is not there yet.
  static final empty = StudioRows(const {});

  /// The rows of each table by their key, in their order.
  final Map<String, Map<List<Object?>, Map<String, Object?>>> _tables;

  static const _keys = ListEquality<Object?>();

  static StudioTable _tableOf(String name) => {
    ...StudioTable.all,
    ...StudioTable.library,
  }.firstWhere((table) => table.name == name);

  static Map<List<Object?>, Map<String, Object?>> _byKey(
    StudioTable table,
    Iterable<Map<String, Object?>> rows,
  ) =>
      LinkedHashMap(equals: _keys.equals, hashCode: _keys.hash)
        ..addAll({for (final row in rows) table.keyOf(row): row});

  static const _equality = DeepCollectionEquality();

  @override
  bool operator ==(Object other) =>
      other is StudioRows && _equality.equals(other._filled, _filled);

  @override
  int get hashCode => _equality.hash(_filled);

  Map<String, List<Map<String, Object?>>> get _filled => {
    for (final MapEntry(:key, :value) in _tables.entries)
      if (value.isNotEmpty) key: [...value.values],
  };

  /// Every row of [table].
  List<Map<String, Object?>> rowsOf(StudioTable table) => [
    ...?_tables[table.name]?.values,
  ];

  /// The rows of [table] whose key starts with [key].
  List<Map<String, Object?>> under(StudioTable table, List<Object?> key) {
    final rows = _tables[table.name];
    if (rows == null) return const [];
    if (key.length == table.keys.length) return [?rows[key]];
    return [
      for (final MapEntry(key: held, value: row) in rows.entries)
        if (_startsWith(held, key)) row,
    ];
  }

  static bool _startsWith(List<Object?> key, List<Object?> start) =>
      _keys.equals(key.take(start.length).toList(), start);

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
      if (table.name == StudioTable.conflicts.name) {
        return (row: StudioConflict.ofRow(row).toRow(), why: null);
      }
      return (row: table.rowOf(table.valuesOf(row)), why: null);
    } on FormatException catch (error) {
      return (row: null, why: error.message);
    }
  }

  /// Every row of the settings, the sounds, the clips, the notes and the
  /// conflicts that does not read, in that order, with why ([unreadable]).
  late final List<({StudioTable table, Map<String, Object?> row, String why})>
  unread = [
    for (final table in <StudioTable>[
      StudioTable.settings,
      StudioTable.sounds,
      StudioTable.clips,
      StudioTable.notes,
      StudioTable.conflicts,
    ])
      for (final row in rowsOf(table))
        if (unreadable(table, row) case final why?)
          (table: table, row: row, why: why),
  ];

  /// What a git merge could not merge and nobody settled yet, that reads.
  late final List<StudioConflict> conflicts = _readConflicts();

  List<StudioConflict> _readConflicts() => [
    for (final row in rowsOf(StudioTable.conflicts))
      if (readable(StudioTable.conflicts, row) case final row?)
        StudioConflict.ofRow(row),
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

  /// Whether a row of another table, one that reads or not, or a version of
  /// one that is still open to choose names the row of [key] in [table]
  /// ([named]).
  bool referenced(StudioTable table, List<Object?> key) =>
      named(table).contains(key.first);

  /// The key of every row of [table] something names
  /// ([StudioColumn.referencesIn]), such as the sounds of the clips, of the
  /// notes that keep one ([StudioNote.keeps]) and of every version of either
  /// that is still open to choose ([StudioConflict.versions]).
  Set<Object?> named(StudioTable table) => {
    for (final other in {...StudioTable.all, ...StudioTable.library})
      for (final row in [...rowsOf(other), ..._openRowsOf(other)]) ...{
        for (final column in other.columns)
          if (column.referencesIn(row) == table.name) ?row[column.columnName],
        if (table.name == StudioTable.sounds.name &&
            other.name == StudioTable.notes.name)
          ..._keptBy(row),
      },
  };

  /// The rows of [table] as each version still open would have them.
  Iterable<Map<String, Object?>> _openRowsOf(StudioTable table) sync* {
    for (final conflict in _readConflicts()) {
      if (conflict.table != table.name) continue;
      final column = conflict.column;
      final held = under(table, conflict.key).firstOrNull;
      for (final version in conflict.versions) {
        if (column != null) yield {...?held, column: version};
        if (version is Map<String, Object?>) yield version;
      }
    }
  }

  static Set<String> _keptBy(Map<String, Object?> note) {
    try {
      return StudioNote.ofRow(note).keeps;
    } on FormatException {
      return const {};
    }
  }

  /// The conflicts [edit] ends by what it writes: of a patch those on its
  /// columns, of a whole row the one on the row, and of a removal every one on
  /// what it removes. A row that is one value ([StudioTable.only]) is that
  /// value.
  List<StudioConflict> endedBy(RowEdit edit) => [
    for (final conflict in conflicts)
      if (conflict.described case final table?
          when edit.writes(table, conflict.key))
        if (edit.row == null ||
            table.only != null ||
            (edit.patch
                ? edit.row!.containsKey(conflict.column)
                : conflict.column == null))
          conflict,
  ];

  /// The sounds that read and that no row names ([referenced]), which stay
  /// until a change removes them ([RowEdit.sound]).
  List<StudioSound> get unplayed {
    final named = this.named(StudioTable.sounds);
    return [
      for (final sound in sounds.values)
        if (!named.contains(sound.hash)) sound,
    ];
  }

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
  /// What an edit settles and opens ([RowEdit.settles], [RowEdit.opens]) goes
  /// with it: an edit is skipped where one of those is not as it expects, and
  /// the undo does both the other way around. Of a change that is
  /// [StudioChange.whole], one skipped edit skips all of it.
  ///
  /// Throws a [FormatException] for a setting its key cannot hold
  /// ([StudioSetting.check]) or a value it cannot hold, and for a whole row
  /// that names a row that is neither held nor brought, such as a clip of
  /// a sound the file does not hold.
  StudioApplied apply(StudioChange change) {
    final rows = StudioRows._({
      for (final MapEntry(key: name, value: rows) in _tables.entries)
        name: _byKey(_tableOf(name), rows.values),
    });
    final writes = <RowWrite>[];
    final touched = _Touched(this);
    final skipped = <RowEdit>[];
    var count = 0;

    void put(StudioTable table, Map<String, Object?> row) {
      (rows._tables[table.name] ??= _byKey(table, const []))[table.keyOf(row)] =
          row;
      writes.add(RowPut(table, row));
    }

    int remove(StudioTable table, List<Object?> key) {
      final under = rows.under(table, key);
      for (final row in under) {
        rows._tables[table.name]!.remove(table.keyOf(row));
      }
      writes.add(RowRemoval(table, key));
      return under.length;
    }

    StudioConflict? openAt(StudioConflict conflict) =>
        switch (rows.held(StudioTable.conflicts, conflict.spot)) {
          final row? => StudioConflict.ofRow(row),
          null => null,
        };

    void settle(RowEdit edit) {
      for (final conflict in edit.settles) {
        remove(StudioTable.conflicts, conflict.spot);
      }
      for (final conflict in edit.opens) {
        put(StudioTable.conflicts, conflict.toRow());
        for (final hash in conflict.sounds) {
          final sound = change.brings[hash];
          if (sound == null || rows.holds(StudioTable.sounds, [hash])) continue;
          put(StudioTable.sounds, sound.toRow());
        }
      }
      touched.settle(edit);
    }

    final brings = change.brings;
    for (final edit in change.edits) {
      final table = edit.table;
      if (edit.settles.any((conflict) => openAt(conflict) != conflict) ||
          edit.opens.any((conflict) => openAt(conflict) != null)) {
        skipped.add(edit);
        continue;
      }
      if (!edit.isRow) {
        for (final held in rows.under(table, edit.key)) {
          touched.add(table, table.keyOf(held));
        }
        count += remove(table, edit.key);
        settle(edit);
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
        if (edit.settles.isEmpty && edit.opens.isEmpty) continue;
        touched.add(table, edit.key, columns: columns);
        settle(edit);
        continue;
      }
      if (next == null) {
        if (rows.referenced(table, edit.key)) {
          skipped.add(edit);
          continue;
        }
        count += remove(table, edit.key);
      } else {
        for (final sound in rows._brought(table, next, brings)) {
          put(StudioTable.sounds, sound.toRow());
        }
        put(table, next);
        count++;
      }
      touched.add(table, edit.key, columns: columns);
      settle(edit);
    }
    if (change.whole && skipped.isNotEmpty) {
      return (
        rows: this,
        writes: const [],
        undo: StudioChange.nothing,
        skipped: change,
        count: 0,
      );
    }
    return (
      rows: StudioRows._(rows._tables),
      writes: writes,
      undo: touched.undoFrom(rows, whole: change.whole),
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
    return StudioRows._({
      ..._tables,
      StudioTable.sounds.name: _byKey(StudioTable.sounds, [
        ...rowsOf(StudioTable.sounds),
        for (final sound in brought) sound.toRow(),
      ]),
    });
  }
}

/// The rows a change wrote on [_before], in the order it last wrote them, to
/// give them back in one step, however often it wrote each, with the
/// conflicts it settled and opened on each.
class _Touched {
  _Touched(this._before);

  final StudioRows _before;

  final _rows =
      LinkedHashMap<
        ({StudioTable table, List<Object?> key}),
        ({Set<String>? columns})
      >(
        equals: (a, b) =>
            a.table.name == b.table.name &&
            StudioRows._keys.equals(a.key, b.key),
        hashCode: (row) =>
            Object.hash(row.table.name, StudioRows._keys.hash(row.key)),
      );

  /// Remembers that the row of [key] in [table] was written: only its
  /// [columns], or whole without them.
  void add(StudioTable table, List<Object?> key, {Set<String>? columns}) {
    final row = (table: table, key: key);
    final known = _rows.remove(row);
    _rows[row] = (
      columns: switch ((columns, known)) {
        (null, _) || (_, (columns: null)) => null,
        (final columns?, null) => columns,
        (final columns?, (columns: final before?)) => {...before, ...columns},
      },
    );
  }

  final _settled = <StudioConflict>[];
  final _opened = <StudioConflict>[];

  /// Remembers what [edit] settled and opened.
  void settle(RowEdit edit) {
    for (final conflict in edit.settles) {
      if (!_opened.remove(conflict)) _settled.add(conflict);
    }
    for (final conflict in edit.opens) {
      if (!_settled.remove(conflict)) _opened.add(conflict);
    }
  }

  static List<StudioConflict> _on(
    List<StudioConflict> conflicts,
    StudioTable table,
    List<Object?> key,
  ) => [
    for (final conflict in conflicts)
      if (conflict.table == table.name &&
          StudioRows._keys.equals(conflict.key, key))
        conflict,
  ];

  /// The change that gives every row written what it held before, where the
  /// file still holds what [after] does: the row written last first, so what
  /// names a row goes before it.
  StudioChange undoFrom(StudioRows after, {required bool whole}) {
    final edits = <RowEdit>[];
    final brings = <String, StudioSound>{};
    for (final MapEntry(key: (:table, :key), value: (:columns))
        in _rows.entries.toList().reversed) {
      final before = _before.held(table, key);
      final now = after.held(table, key);
      final opens = _on(_settled, table, key);
      final settles = _on(_opened, table, key);
      if (opens.isEmpty && settles.isEmpty) {
        if (before == null && !after.holds(table, key)) continue;
        if (before != null && RowEdit.same(before, now)) continue;
      }
      if (before != null && table.name == StudioTable.clips.name) {
        final sound = _before.sound("${before[ClipField.sound.columnName]}");
        if (sound != null) brings[sound.hash] = sound;
      }
      for (final hash in opens.expand((conflict) => conflict.sounds)) {
        if (_before.sound(hash) case final sound?) brings[hash] = sound;
      }
      if (columns == null || before == null || now == null) {
        edits.add(
          RowEdit(
            table,
            key,
            before,
            were: (row: now),
            settles: settles,
            opens: opens,
          ),
        );
        continue;
      }
      edits.add(
        RowEdit.patch(
          table,
          key,
          {for (final column in columns) column: before[column]},
          were: (row: {for (final column in columns) column: now[column]}),
          settles: settles,
          opens: opens,
        ),
      );
    }
    return StudioChange(edits, brings: brings, whole: whole);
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

/// Puts [row] whole in place of the row of its key.
final class RowPut extends RowWrite {
  /// Puts [row] into [table].
  const RowPut(super.table, this.row);

  /// The row, by column as the file stores it.
  final Map<String, Object?> row;
}

/// Removes every row whose key starts with [key].
final class RowRemoval extends RowWrite {
  /// Removes the rows under [key] from [table].
  const RowRemoval(super.table, this.key);

  /// The key, or the start of the keys, of the rows it removes.
  final List<Object?> key;
}
