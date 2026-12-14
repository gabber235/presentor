// How git merges, adds and diffs a talk's studio file: a three way row
// merge driver, a clean filter that copies the file under a lock, and a
// text view of its rows. `presentor studio merge`, `merge-inner`, `clean`
// and `textconv` run these; studio_git_setup.dart wires them into git.

import "dart:convert";
import "dart:io";
import "dart:typed_data";

import "package:path/path.dart" as p;
import "package:presentor_studio/presentor_studio.dart";
import "package:sqlite3/sqlite3.dart";
import "package:yaml/yaml.dart";

/// One cell, row or table that both sides of a merge changed differently.
class StudioConflict {
  /// Creates the conflict on [column] of the row [key] of [table], with the
  /// values of the [base], [ours] and [theirs] sides as text, and the
  /// commands that take their side or keep ours.
  const StudioConflict({
    required this.table,
    required this.key,
    required this.column,
    required this.base,
    required this.ours,
    required this.theirs,
    required this.takeTheirs,
    required this.keepOurs,
  });

  /// The table, or `(schema)` for an index, view or trigger.
  final String table;

  /// The row's primary key, or `(table)` for the whole table.
  final String key;

  /// The column, `(row)` for a whole row, `(schema)` for the table.
  final String column;

  /// The value in the merge base.
  final String base;

  /// The value on our side, which the merged file keeps.
  final String ours;

  /// The value on their side.
  final String theirs;

  /// The one command that takes their side.
  final String takeTheirs;

  /// The one command that keeps our side and clears the conflict.
  final String keepOurs;
}

/// What the virtual base of a criss cross merge holds in a cell both
/// merge bases changed differently, so the merge after it sees that both
/// sides changed the cell, as text conflict markers do.
const studioConflictMarker = "<<<presentor studio conflict>>>";

/// What a row that is not there shows in a conflict.
const _absent = "(no row)";

/// Merges the studio files [base], [ours] and [theirs] into [ours], per
/// table, per primary key and per column, and returns what both sides
/// changed differently.
///
/// A change, an added row or a removed row on one side is taken from that
/// side; the same change on both sides is taken once. Two different values
/// of one cell, a change against a removal, and a schema change other than
/// an added table or an added column are conflicts: the file keeps our
/// side there. With [inner], the merge of two merge bases into the virtual
/// base of a criss cross merge, a conflicting cell holds
/// [studioConflictMarker] instead, so the merge after it cannot take a
/// side without a word. The merged file keeps the newer schema version of
/// the two sides.
///
/// [talk] and [path] name the talk and the file in the commands that
/// resolve a conflict. Throws a [StateError], and leaves [ours] as it was,
/// when a side is not a sound SQLite file or the merged rows break a
/// constraint.
List<StudioConflict> mergeStudio({
  required String base,
  required String ours,
  required String theirs,
  bool inner = false,
  String talk = "<talk>",
  String? path,
}) {
  final db = sqlite3.open(ours, mode: OpenMode.readWrite);
  try {
    db
      ..execute("PRAGMA busy_timeout = 10000")
      ..select("PRAGMA journal_mode = DELETE")
      ..execute("ATTACH ? AS base", [base])
      ..execute("ATTACH ? AS theirs", [theirs]);
    for (final side in ["main", "base", "theirs"]) {
      final check = db.select("PRAGMA $side.integrity_check").first.values;
      if (check.first != "ok") {
        throw StateError("$side is not a sound SQLite file: ${check.first}");
      }
    }
    final merge = _Merge(db, inner: inner, talk: talk, path: path ?? ours);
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
  _Merge(
    this.db, {
    required this.inner,
    required this.talk,
    required this.path,
  });

  final Database db;
  final bool inner;
  final String talk;
  final String path;
  final conflicts = <StudioConflict>[];

  void run() {
    final base = _tables(db, "base");
    final ours = _tables(db, "main");
    final theirs = _tables(db, "theirs");
    for (final name in {
      ...base.keys,
      ...ours.keys,
      ...theirs.keys,
    }.toList()..sort()) {
      _table(name, base[name], ours[name], theirs[name]);
    }
    _others();
    final versions = [
      for (final side in ["main", "theirs"])
        db.select("PRAGMA $side.user_version").first.values.first! as int,
    ];
    db.execute("PRAGMA main.user_version = ${versions.reduce(_max)}");
  }

  static int _max(int a, int b) => a > b ? a : b;

  void _schemaConflict(String name, String base, String ours, String theirs) {
    const fix = "rebuild the table by hand from both sides, then copy the rows";
    conflicts.add(
      StudioConflict(
        table: name,
        key: "(table)",
        column: "(schema)",
        base: base,
        ours: ours,
        theirs: theirs,
        takeTheirs: fix,
        keepOurs: fix,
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
        conflicts.add(
          _conflict(
            merged,
            key,
            "(row)",
            _showRow(columns, bv),
            _showRow(columns, ov),
            _showRow(columns, tv),
            ours: ov,
            theirs: tv,
          ),
        );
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
        conflicts.add(
          _conflict(
            merged,
            key,
            columns[index],
            _literal(bv[index]),
            _literal(ov[index]),
            _literal(tv[index]),
            ours: ov,
            theirs: tv,
          ),
        );
      }
    }
  }

  /// The conflict on [column] of the row [key] of [table], with the
  /// commands that take [theirs] or keep [ours]: `presentor studio set` and
  /// `unset` for a table of timings, SQL for any other table.
  StudioConflict _conflict(
    _Table table,
    String key,
    String column,
    String baseText,
    String oursText,
    String theirsText, {
    required List<Object?>? ours,
    required List<Object?>? theirs,
  }) {
    final shown = _showKey(key);
    final timings = StudioKind.values.any((kind) => kind.table == table.name);
    String command(List<Object?>? row) {
      if (timings) {
        if (row == null) {
          return shellCommand(["presentor", "studio", "unset", talk, shown]);
        }
        final ms = row[table.names.indexOf("ms")];
        return shellCommand([
          "presentor",
          "studio",
          "set",
          talk,
          shown,
          "${ms}ms",
        ]);
      }
      final where = _where(table.keys, key);
      final sql = row == null
          ? "DELETE FROM ${_quote(table.name)} WHERE $where"
          : "INSERT OR REPLACE INTO ${_quote(table.name)} "
                "(${table.names.map(_quote).join(", ")}) "
                "VALUES (${row.map(_literal).join(", ")})";
      return shellCommand(["sqlite3", path, sql]);
    }

    return StudioConflict(
      table: table.name,
      key: shown,
      column: column,
      base: baseText,
      ours: oursText,
      theirs: theirsText,
      takeTheirs: command(theirs),
      keepOurs: timings ? command(ours) : "(change nothing)",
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
      const fix = "keep one of the two by hand";
      conflicts.add(
        StudioConflict(
          table: "(schema)",
          key: id,
          column: "(sql)",
          base: b[id] ?? _absent,
          ours: o[id] ?? _absent,
          theirs: t[id] ?? _absent,
          takeTheirs: fix,
          keepOurs: fix,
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

/// A primary key as people read it: the value itself for a key of one
/// column, the JSON list for more.
String _showKey(String key) {
  final values = jsonDecode(key) as List;
  return values.length == 1 ? "${values.single}" : key;
}

String _showRow(List<String> columns, List<Object?>? row) => row == null
    ? _absent
    : [
        for (var index = 0; index < columns.length; index++)
          "${columns[index]}=${_literal(row[index])}",
      ].join(" ");

/// Runs the merge driver as git calls it: merges [base] and [theirs] into
/// [ours], the file git writes to [path], and returns the exit code for
/// git. A clean merge removes an old report next to [path]; a conflict
/// writes the report there ([conflictsFileOf]) and prints it. With
/// [inner], it merges two merge bases and writes no report.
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
      talk: _talkOf(path),
      path: path,
    );
  } on StateError catch (error) {
    stderr.writeln(
      "presentor studio: cannot merge $path (${error.message}). Nothing was "
      "merged; it holds your side.",
    );
    return 2;
  }
  if (inner) return 0;
  final report = File(conflictsFileOf(path));
  if (conflicts.isEmpty) {
    if (report.existsSync()) report.deleteSync();
    return 0;
  }
  final text = studioConflictReport(path, conflicts);
  stderr.write(text);
  report.writeAsStringSync(text);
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

/// The file the report of a conflicted merge of the studio file [path] is
/// written to, next to it.
String conflictsFileOf(String path) => "$path.conflicts.txt";

const _footer =
    "Run one command per conflict; each clears it from this report.";

/// The report of [conflicts] in the studio file at [path]: per conflict
/// its table, key and column, the base, our and their values, and the one
/// command that takes their side or keeps ours.
String studioConflictReport(String path, List<StudioConflict> conflicts) {
  final out = StringBuffer()
    ..writeln("CONFLICT in $path: both sides changed these differently.")
    ..writeln(
      "The file holds your side (ours) and every clean change from theirs.",
    )
    ..writeln();
  for (final conflict in conflicts) {
    out
      ..writeln(
        "table ${conflict.table}  key ${conflict.key}  column ${conflict.column}",
      )
      ..writeln("  base   ${conflict.base}")
      ..writeln("  ours   ${conflict.ours}   (kept now)")
      ..writeln("  theirs ${conflict.theirs}")
      ..writeln("  take theirs: ${conflict.takeTheirs}")
      ..writeln("  keep ours:   ${conflict.keepOurs}")
      ..writeln();
  }
  out
    ..writeln(_footer)
    ..writeln("Then: git add $path && git commit");
  return out.toString();
}

/// Clears the conflicts of [key] from the report next to the studio file
/// [path], as `presentor studio set` and `unset` do once they wrote it,
/// and removes the report once none are left.
void resolveStudioConflicts(String path, String key) {
  final report = File(conflictsFileOf(path));
  if (!report.existsSync()) return;
  final parts = report.readAsStringSync().split("\n\n");
  final kept = [
    for (final part in parts)
      if (!part.startsWith("table ") || !part.contains("  key $key  ")) part,
  ];
  if (!kept.any((part) => part.startsWith("table "))) {
    report.deleteSync();
    return;
  }
  report.writeAsStringSync(kept.join("\n\n"));
}

/// The bytes of the studio file at [path], read while holding a SQLite
/// shared lock, so no writer can be halfway through a transaction: what
/// the clean filter gives git to store.
Uint8List studioCleanCopy(String path) {
  final db = sqlite3.open(path, mode: OpenMode.readWrite);
  try {
    db
      ..execute("PRAGMA busy_timeout = 10000")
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
