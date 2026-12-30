import "dart:convert";
import "dart:typed_data";

import "package:collection/collection.dart";
import "package:meta/meta.dart";
import "package:presentor_timing/src/studio_change.dart";
import "package:presentor_timing/src/studio_rows.dart";
import "package:presentor_timing/src/studio_table.dart";

/// What a [StudioConflict] is on.
enum ConflictShape {
  /// One value of a row: the [StudioConflict.column] of the row
  /// [StudioConflict.key].
  cell,

  /// A whole row, which one side removed and the other changed, or both
  /// added differently: its values by column, or null where a side has no
  /// row.
  row,
}

/// What a git merge of a studio file could not merge: a value or a row
/// both sides changed differently. The file holds [ours], or what was written
/// over it since ([StudioConflictSettling.heldIn]), until a write that settles
/// it ([RowEdit.settles]).
///
/// It names its [table], the primary key of its row ([key]) and its
/// [column], and holds the values of each side as the file stores them:
/// a cell's value, or a row's values by column. How one reads comes from the
/// description of its table ([StudioConflictView]).
@immutable
class StudioConflict {
  /// Creates the conflict on [column] of the row [key] of [table], with the
  /// [base], [ours] and [theirs] values, each null where that side has no
  /// row; without a [column] the conflict is on the whole row.
  const StudioConflict({
    required this.table,
    required this.key,
    required this.base,
    required this.ours,
    required this.theirs,
    this.column,
  });

  /// The conflict a row of the conflicts table stores ([toRow]).
  ///
  /// Throws a [FormatException] for a row [toRow] does not write.
  factory StudioConflict.ofRow(Map<String, Object?> row) {
    final table = row[ConflictField.table.columnName];
    final key = row[ConflictField.row.columnName];
    final column = row[ConflictField.column.columnName];
    if (table is! String || key is! String || column is! String) {
      throw const FormatException("it does not name a table, row and column");
    }
    Object? side(Object? stored) => column.isEmpty && stored is String
        ? _decoded<Map<String, Object?>>(stored)
        : stored;
    return StudioConflict(
      table: table,
      key: _decoded<List<Object?>>(key),
      column: column.isEmpty ? null : column,
      base: side(row[ConflictField.base.columnName]),
      ours: side(row[ConflictField.ours.columnName]),
      theirs: side(row[ConflictField.theirs.columnName]),
    );
  }

  static T _decoded<T>(String stored) {
    final Object? value;
    try {
      value = jsonDecode(stored);
    } on FormatException {
      throw FormatException('"$stored" is no JSON');
    }
    if (value is T) return value;
    throw FormatException('"$stored" is no row or key of one');
  }

  /// How a side without the row reads to people.
  static const absent = "(none)";

  /// The table it is on.
  final String table;

  /// The values of the primary key of the row, in the order of the key's
  /// columns, such as `["tick"]` for a clip.
  final List<Object?> key;

  /// The column, or null for a conflict on the whole row.
  final String? column;

  /// The value in the merge base, or null without a row.
  final Object? base;

  /// Our value, which the file held after the merge, or null without a row.
  final Object? ours;

  /// Their value, or null without a row.
  final Object? theirs;

  /// What the conflict is on.
  ConflictShape get shape =>
      column == null ? ConflictShape.row : ConflictShape.cell;

  /// The row of the conflicts table that stores it, by column: its row key
  /// as JSON, its column (empty for a row), and a row's values as JSON.
  Map<String, Object?> toRow() {
    Object? stored(Object? value) => shape == ConflictShape.row
        ? value == null
              ? null
              : jsonEncode(_jsonable(value))
        : value;
    return {
      ConflictField.table.columnName: table,
      ConflictField.row.columnName: jsonEncode(_jsonable(key)),
      ConflictField.column.columnName: column ?? "",
      ConflictField.base.columnName: stored(base),
      ConflictField.ours.columnName: stored(ours),
      ConflictField.theirs.columnName: stored(theirs),
    };
  }

  /// The conflict as JSON: its table, row key and column, and the value of
  /// each side, a row as an object by column.
  Map<String, Object?> toJson() => {
    "table": table,
    "key": _jsonable(key),
    "column": column,
    "base": _jsonable(base),
    "ours": _jsonable(ours),
    "theirs": _jsonable(theirs),
  };

  static Object? _jsonable(Object? value) => switch (value) {
    final Uint8List bytes => [...bytes],
    final Map<String, Object?> row => {
      for (final MapEntry(:key, :value) in row.entries) key: _jsonable(value),
    },
    final List<Object?> list => [for (final item in list) _jsonable(item)],
    _ => value,
  };

  static const _equality = DeepCollectionEquality();

  @override
  bool operator ==(Object other) =>
      other is StudioConflict &&
      other.table == table &&
      _equality.equals(other.key, key) &&
      other.column == column &&
      _equality.equals(other.base, base) &&
      _equality.equals(other.ours, ours) &&
      _equality.equals(other.theirs, theirs);

  @override
  int get hashCode => Object.hash(
    table,
    _equality.hash(key),
    column,
    _equality.hash(base),
    _equality.hash(ours),
    _equality.hash(theirs),
  );

  @override
  String toString() =>
      "StudioConflict($table $key ${column ?? "(row)"}: base "
      "$base, ours $ours, theirs $theirs)";
}

/// How a [StudioConflict] reads to people, from the description of the
/// table it is on ([StudioTable]).
extension StudioConflictView on StudioConflict {
  /// The description of the table it is on, or null for a table no
  /// description has.
  StudioTable? get described => StudioTable.called(table);

  /// What it is on, such as `Launch/intro  hold` or `clips tick  gain`.
  String get label => switch (described) {
    final table? => table.label(key, column),
    null => "$table ${key.join(" ")}${column == null ? "" : "  $column"}",
  };

  /// [side], one of its values, as people read it: a value as it is
  /// written, a row as the words that write it, or what the file stores;
  /// [StudioConflict.absent] where the side has none.
  String show(Object? side) {
    if (side == null) return StudioConflict.absent;
    if (described?.showSide(key, column, side) case final shown?) {
      return shown;
    }
    return switch (side) {
      final Map<String, Object?> row => [
        for (final MapEntry(:key, :value) in row.entries) "$key=$value",
      ].join(" "),
      _ => "$side",
    };
  }
}

/// Settling a [StudioConflict]: the one rule of what taking a version of it
/// writes, for Studio and for `presentor studio`.
extension StudioConflictSettling on StudioConflict {
  /// The key of its row in the conflicts table.
  List<Object?> get _spot => StudioTable.conflicts.keyOf(toRow());

  /// What [rows], those of the file it is in, hold where it is: a value, or a
  /// row by column, or null without one.
  Object? heldIn(StudioRows rows) {
    final table = described;
    if (table == null) return null;
    final row = rows.under(table, key).firstOrNull;
    return column == null ? row : row?[column];
  }

  /// The change that keeps what the file holds, whatever that is by now.
  StudioChange get keeping =>
      StudioChange([RowEdit(StudioTable.conflicts, _spot, null)]);

  /// The change that has the file with [rows] hold [side], one of the values
  /// of it, and settles it. A clip that goes leaves those that follow it
  /// where they are ([StudioChange.removeClips]).
  ///
  /// Throws a [FormatException] when the file cannot hold [side], such as a
  /// clip whose sound it no longer has.
  StudioChange taking(Object? side, {required StudioRows rows}) {
    final change = StudioChange(_edits(side, rows));
    final applied = rows.apply(change);
    if (applied.skipped.isEmpty) return change;
    throw const FormatException("It does not fit what the file holds");
  }

  List<RowEdit> _edits(Object? side, StudioRows rows) {
    final table = described;
    if (table == null) throw FormatException("There is no table ${this.table}");
    if (column case final column?) {
      if (rows.holds(table, key)) {
        return [
          RowEdit.patch(table, key, {column: side}).settling,
        ];
      }
      final row = {
        for (final (index, field) in table.keys.indexed)
          field.columnName: key[index],
        column: side,
      };
      if (rows.unreadable(table, row) != null) {
        throw const FormatException("What it belongs to was removed since");
      }
      return [RowEdit(table, key, row).settling];
    }
    if (side is Map<String, Object?>) {
      if (rows.unreadable(table, side) case final why?) {
        throw FormatException(why);
      }
      return [RowEdit(table, key, side).settling];
    }
    if (table.name != StudioTable.clips.name) {
      return [RowEdit(table, key, null).settling];
    }
    return StudioChange.removeClips(rows.layer.clips, {
      "${key.first}",
    }).edits.settlingRemovals;
  }
}

/// Settling the conflicts of what is removed.
extension SettlingRemovals on List<RowEdit> {
  /// These edits, of which those that remove a row settle the conflicts on
  /// it, and the others leave theirs open.
  List<RowEdit> get settlingRemovals => [
    for (final edit in this)
      if (edit.row == null) edit.settling else edit,
  ];
}
