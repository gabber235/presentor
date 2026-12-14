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
/// with `presentor studio set`.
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

  /// The conflict on a setting of a key ([StudioCell]), with the value of
  /// each side as the settings table stores it ([StudioValue.store]).
  StudioConflict.setting(
    String key,
    String setting, {
    required this.base,
    required this.ours,
    required this.theirs,
  }) : table = settingsTable,
       key = [key, setting],
       column = valueColumn;

  /// The conflict a row of the conflicts table stores ([toRow]).
  factory StudioConflict.ofRow(Map<String, Object?> row) {
    final table = row["table_name"]! as String;
    final key = (jsonDecode(row["row_key"]! as String) as List).cast<Object?>();
    final column = row["column_name"]! as String;
    if (column == schemaColumn) {
      return StudioConflict.schema(
        table,
        base: "${row["base"] ?? absent}",
        ours: "${row["ours"] ?? absent}",
        theirs: "${row["theirs"] ?? absent}",
      );
    }
    Object? side(Object? stored) => column.isEmpty && stored is String
        ? (jsonDecode(stored) as Map).cast<String, Object?>()
        : stored;
    return StudioConflict(
      table: table,
      key: key,
      column: column.isEmpty ? null : column,
      base: side(row["base"]),
      ours: side(row["ours"]),
      theirs: side(row["theirs"]),
    );
  }

  /// The name of the settings table, whose conflicts are on a setting of a
  /// key.
  static const settingsTable = "settings";

  /// The column of the settings table that holds a setting's value.
  static const valueColumn = "value";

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

  /// The setting and its key a conflict of the settings table is on, or
  /// null for any other.
  ({String key, String setting})? get setting {
    if (table != settingsTable || key.length != 2) return null;
    final [cellKey, name] = key;
    if (cellKey is! String || name is! String) return null;
    return (key: cellKey, setting: name);
  }

  /// The row of the conflicts table that stores it, by column: its row key
  /// as JSON, its column (empty for a row), and a row's values as JSON.
  Map<String, Object?> toRow() {
    Object? stored(Object? value) => shape == ConflictShape.row
        ? value == null
              ? null
              : jsonEncode(_jsonable(value))
        : value;
    return {
      "table_name": table,
      "row_key": jsonEncode(_jsonable(key)),
      "column_name": column ?? "",
      "base": stored(base),
      "ours": stored(ours),
      "theirs": stored(theirs),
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
