import "dart:convert";
import "dart:io";
import "dart:typed_data";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/studio/studio_conflicts.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:sqlite3/sqlite3.dart";
import "package:yaml/yaml.dart";

/// What the virtual base of a criss cross merge holds in a cell both
/// merge bases changed differently, so the merge after it sees that both
/// sides changed the cell, as text conflict markers do.
const studioConflictMarker = "<<<presentor studio conflict>>>";

/// Merges the studio files [base], [ours] and [theirs] into [ours], per
/// table, per primary key and per column, each table as its description
/// has it ([StudioTable]), and returns what both sides changed
/// differently, which it also stores in the conflicts table of [ours]
/// ([StudioTable.conflicts]), typed ([StudioConflict]): a value by its
/// table, row key and column, a whole row by its table and row key with the
/// values of each side by column. `git merge --abort` then removes them
/// with the merged file, and a write of the value or row resolves one. The
/// conflicts table itself is merge state, not data, so it is never merged.
///
/// Each side, and the base, is first given the tables and columns it lacks
/// ([StudioStore.bringUp]), so a file from before a new column merges with
/// one that has it.
///
/// A change, an added row or a removed row on one side is taken from that
/// side; the same change on both sides is taken once. Two different values
/// of one cell and a change against a removal are conflicts: the file keeps
/// our side there. A table of facts ([StudioTable.facts]), the sounds,
/// whose row is the same on every branch that has it, never conflicts: the
/// file keeps ours. With [inner], the merge of two merge bases into the
/// virtual base of a criss cross merge, a conflicting cell holds
/// [studioConflictMarker] instead, so the merge after it cannot take a side
/// without a word.
///
/// Sounds only grow on a branch, so a merge removes one only when a side
/// pruned it (`presentor studio sound prune`); a row the merged file still names,
/// such as the sound of a clip the other side added, stays. A row whose
/// clean changes from both sides do not read together, such as a cut one
/// side made past the end of the sound the other side chose, is a conflict
/// on the whole row, and the file holds ours of it.
///
/// Throws a [StateError], and leaves [ours] as it was, when a side is not a
/// sound SQLite file, is of a newer schema, holds a table, column, index,
/// view or trigger no description has, or the merged rows break a
/// constraint.
List<StudioConflict> mergeStudio({
  required String base,
  required String ours,
  required String theirs,
  bool inner = false,
}) {
  final schema = _schemaOf([ours, theirs, base]);
  for (final path in [base, ours, theirs]) {
    _checkUp(path, schema);
  }
  final work = Directory.systemTemp.createTempSync("presentor_merge");
  try {
    String copied(String path, _Side side) =>
        File(path).copySync(p.join(work.path, "${side.name}.db")).path;
    final merging = copied(ours, _Side.ours);
    final conflicts = _mergeInto(
      merging,
      base: copied(base, _Side.base),
      theirs: copied(theirs, _Side.theirs),
      schema: schema,
      inner: inner,
    );
    final merged = File("$ours.merged");
    try {
      File(merging).copySync(merged.path);
      merged.renameSync(ours);
    } on Object {
      if (merged.existsSync()) merged.deleteSync();
      rethrow;
    }
    return conflicts;
  } on FileSystemException catch (error) {
    throw StateError("$error");
  } finally {
    work.deleteSync(recursive: true);
  }
}

/// Merges [base] and [theirs] into [ours], as [mergeStudio] says, bringing
/// each of them to [schema] first. When it fails it may leave any of them
/// halfway, so they are copies.
List<StudioConflict> _mergeInto(
  String ours, {
  required String base,
  required String theirs,
  required StudioSchema schema,
  required bool inner,
}) {
  for (final path in [base, ours, theirs]) {
    _bringUp(path, schema);
  }
  final db = sqlite3.open(ours, mode: OpenMode.readWrite);
  try {
    db
      ..waitForWriters(StudioStore.busyTimeout)
      ..select("PRAGMA journal_mode = DELETE")
      ..execute("ATTACH ? AS base", [base])
      ..execute("ATTACH ? AS theirs", [theirs]);
    for (final side in _Side.values) {
      final check = db
          .select("PRAGMA ${side.schema}.integrity_check")
          .first
          .values;
      if (check.first != "ok") {
        throw StateError(
          "${side.name} is not a sound SQLite file: ${check.first}",
        );
      }
      _checkDescribed(db, side, schema);
    }
    final merge = _Merge(db, schema.tables, inner: inner);
    db.execute("BEGIN IMMEDIATE");
    try {
      merge.run();
      db.execute("COMMIT");
    } on Object {
      db.execute("ROLLBACK");
      rethrow;
    }
    return merge.conflicts;
  } on SqliteException catch (error) {
    throw StateError("$error");
  } finally {
    db.close();
  }
}

/// The kind of studio file the sides at [paths] are: the sound library when
/// one of them says so ([StudioSchema.of]), as a side that is new on a
/// branch, such as an empty base, says nothing; else a talk's.
StudioSchema _schemaOf(List<String> paths) {
  for (final path in paths) {
    if (!File(path).existsSync() || File(path).lengthSync() == 0) continue;
    final db = sqlite3.open(path, mode: OpenMode.readOnly);
    try {
      final schema = StudioSchema.of(db);
      if (schema != StudioSchema.talk) return schema;
    } on SqliteException catch (error) {
      throw StateError("$error");
    } finally {
      db.close();
    }
  }
  return StudioSchema.talk;
}

/// Throws a [StateError] when the file at [path] is no sound SQLite file
/// or of a newer [schema] than this Presentor's, before any side changes.
void _checkUp(String path, StudioSchema schema) {
  final db = sqlite3.open(path, mode: OpenMode.readOnly);
  try {
    final check = db.select("PRAGMA quick_check").first.values.first;
    if (check != "ok") {
      throw StateError("$path is not a sound SQLite file: $check");
    }
    final version = db.select("PRAGMA user_version").first.values.first;
    if (version is int && version > schema.version) {
      throw StateError(
        "$path is of ${schema.name} schema $version, newer than this "
        "Presentor's ${schema.version}: upgrade Presentor to merge it",
      );
    }
  } on SqliteException catch (error) {
    throw StateError("$error");
  } finally {
    db.close();
  }
}

/// Brings the studio file at [path] to this Presentor's [schema].
void _bringUp(String path, StudioSchema schema) {
  final db = sqlite3.open(path, mode: OpenMode.readWrite);
  try {
    db
      ..waitForWriters(StudioStore.busyTimeout)
      ..select("PRAGMA journal_mode = DELETE");
    StudioStore.bringUp(db, path: path, schema: schema);
  } on StudioFileException catch (error) {
    throw StateError(error.message);
  } on SqliteException catch (error) {
    throw StateError("$error");
  } finally {
    db.close();
  }
}

/// A side of a merge, by the schema the merge attaches it as.
enum _Side {
  base("base"),
  ours("main"),
  theirs("theirs");

  const _Side(this.schema);

  final String schema;
}

/// Throws a [StateError] when [side] holds what no table's description
/// has: another table, another column, or an index, view or trigger, such
/// as one made by hand. This Presentor cannot merge that.
void _checkDescribed(Database db, _Side side, StudioSchema schema) {
  for (final row in db.select(
    "SELECT type, name FROM ${side.schema}.sqlite_master "
    "WHERE name NOT LIKE 'sqlite_%' AND (type != 'table' OR name NOT IN "
    "(${List.filled(schema.tables.length, "?").join(", ")}))",
    [for (final table in schema.tables) table.name],
  )) {
    throw StateError(
      "${side.name} holds the ${row["type"]} ${row["name"]}, which no "
      "${schema.name} table of this Presentor has",
    );
  }
  for (final table in schema.tables) {
    final described = {for (final column in table.columns) column.columnName};
    for (final row in db.select("SELECT name FROM pragma_table_info(?, ?)", [
      table.name,
      side.schema,
    ])) {
      if (described.contains(row["name"])) continue;
      throw StateError(
        "${side.name} holds the column ${row["name"]} of ${table.name}, which "
        "its description does not have",
      );
    }
  }
}

/// The rows of one table on each side of a merge, by key as JSON, with the
/// values of its described columns in their order.
typedef _Rows = ({
  Map<String, List<Object?>> base,
  Map<String, List<Object?>> ours,
  Map<String, List<Object?>> theirs,
});

class _Merge {
  _Merge(this.db, this.tables, {required this.inner});

  final Database db;

  /// The tables of the kind of file it merges.
  final List<StudioTable> tables;
  final bool inner;
  final conflicts = <StudioConflict>[];
  final _sides = <StudioTable, _Rows>{};

  void run() {
    for (final table in tables) {
      if (table == StudioTable.conflicts) continue;
      _rows(table);
    }
    _keepNamed();
    if (inner) return;
    _unreadable();
    if (conflicts.isEmpty) return;
    db
      ..execute("DROP TABLE IF EXISTS main.${StudioTable.conflicts.name}")
      ..execute(StudioTable.conflicts.schema);
    for (final conflict in conflicts) {
      StudioStore.putConflict(db, conflict);
    }
  }

  /// Keeps every row a merged row names through a column that references
  /// another table ([StudioColumn.references]), such as the sound of a
  /// clip, where a side removed it: what a prune on one side does to a
  /// sound the other side plays again.
  void _keepNamed() {
    for (final table in tables) {
      for (final column in table.columns) {
        final target = switch (column.references) {
          final name? => StudioTable.called(name),
          null => null,
        };
        final sides = target == null ? null : _sides[target];
        if (target == null || sides == null) continue;
        for (final row in db.select(
          "SELECT DISTINCT json_array(${column.columnName}) AS k "
          "FROM main.${table.name} WHERE ${column.referencesHere} AND "
          "${column.columnName} NOT IN "
          "(SELECT ${target.keys.single.columnName} FROM main.${target.name})",
        )) {
          final key = row["k"] as String;
          final kept = sides.ours[key] ?? sides.theirs[key] ?? sides.base[key];
          if (kept == null) continue;
          _insert(target, kept);
        }
      }
    }
  }

  /// Makes every row of a table with commands that no longer reads after
  /// the merge, such as a cut one side made past the end of the sound the
  /// other side chose, a conflict on the whole row, in place of any
  /// conflict on its values, and has the file hold ours of it.
  void _unreadable() {
    for (final problem in StudioStore.problemsIn(db)) {
      final table = StudioTable.called(problem.table);
      final sides = table == null ? null : _sides[table];
      if (table == null || table.commands == null || sides == null) continue;
      final key = jsonEncode(problem.key);
      conflicts
        ..removeWhere(
          (conflict) =>
              conflict.table == table.name && jsonEncode(conflict.key) == key,
        )
        ..add(
          _conflict(table, key, null, (
            sides.base[key],
            sides.ours[key],
            sides.theirs[key],
          )),
        );
      db.execute("DELETE FROM main.${table.name} WHERE ${_where(table, key)}");
      if (sides.ours[key] case final ours?) _insert(table, ours);
    }
  }

  void _insert(StudioTable table, List<Object?> row) => db.execute(
    "INSERT OR REPLACE INTO main.${table.name} (${_names(table).join(", ")}) "
    "VALUES (${List.filled(row.length, "?").join(", ")})",
    row,
  );

  void _rows(StudioTable table) {
    final columns = _names(table);
    final keys = [
      for (final key in table.keys) columns.indexOf(key.columnName),
    ];
    final b = _read(db, _Side.base, table);
    final o = _read(db, _Side.ours, table);
    final t = _read(db, _Side.theirs, table);
    _sides[table] = (base: b, ours: o, theirs: t);
    final target = "main.${table.name}";
    for (final key in {...b.keys, ...o.keys, ...t.keys}) {
      final (bv, ov, tv) = (b[key], o[key], t[key]);
      if (_sameRow(ov, tv) || _sameRow(tv, bv)) continue;
      final where = _where(table, key);
      if (_sameRow(ov, bv)) {
        if (tv == null) {
          db.execute("DELETE FROM $target WHERE $where");
        } else {
          _insert(table, tv);
        }
        continue;
      }
      if (table.facts) continue;
      if (bv == null || ov == null || tv == null) {
        if (inner) {
          final values = jsonDecode(key) as List;
          _insert(table, [
            for (final (index, _) in columns.indexed)
              if (keys.contains(index))
                values[keys.indexOf(index)]
              else
                studioConflictMarker,
          ]);
        }
        conflicts.add(_conflict(table, key, null, (bv, ov, tv)));
        continue;
      }
      for (var index = 0; index < columns.length; index++) {
        if (_same(ov[index], tv[index]) || _same(tv[index], bv[index])) {
          continue;
        }
        final column = columns[index];
        if (_same(ov[index], bv[index])) {
          db.execute("UPDATE $target SET $column = ? WHERE $where", [
            tv[index],
          ]);
          continue;
        }
        if (inner) {
          db.execute("UPDATE $target SET $column = ? WHERE $where", [
            studioConflictMarker,
          ]);
        }
        conflicts.add(_conflict(table, key, column, (bv, ov, tv)));
      }
    }
  }

  /// The conflict on [column] of the row [key] of [table], or on the whole
  /// row without a column, from its [rows] on each side (base, ours,
  /// theirs), by its table, row key and column, with each side's value, or
  /// for a whole row its values by column.
  StudioConflict _conflict(
    StudioTable table,
    String key,
    String? column,
    (List<Object?>?, List<Object?>?, List<Object?>?) rows,
  ) {
    final values = (jsonDecode(key) as List).cast<Object?>();
    final names = _names(table);
    if (column != null) {
      final at = names.indexOf(column);
      return StudioConflict(
        table: table.name,
        key: values,
        column: column,
        base: rows.$1?[at],
        ours: rows.$2?[at],
        theirs: rows.$3?[at],
      );
    }
    Map<String, Object?>? row(List<Object?>? row) =>
        row == null ? null : Map.fromIterables(names, row);
    return StudioConflict(
      table: table.name,
      key: values,
      base: row(rows.$1),
      ours: row(rows.$2),
      theirs: row(rows.$3),
    );
  }
}

List<String> _names(StudioTable table) => [
  for (final column in table.columns) column.columnName,
];

/// The rows of [table] on [side] by their primary key as JSON, with the
/// values of its described columns in their order.
Map<String, List<Object?>> _read(Database db, _Side side, StudioTable table) =>
    _readIn(db, side.schema, table, _names(table));

Map<String, List<Object?>> _readIn(
  Database db,
  String schema,
  StudioTable table,
  List<String> columns,
) => {
  for (final row in db.select(
    "SELECT json_array(${table.keys.map((key) => key.columnName).join(", ")}) "
    "AS k, ${columns.join(", ")} FROM $schema.${table.name}",
  ))
    row["k"] as String: row.values.skip(1).toList(),
};

String _literal(Object? value) => switch (value) {
  null => "NULL",
  int() || double() => "$value",
  String() => "'${value.replaceAll("'", "''")}'",
  Uint8List() =>
    "X'${value.map((byte) => byte.toRadixString(16).padLeft(2, "0")).join()}'",
  _ => throw StateError("No SQL value: $value"),
};

bool _same(Object? a, Object? b) {
  if (a is Uint8List && b is Uint8List) return _literal(a) == _literal(b);
  return a.runtimeType == b.runtimeType && a == b;
}

bool _sameRow(List<Object?>? a, List<Object?>? b) {
  if (a == null || b == null) return a == b;
  for (var index = 0; index < a.length; index++) {
    if (!_same(a[index], b[index])) return false;
  }
  return true;
}

String _where(StudioTable table, String key) {
  final values = jsonDecode(key) as List;
  return [
    for (final (index, column) in table.keys.indexed)
      "${column.columnName} = ${_literal(values[index])}",
  ].join(" AND ");
}

/// A primary key as people read it: its values, joined by a space.
String _showKey(String key) => (jsonDecode(key) as List).join(" ");

/// Runs the merge driver as git calls it: merges [base] and [theirs] into
/// [ours], the file git writes to [path], and returns the exit code for
/// git. A conflict is stored in the merged file ([mergeStudio]) and printed
/// with the commands that resolve it. With [inner], it merges two merge
/// bases and prints nothing.
int runStudioMerge(
  String base,
  String ours,
  String theirs,
  String path, {
  bool inner = false,
}) {
  for (final (side, file) in [
    ("base", base),
    ("ours", ours),
    ("theirs", theirs),
  ]) {
    if (File(file).existsSync()) continue;
    stderr.writeln(
      "presentor studio: cannot merge $path, since $side ($file) does not "
      "exist. Nothing was merged.",
    );
    return 2;
  }
  final List<StudioConflict> conflicts;
  try {
    conflicts = mergeStudio(
      base: base,
      ours: ours,
      theirs: theirs,
      inner: inner,
    );
  } on StateError catch (error) {
    stderr.writeln(
      "presentor studio: cannot merge $path (${error.message}). Nothing was "
      "merged; it holds ours.",
    );
    return 2;
  }
  if (inner || conflicts.isEmpty) return 0;
  stderr.write(
    conflicts.reportIn(
      _talkOf(path),
      path,
      GitMeeting.of(p.dirname(p.absolute(path)), driving: true),
    ),
  );
  return 1;
}

/// The talk whose studio file is [path]: the package name in the
/// pubspec.yaml next to it, or else its folder's name.
String _talkOf(String path) {
  final folder = p.dirname(path);
  final pubspec = File(p.join(folder, "pubspec.yaml"));
  if (pubspec.existsSync()) {
    try {
      final yaml = loadYaml(pubspec.readAsStringSync());
      if (yaml is YamlMap && yaml["name"] is String) return yaml["name"];
    } on YamlException {
      return p.basename(p.absolute(folder));
    }
  }
  return p.basename(p.absolute(folder));
}

/// What the clean filter gives git to store for [path], for which git sent
/// [sent]: the bytes git sent, unless they are no sound studio file because
/// git read the file while a save was writing it. Then it gives the file's
/// bytes, read under a shared lock ([studioBytesOf]).
///
/// Git does not always send what is on disk: a merge that renormalizes files
/// sends other versions of it, which are stored as sent, as is a file of
/// that name that is no studio file.
///
/// Throws the [SqliteException] when a studio file cannot be copied, such
/// as when a writer holds its lock past [wait], so the filter fails
/// and git says so instead of storing a copy that may be halfway written.
List<int> studioClean(String path, List<int> sent, {Duration? wait}) {
  final Uint8List held;
  try {
    held = studioBytesOf(path, wait: wait);
  } on SqliteException catch (error) {
    if (error.resultCode != _notADatabase) rethrow;
    return sent;
  }
  return _isTorn(sent) ? held : sent;
}

/// The bytes of the studio file at [path], read while holding a SQLite
/// shared lock, so no writer can be halfway through a transaction, waiting
/// [wait], or else [StudioStore.busyTimeout], for one.
///
/// Only for a process that has no other connection to the file, such as a git
/// filter: closing the file it reads ends every lock the process has on it.
///
/// Throws a [SqliteException] when the file is no SQLite file or a writer
/// holds its lock for longer.
Uint8List studioBytesOf(String path, {Duration? wait}) {
  final db = sqlite3.open(path, mode: OpenMode.readWrite);
  try {
    db
      ..waitForWriters(wait ?? StudioStore.busyTimeout)
      ..execute("BEGIN")
      ..select("SELECT count(*) FROM sqlite_master");
    final bytes = File(path).readAsBytesSync();
    db.execute("COMMIT");
    return bytes;
  } finally {
    db.close();
  }
}

/// Whether [bytes] start as a SQLite file and are not a sound one.
bool _isTorn(List<int> bytes) {
  final folder = Directory.systemTemp.createTempSync("presentor_clean");
  try {
    final file = File(p.join(folder.path, StudioStore.file))
      ..writeAsBytesSync(bytes);
    if (!StudioStore.isWhole(file.path)) return _startsAsSqlite(bytes);
    StudioStore.checkSound(file.path);
    return false;
  } on StudioFileException {
    return true;
  } finally {
    folder.deleteSync(recursive: true);
  }
}

bool _startsAsSqlite(List<int> bytes) {
  final magic = utf8.encode("SQLite format 3");
  return bytes.length > magic.length &&
      magic.indexed.every((at) => bytes[at.$1] == at.$2);
}

/// SQLITE_NOTADB: the file is no SQLite file.
const _notADatabase = 26;

/// Sorted lines of every row of the studio file at [path], one per cell:
/// `table key column value`, of each table and column its description has,
/// after a `schema` line per table, index, view and trigger. What `git
/// diff` and `git log -p` show of it.
String studioLines(String path) {
  final db = sqlite3.open(path, mode: OpenMode.readOnly);
  try {
    final lines = [
      for (final row in db.select(
        "SELECT sql FROM sqlite_master WHERE sql IS NOT NULL ORDER BY type, name",
      ))
        "schema ${row["sql"]}",
    ];
    for (final table in StudioSchema.of(db).tables) {
      final present = {
        for (final row in db.select("SELECT name FROM pragma_table_info(?)", [
          table.name,
        ]))
          row["name"],
      };
      if (present.isEmpty) continue;
      final columns = [
        for (final column in _names(table))
          if (present.contains(column)) column,
      ];
      final rows = _readIn(db, "main", table, columns);
      final keys = {for (final key in table.keys) key.columnName};
      for (final key in rows.keys.toList()..sort()) {
        for (final (index, column) in columns.indexed) {
          if (keys.contains(column)) continue;
          lines.add(
            "${table.name} ${_showKey(key)} $column ${_literal(rows[key]![index])}",
          );
        }
      }
    }
    return "${lines.join("\n")}\n";
  } finally {
    db.close();
  }
}
