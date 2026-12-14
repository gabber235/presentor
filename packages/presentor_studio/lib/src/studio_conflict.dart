import "dart:convert";
import "dart:typed_data";

import "package:collection/collection.dart";
import "package:meta/meta.dart";
import "package:presentor_timing/presentor_timing.dart";

/// What a [StudioConflict] is on.
enum ConflictShape {
  /// One value of a row: the [StudioConflict.column] of the row
  /// [StudioConflict.key].
  cell,

  /// A whole row, which one side removed and the other changed, or both
  /// added differently: its values by column, or null where a side has no
  /// row.
  row,

  /// The schema of a table, an index, a view or a trigger, which the two
  /// sides changed differently: its SQL on each side.
  schema,
}

/// What a git merge of a studio file could not merge: a value, a row or a
/// schema both sides changed differently. The file holds [ours] until a
/// write resolves it.
///
/// It names its [table], the primary key of its row ([key]) and its
/// [column], and holds the values of each side as the file stores them:
/// a cell's value, a row's values by column, or a schema's SQL. Each table
/// that knows its rows resolves its own conflicts, such as the settings
/// with `presentor studio set`, and says how one reads
/// ([StudioConflictView]), from its description ([StudioTable]).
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

  /// The conflict on the schema of [name], such as `table clips` or
  /// `index by_key`, with the SQL of each side ([absent] where it has none).
  const StudioConflict.schema(
    String name, {
    required String this.base,
    required String this.ours,
    required String this.theirs,
  }) : table = name,
       key = const [],
       column = schemaColumn;

  /// The conflict a row of the conflicts table stores ([toRow]).
  factory StudioConflict.ofRow(Map<String, Object?> row) {
    final table = row[ConflictField.table.columnName]! as String;
    final key =
        (jsonDecode(row[ConflictField.row.columnName]! as String) as List)
            .cast<Object?>();
    final column = row[ConflictField.column.columnName]! as String;
    if (column == schemaColumn) {
      return StudioConflict.schema(
        table,
        base: "${row[ConflictField.base.columnName] ?? absent}",
        ours: "${row[ConflictField.ours.columnName] ?? absent}",
        theirs: "${row[ConflictField.theirs.columnName] ?? absent}",
      );
    }
    Object? side(Object? stored) => column.isEmpty && stored is String
        ? (jsonDecode(stored) as Map).cast<String, Object?>()
        : stored;
    return StudioConflict(
      table: table,
      key: key,
      column: column.isEmpty ? null : column,
      base: side(row[ConflictField.base.columnName]),
      ours: side(row[ConflictField.ours.columnName]),
      theirs: side(row[ConflictField.theirs.columnName]),
    );
  }

  /// The column of a conflict on a schema.
  static const schemaColumn = "(schema)";

  /// What a schema conflict holds for a side without the schema.
  static const absent = "(none)";

  /// The table, or for a schema conflict the name of what it is on.
  final String table;

  /// The values of the primary key of the row, in the order of the key's
  /// columns, such as `["tick"]` for a clip.
  final List<Object?> key;

  /// The column, or null for a conflict on the whole row.
  final String? column;

  /// The value in the merge base, or null without a row.
  final Object? base;

  /// Our value, which the file holds, or null without a row.
  final Object? ours;

  /// Their value, or null without a row.
  final Object? theirs;

  /// What the conflict is on.
  ConflictShape get shape => switch (column) {
    schemaColumn => ConflictShape.schema,
    null => ConflictShape.row,
    _ => ConflictShape.cell,
  };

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
  /// The description of the table it is on, or null for a schema or a
  /// table no description has.
  StudioTable? get described =>
      shape == ConflictShape.schema ? null : StudioTable.called(table);

  /// What it is on, such as `Launch/intro  hold` or `clips tick  gain`.
  String get label => switch (described) {
    _ when shape == ConflictShape.schema => "$table  schema",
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
