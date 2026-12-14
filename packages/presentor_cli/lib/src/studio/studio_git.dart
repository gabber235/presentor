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
/// table, per primary key and per column, and returns what both sides
/// changed differently, which it also stores in the conflicts table of
/// [ours] ([StudioTable.conflicts]), typed ([StudioConflict]): a value
/// by its table, row key and column, a whole row by its table and row key
/// with the values of each side by column, a setting by its key and name,
/// and a schema difference by its name. `git merge --abort` then removes
/// them with the merged file, and a write of the value or row resolves
/// one. The conflicts table itself is merge state, not data, so it is
/// never merged.
///
/// Each side, and the base, is first brought to this Presentor's schema
/// ([StudioStore.bringUp]), so a file of an older Presentor merges with a
/// newer one into a file of the newer schema.
///
/// A change, an added row or a removed row on one side is taken from that
/// side; the same change on both sides is taken once. Two different values
/// of one cell, a change against a removal, and a schema change other than
/// an added table or an added column are conflicts: the file keeps our
/// side there. A table of facts ([StudioTable.facts]), the sounds, whose
/// row is the same on every branch that has it, never conflicts: the file
/// keeps ours. With [inner], the merge of two merge bases into the virtual
/// base of a criss cross merge, a conflicting cell holds
/// [studioConflictMarker] instead, so the merge after it cannot take a
/// side without a word.
///
/// After merging, every row must still read with the rows it names, such
/// as a clip with its sound and a cut within the sound's length: a row
/// each side's clean changes broke together, such as a clip one side added
/// to a sound whose last clip the other side removed with the sound, is a
/// conflict on that whole row, and the file holds ours of the row and of
/// the rows it names.
///
/// Throws a [StateError], and leaves [ours] as it was, when a side is not a
/// sound SQLite file, is of a newer schema, or the merged rows break a
/// constraint.
List<StudioConflict> mergeStudio({
  required String base,
  required String ours,
  required String theirs,
  bool inner = false,
}) {
  [base, ours, theirs]
    ..forEach(_checkUp)
    ..forEach(_bringUp);
  final db = sqlite3.open(ours, mode: OpenMode.readWrite);
  try {
    db
      ..execute(
        "PRAGMA busy_timeout = ${StudioStore.busyTimeout.inMilliseconds}",
      )
      ..select("PRAGMA journal_mode = DELETE")
      ..execute("ATTACH ? AS base", [base])
      ..execute("ATTACH ? AS theirs", [theirs]);
    for (final side in ["main", "base", "theirs"]) {
      final check = db.select("PRAGMA $side.integrity_check").first.values;
      if (check.first != "ok") {
        throw StateError("$side is not a sound SQLite file: ${check.first}");
      }
    }
    final merge = _Merge(db, inner: inner);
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

/// Throws a [StateError] when the file at [path] is no sound SQLite file
/// or of a newer schema than this Presentor's, before any side changes.
void _checkUp(String path) {
  final db = sqlite3.open(path, mode: OpenMode.readOnly);
  try {
    final check = db.select("PRAGMA quick_check").first.values.first;
    if (check != "ok") {
      throw StateError("$path is not a sound SQLite file: $check");
    }
    final version = db.select("PRAGMA user_version").first.values.first;
    if (version is int && version > StudioStore.schemaVersion) {
      throw StateError(
        "$path is of studio schema $version, newer than this Presentor's "
        "${StudioStore.schemaVersion}: upgrade Presentor to merge it",
      );
    }
  } on SqliteException catch (error) {
    throw StateError("$error");
  } finally {
    db.close();
  }
}

/// Brings the studio file at [path] to this Presentor's schema.
void _bringUp(String path) {
  final db = sqlite3.open(path, mode: OpenMode.readWrite);
  try {
    db
      ..execute(
        "PRAGMA busy_timeout = ${StudioStore.busyTimeout.inMilliseconds}",
      )
      ..select("PRAGMA journal_mode = DELETE");
    StudioStore.bringUp(db, path: path);
  } on StudioFileException catch (error) {
    throw StateError(error.message);
  } on SqliteException catch (error) {
    throw StateError("$error");
  } finally {
    db.close();
  }
}

/// The rows of one table on each side of a merge, by key, before the merge
/// changed any, with the columns of the merged table.
typedef _Sides = ({
  _Table table,
  Map<String, List<Object?>> base,
  Map<String, List<Object?>> ours,
  Map<String, List<Object?>> theirs,
});

/// One table as one side of a merge holds it.
class _Table {
  _Table(this.name, this.sql, this.columns, this.keys);

  final String name;
  final String sql;
  final List<_Column> columns;
  final List<String> keys;

  List<String> get names => [for (final column in columns) column.name];

  _Column? column(String name) =>
      columns.where((column) => column.name == name).firstOrNull;
}

class _Column {
  _Column(this.name, this.type, this.notNull, this.fallback);

  final String name;
  final String type;
  final bool notNull;
  final String? fallback;

  bool sameAs(_Column other) =>
      name == other.name &&
      type == other.type &&
      notNull == other.notNull &&
      fallback == other.fallback;

  String get definition => [
    _quote(name),
    if (type.isNotEmpty) type,
    if (notNull) "NOT NULL",
    if (fallback != null) "DEFAULT $fallback",
  ].join(" ");
}

class _Merge {
  _Merge(this.db, {required this.inner});

  final Database db;
  final bool inner;
  final conflicts = <StudioConflict>[];
  final _sides = <String, _Sides>{};

  void run() {
    final base = _tables(db, "base");
    final ours = _tables(db, "main");
    final theirs = _tables(db, "theirs");
    for (final name in {
      ...base.keys,
      ...ours.keys,
      ...theirs.keys,
    }.toList()..sort()) {
      if (name == StudioTable.conflicts.name) continue;
      _table(name, base[name], ours[name], theirs[name]);
    }
    _others();
    if (!inner) _links();
    if (inner || conflicts.isEmpty) return;
    db
      ..execute("DROP TABLE IF EXISTS main.${StudioTable.conflicts.name}")
      ..execute(StudioTable.conflicts.schema);
    for (final conflict in conflicts) {
      StudioStore.putConflict(db, conflict);
    }
  }

  /// Makes every row that no longer reads after the merge, with the rows
  /// it names, a conflict on the whole row, in place of any conflict on
  /// its values, and has the file hold ours of it and of the rows it names.
  void _links() {
    for (final problem in StudioStore.problemsIn(db)) {
      final described = StudioTable.called(problem.table);
      final sides = _sides[problem.table];
      if (described == null || described.noun == null || sides == null) {
        continue;
      }
      final key = jsonEncode(problem.key);
      conflicts.removeWhere(
        (conflict) =>
            conflict.table == problem.table && jsonEncode(conflict.key) == key,
      );
      conflicts.add(
        _conflict(sides.table, key, null, (
          sides.base[key],
          sides.ours[key],
          sides.theirs[key],
        )),
      );
      _holdOurs(sides, key);
      final ours = sides.ours[key];
      if (ours == null) continue;
      for (final (target, named) in _named(described, sides.table, ours)) {
        _holdOurs(target, named);
      }
    }
    _keepNamed();
  }

  /// The rows, by table and key, that [row] of [table] names through a
  /// column of [described] that references another table.
  Iterable<(_Sides, String)> _named(
    StudioTable described,
    _Table table,
    List<Object?> row,
  ) sync* {
    for (final column in described.columns) {
      final target = _sides[column.references];
      final at = table.names.indexOf(column.columnName);
      if (target == null || at < 0) continue;
      yield (target, jsonEncode([row[at]]));
    }
  }

  /// Keeps in the merged file every row a side of a conflicting row names,
  /// such as the sound of a clip one side removed, so a command that takes
  /// that side finds it; the store drops it again once no clip plays it.
  void _keepNamed() {
    for (final conflict in conflicts) {
      final described = StudioTable.called(conflict.table);
      final sides = _sides[conflict.table];
      if (described == null || sides == null) continue;
      final key = jsonEncode(conflict.key);
      for (final row in [sides.ours[key], sides.theirs[key]]) {
        if (row == null) continue;
        for (final (target, named) in _named(described, sides.table, row)) {
          if (_holds(target.table, named)) continue;
          final kept = target.ours[named] ?? target.theirs[named];
          if (kept == null) continue;
          _insertRow(target.table, kept);
        }
      }
    }
  }

  bool _holds(_Table table, String key) => db
      .select(
        "SELECT 1 FROM main.${_quote(table.name)} "
        "WHERE ${_where(table.keys, key)}",
      )
      .isNotEmpty;

  /// Writes ours of the row [key] of the table of [sides] into the merged
  /// file, or removes the row where ours has none.
  void _holdOurs(_Sides sides, String key) {
    final table = "main.${_quote(sides.table.name)}";
    final ours = sides.ours[key];
    db.execute("DELETE FROM $table WHERE ${_where(sides.table.keys, key)}");
    if (ours == null) return;
    _insertRow(sides.table, ours);
  }

  void _insertRow(_Table table, List<Object?> row) {
    final columns = table.names;
    db.execute(
      "INSERT INTO main.${_quote(table.name)} "
      "(${columns.map(_quote).join(", ")}) "
      "VALUES (${List.filled(columns.length, "?").join(", ")})",
      row,
    );
  }

  void _schemaConflict(String name, String base, String ours, String theirs) {
    conflicts.add(
      StudioConflict.schema(
        "table $name",
        base: base,
        ours: ours,
        theirs: theirs,
      ),
    );
  }

  void _table(String name, _Table? base, _Table? ours, _Table? theirs) {
    if (ours == null && theirs == null) return;
    if (ours == null || theirs == null) {
      if (base == null && ours == null) {
        db
          ..execute(theirs!.sql)
          ..execute(
            "INSERT INTO main.${_quote(name)} SELECT * FROM theirs.${_quote(name)}",
          );
        return;
      }
      if (base == null) return;
      _schemaConflict(
        name,
        base.sql,
        ours?.sql ?? "(dropped)",
        theirs?.sql ?? "(dropped)",
      );
      return;
    }
    final added = _addedColumns(base, ours, theirs);
    if (added == null) {
      _schemaConflict(name, base?.sql ?? "(no table)", ours.sql, theirs.sql);
      return;
    }
    for (final column in added) {
      db.execute(
        "ALTER TABLE main.${_quote(name)} ADD COLUMN ${column.definition}",
      );
    }
    _rows(_tables(db, "main")[name]!, base, theirs);
  }

  /// The columns theirs added that ours lacks, or null when the two sides
  /// changed the table in another way than adding columns at its end.
  List<_Column>? _addedColumns(_Table? base, _Table ours, _Table theirs) {
    if (ours.keys.join("\n") != theirs.keys.join("\n")) return null;
    if (base == null) return ours.sql == theirs.sql ? const [] : null;
    bool extendsBase(_Table side) {
      if (side.columns.length < base.columns.length) return false;
      for (var index = 0; index < base.columns.length; index++) {
        if (!side.columns[index].sameAs(base.columns[index])) return false;
      }
      return side.columns.length > base.columns.length || side.sql == base.sql;
    }

    if (!extendsBase(ours) || !extendsBase(theirs)) return null;
    final added = <_Column>[];
    for (final column in theirs.columns.skip(base.columns.length)) {
      final mine = ours.column(column.name);
      if (mine == null) {
        added.add(column);
        continue;
      }
      if (!mine.sameAs(column)) return null;
    }
    return added;
  }

  void _rows(_Table merged, _Table? base, _Table theirs) {
    final columns = merged.names;
    final fill = [
      for (final column in merged.columns)
        if (column.fallback case final fallback?)
          db.select("SELECT $fallback").first.values.first
        else
          null,
    ];
    final b = _read(db, "base", base, columns, fill);
    final o = _read(db, "main", merged, columns, fill);
    final t = _read(db, "theirs", theirs, columns, fill);
    _sides[merged.name] = (table: merged, base: b, ours: o, theirs: t);
    final facts = StudioTable.called(merged.name)?.facts ?? false;
    final table = "main.${_quote(merged.name)}";
    final list = columns.map(_quote).join(", ");
    final slots = List.filled(columns.length, "?").join(", ");
    for (final key in {...b.keys, ...o.keys, ...t.keys}) {
      final (bv, ov, tv) = (b[key], o[key], t[key]);
      if (_sameRow(ov, tv) || _sameRow(tv, bv)) continue;
      final where = _where(merged.keys, key);
      if (_sameRow(ov, bv)) {
        if (tv == null) {
          db.execute("DELETE FROM $table WHERE $where");
        } else if (ov == null) {
          db.execute("INSERT INTO $table ($list) VALUES ($slots)", tv);
        } else {
          db.execute(
            "UPDATE $table SET ${[for (final c in columns) "${_quote(c)} = ?"].join(", ")} WHERE $where",
            tv,
          );
        }
        continue;
      }
      if (facts) continue;
      if (bv == null || ov == null || tv == null) {
        if (inner) {
          final values = jsonDecode(key) as List;
          db.execute("INSERT OR REPLACE INTO $table ($list) VALUES ($slots)", [
            for (final column in columns)
              if (merged.keys.contains(column))
                values[merged.keys.indexOf(column)]
              else
                studioConflictMarker,
          ]);
        }
        conflicts.add(_conflict(merged, key, null, (bv, ov, tv)));
        continue;
      }
      for (var index = 0; index < columns.length; index++) {
        if (_same(ov[index], tv[index]) || _same(tv[index], bv[index])) {
          continue;
        }
        final column = _quote(columns[index]);
        if (_same(ov[index], bv[index])) {
          db.execute("UPDATE $table SET $column = ? WHERE $where", [tv[index]]);
          continue;
        }
        if (inner) {
          db.execute("UPDATE $table SET $column = ? WHERE $where", [
            studioConflictMarker,
          ]);
        }
        conflicts.add(_conflict(merged, key, columns[index], (bv, ov, tv)));
      }
    }
  }

  /// The conflict on [column] of the row [key] of [table], or on the whole
  /// row without a column, from its [rows] on each side (base, ours,
  /// theirs), by its table, row key and column, with each side's value, or
  /// for a whole row its values by column.
  StudioConflict _conflict(
    _Table table,
    String key,
    String? column,
    (List<Object?>?, List<Object?>?, List<Object?>?) rows,
  ) {
    final values = (jsonDecode(key) as List).cast<Object?>();
    final names = table.names;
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

  /// Indexes, views and triggers: one added on one side is added, any
  /// other difference is a conflict.
  void _others() {
    Map<String, String> of(String side) => {
      for (final row in db.select(
        "SELECT type || ' ' || name AS id, sql FROM $side.sqlite_master "
        "WHERE type != 'table' AND sql IS NOT NULL",
      ))
        row["id"] as String: row["sql"] as String,
    };
    final (b, o, t) = (of("base"), of("main"), of("theirs"));
    for (final id in {...b.keys, ...o.keys, ...t.keys}) {
      if (o[id] == t[id] || t[id] == b[id]) continue;
      if (o[id] == null && b[id] == null) {
        db.execute(t[id]!);
        continue;
      }
      conflicts.add(
        StudioConflict.schema(
          id,
          base: b[id] ?? StudioConflict.absent,
          ours: o[id] ?? StudioConflict.absent,
          theirs: t[id] ?? StudioConflict.absent,
        ),
      );
    }
  }
}

Map<String, _Table> _tables(Database db, String side) => {
  for (final row in db.select(
    "SELECT name, sql FROM $side.sqlite_master "
    "WHERE type = 'table' AND name NOT LIKE 'sqlite_%' ORDER BY name",
  ))
    row["name"] as String: _tableOf(
      db,
      side,
      row["name"] as String,
      row["sql"] as String,
    ),
};

_Table _tableOf(Database db, String side, String name, String sql) {
  final info = db.select("SELECT * FROM pragma_table_info(?, ?) ORDER BY cid", [
    name,
    side,
  ]);
  final keyed = info.where((column) => (column["pk"] as int) > 0).toList()
    ..sort((a, b) => (a["pk"] as int).compareTo(b["pk"] as int));
  return _Table(
    name,
    sql,
    [
      for (final column in info)
        _Column(
          column["name"] as String,
          column["type"] as String,
          column["notnull"] == 1,
          column["dflt_value"] as String?,
        ),
    ],
    keyed.isEmpty
        ? const ["rowid"]
        : [for (final column in keyed) column["name"] as String],
  );
}

/// The rows of [table] on [side] by their primary key as JSON, with
/// [columns] in that order; a column the side lacks reads as its default
/// from [fill].
Map<String, List<Object?>> _read(
  Database db,
  String side,
  _Table? table,
  List<String> columns,
  List<Object?> fill,
) {
  if (table == null) return const {};
  final picks = [
    for (var index = 0; index < columns.length; index++)
      if (table.names.contains(columns[index]))
        _quote(columns[index])
      else
        _literal(fill[index]),
  ];
  return {
    for (final row in db.select(
      "SELECT json_array(${table.keys.map(_quote).join(", ")}) AS k, "
      "${picks.join(", ")} FROM $side.${_quote(table.name)}",
    ))
      row["k"] as String: row.values.skip(1).toList(),
  };
}

/// [words] as one command line for a POSIX shell: each word that holds
/// anything but letters, digits and `_@%+=:,./-` in single quotes, so a
/// key with a space stays one word and a value such as `$(...)` is never
/// run.
String shellCommand(List<String> words) => [
  for (final word in words)
    if (word.isNotEmpty && _plainWord.hasMatch(word))
      word
    else
      "'${word.replaceAll("'", r"'\''")}'",
].join(" ");

final _plainWord = RegExp(r"^[A-Za-z0-9_@%+=:,./-]+$");

String _quote(String name) => '"${name.replaceAll('"', '""')}"';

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

String _where(List<String> keys, String key) {
  final values = jsonDecode(key) as List;
  return [
    for (var index = 0; index < keys.length; index++)
      "${_quote(keys[index])} = ${_literal(values[index])}",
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
      "merged; it holds your side.",
    );
    return 2;
  }
  if (inner || conflicts.isEmpty) return 0;
  stderr.write(conflicts.reportIn(_talkOf(path), path));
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

/// What the clean filter gives git to store of the file at [path]: its
/// bytes read under a shared lock ([studioCleanCopy]), or [sent], what git
/// sent, when the file is no SQLite file, such as a file of that name that
/// is not a studio file.
///
/// Throws the [SqliteException] when a studio file cannot be copied, such
/// as when a writer holds its lock past [busyTimeout], so the filter fails
/// and git says so instead of storing a copy that may be halfway written.
List<int> studioClean(String path, List<int> sent, {Duration? busyTimeout}) {
  try {
    return studioCleanCopy(path, busyTimeout: busyTimeout);
  } on SqliteException catch (error) {
    if (error.resultCode != _notADatabase) rethrow;
    return sent;
  }
}

/// SQLITE_NOTADB: the file is no SQLite file.
const _notADatabase = 26;

/// The bytes of the studio file at [path], read while holding a SQLite
/// shared lock, so no writer can be halfway through a transaction, waiting
/// [busyTimeout] for one ([StudioStore.busyTimeout] when not given).
Uint8List studioCleanCopy(String path, {Duration? busyTimeout}) {
  final wait = busyTimeout ?? StudioStore.busyTimeout;
  final db = sqlite3.open(path, mode: OpenMode.readWrite);
  try {
    db
      ..execute("PRAGMA busy_timeout = ${wait.inMilliseconds}")
      ..execute("BEGIN")
      ..select("SELECT count(*) FROM sqlite_master");
    final bytes = File(path).readAsBytesSync();
    db.execute("COMMIT");
    return bytes;
  } finally {
    db.close();
  }
}

/// Sorted lines of every row of the studio file at [path], one per cell:
/// `table key column value`, after a `schema` line per table, index, view
/// and trigger. What `git diff` and `git log -p` show of it.
String studioLines(String path) {
  final db = sqlite3.open(path, mode: OpenMode.readOnly);
  try {
    final lines = [
      for (final row in db.select(
        "SELECT sql FROM sqlite_master WHERE sql IS NOT NULL ORDER BY type, name",
      ))
        "schema ${row["sql"]}",
    ];
    for (final table in _tables(db, "main").values) {
      final rows = _read(
        db,
        "main",
        table,
        table.names,
        List.filled(table.columns.length, null),
      );
      for (final key in rows.keys.toList()..sort()) {
        for (final (index, column) in table.names.indexed) {
          if (table.keys.contains(column)) continue;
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
