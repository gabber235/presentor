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
/// has it ([StudioTable]), and returns every conflict that is open in the
/// result and was not open like that in ours: what both sides changed
/// differently, and what is open on the other side. They are stored in the
/// conflicts table of [ours] ([StudioConflict]): a value by its table, row
/// key and column, a whole row by its table and row key with the values of
/// each side by column. `git merge --abort` removes them with the merged
/// file.
///
/// Each side, and the base, is first given the tables and columns it lacks
/// ([StudioStore.bringUp]), so a file from before a new column merges with
/// one that has it.
///
/// A change, an added row or a removed row on one side is taken from that
/// side; the same change on both sides is taken once. Two different values
/// of one cell and a change against a removal are conflicts: the file keeps
/// our side there. What a side has open is part of what it holds, so a
/// conflict is merged like a value, by one rule ([Versions.meet]): it goes
/// only where a side chose, two different choices are open again, and a
/// value of a third branch comes beside those already open.
///
/// A table of facts ([StudioTable.facts]), the sounds,
/// whose row is the same on every branch that has it, never conflicts: the
/// file keeps ours. With [inner], the merge of two merge bases into the
/// virtual base of a criss cross merge, a conflicting cell holds
/// [studioConflictMarker] instead, so the merge after it cannot take a side
/// without a word.
///
/// Sounds only grow on a branch, so a merge removes one only when a side
/// pruned it (`presentor studio sound prune`); one the merged file still names
/// ([StudioRows.named]), such as the sound of a clip the other side added or
/// of a version that is open, stays. A row whose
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

typedef _Row = Map<String, Object?>;

/// What one side of a merge holds of one row: its values by column, or null
/// without the row, and the conflicts open on it by the column they are on,
/// empty for the whole row.
class _RowSide {
  const _RowSide(this.table, this.row, this.open);

  final StudioTable table;
  final _Row? row;
  final Map<String, StudioConflict> open;

  /// What it holds of the whole row.
  Versions get whole => Versions(row, open: open[""]?.versions ?? const []);

  /// What it holds of the whole row, for a merge from [base].
  Versions wholeSince(_RowSide base) => Versions(
    row,
    open: whole.open,
    isTouched:
        row != null &&
        {
          ...open.keys,
          ...base.open.keys,
        }.any((column) => column.isNotEmpty && !_isOpenAs(base, column)),
  );

  /// Whether the same versions of [column] are open as on [other].
  bool _isOpenAs(_RowSide other, String column) => Versions(
    null,
    open: at(column).open,
  ).sameAs(Versions(null, open: other.at(column).open));

  /// What it holds of [column].
  Versions at(String column) =>
      Versions(row?[column], open: open[column]?.versions ?? const []);

  bool sameAs(_RowSide other) =>
      whole.sameAs(other.whole) &&
      {...open.keys, ...other.open.keys}.every(
        (column) => column.isEmpty || at(column).sameAs(other.at(column)),
      );

  /// This side with what is open on its one value open on its row, where the
  /// row is that value ([StudioTable.only]).
  _RowSide get folded {
    final column = table.only?.columnName;
    final conflict = open[column];
    if (column == null || conflict == null) return this;
    final row = open[""];
    return _RowSide(table, this.row, {
      "": StudioConflict.between(
        [
          ...?row?.versions,
          ...conflict.versions.map(conflict.rowWith),
        ].distinct,
        table: table.name,
        key: conflict.key,
        base: row?.base ?? conflict.rowWith(conflict.base),
      ),
    });
  }
}

/// One row on each side of a merge.
typedef _Sides = ({_RowSide base, _RowSide ours, _RowSide theirs});

/// The rows of one table on each side of a merge, by key as JSON.
typedef _Rows = ({
  Map<String, _Row> base,
  Map<String, _Row> ours,
  Map<String, _Row> theirs,
});

/// The conflicts open on each side, by table, row key as JSON and column.
typedef _Open = Map<String, Map<String, Map<String, StudioConflict>>>;

class _Merge {
  _Merge(this.db, this.tables, {required this.inner});

  final Database db;

  /// The tables of the kind of file it merges.
  final List<StudioTable> tables;
  final bool inner;

  /// What the merge left open that ours did not have open like that.
  final conflicts = <StudioConflict>[];
  final _sides = <StudioTable, _Rows>{};
  final _mixed = <({StudioTable table, String key}), _Sides>{};
  late final _Open _baseOpen;
  late final _Open _oursOpen;
  late final _Open _theirsOpen;

  void run() {
    _baseOpen = _readOpen(_Side.base);
    _oursOpen = _readOpen(_Side.ours);
    _theirsOpen = _readOpen(_Side.theirs);
    for (final table in tables) {
      if (table == StudioTable.conflicts) continue;
      _rows(table);
    }
    _keepNamed();
    if (!inner) _unreadable();
    _keepNamed();
    conflicts.addAll([
      for (final conflict in StudioStore.rowsIn(db).conflicts)
        if (_oursOpen[conflict.table]?[_keyOf(conflict)]?[conflict.column ??
                ""] !=
            conflict)
          conflict,
    ]);
  }

  static String _keyOf(StudioConflict conflict) => jsonEncode(conflict.key);

  /// The conflicts open on [side]. One that does not read, or that is on a
  /// table this Presentor does not know, is no version anyone can be shown:
  /// ours stay as they are, and theirs come along.
  _Open _readOpen(_Side side) {
    final table = StudioTable.conflicts;
    final open = <String, Map<String, Map<String, StudioConflict>>>{};
    for (final MapEntry(:key, value: row) in _read(db, side, table).entries) {
      if (_conflictOf(row) case final conflict?) {
        ((open[conflict.table] ??= {})[_keyOf(conflict)] ??=
                {})[conflict.column ?? ""] =
            conflict;
        continue;
      }
      if (side != _Side.theirs) continue;
      final known = [
        _Side.base,
        _Side.ours,
      ].any((side) => _read(db, side, table).containsKey(key));
      if (!known) _insert(table, row);
    }
    return open;
  }

  StudioConflict? _conflictOf(_Row row) {
    try {
      final conflict = StudioConflict.ofRow(row);
      final known = tables.any((table) => table.name == conflict.table);
      return known ? conflict : null;
    } on FormatException {
      return null;
    }
  }

  /// Keeps every row the merged file names in another table
  /// ([StudioRows.named]), such as the sound of a clip or of a version that is
  /// still open, where a side removed it: what a prune on one side does to a
  /// sound the other side plays again.
  void _keepNamed() {
    final rows = StudioStore.rowsIn(db);
    for (final MapEntry(key: table, value: sides) in _sides.entries) {
      if (table.keys.length != 1) continue;
      for (final named in rows.named(table)) {
        if (rows.holds(table, [named])) continue;
        final key = jsonEncode([named]);
        final kept = sides.ours[key] ?? sides.theirs[key] ?? sides.base[key];
        if (kept != null) _insert(table, kept);
      }
    }
  }

  /// Makes every row of a table with commands that no longer reads after
  /// the merge of its values, such as a cut one side made past the end of the
  /// sound the other side chose, a conflict on the whole row, in place of any
  /// conflict on its values, and has the file hold ours of it.
  void _unreadable() {
    for (final problem in StudioStore.problemsIn(db)) {
      final table = StudioTable.called(problem.table);
      if (table == null || table.commands == null) continue;
      final row = (table: table, key: jsonEncode(problem.key));
      final sides = _mixed[row];
      if (sides == null) continue;
      for (final column in _names(table)) {
        _open(table, row.key, column, null);
      }
      _wholeRow(table, row.key, sides);
    }
  }

  void _insert(StudioTable table, _Row row) => db.execute(
    "INSERT OR REPLACE INTO main.${table.name} (${row.keys.join(", ")}) "
    "VALUES (${List.filled(row.length, "?").join(", ")})",
    row.values.toList(),
  );

  void _rows(StudioTable table) {
    final b = _read(db, _Side.base, table);
    final o = _read(db, _Side.ours, table);
    final t = _read(db, _Side.theirs, table);
    _sides[table] = (base: b, ours: o, theirs: t);
    _RowSide side(Map<String, _Row> rows, _Open open, String key) =>
        _RowSide(table, rows[key], open[table.name]?[key] ?? const {});
    for (final key in {
      ...b.keys,
      ...o.keys,
      ...t.keys,
      ...?_oursOpen[table.name]?.keys,
      ...?_theirsOpen[table.name]?.keys,
    }) {
      final sides = (
        base: side(b, _baseOpen, key),
        ours: side(o, _oursOpen, key),
        theirs: side(t, _theirsOpen, key),
      );
      final (:base, :ours, :theirs) = sides;
      if (ours.sameAs(theirs) || theirs.sameAs(base)) continue;
      if (ours.sameAs(base)) {
        _put(table, key, theirs.row);
        for (final column in {...ours.open.keys, ...theirs.open.keys}) {
          _open(table, key, column, theirs.open[column]);
        }
        continue;
      }
      if (table.facts) continue;
      if ([
        base,
        ours,
        theirs,
      ].any((side) => side.row == null || side.open.containsKey(""))) {
        _wholeRow(table, key, sides);
        continue;
      }
      _mixed[(table: table, key: key)] = sides;
      final merged = <String, Object?>{};
      for (final column in _names(table)) {
        final met = Versions.meet(
          base.at(column),
          ours.at(column),
          theirs.at(column),
          unknown: _isMarked,
        );
        merged[column] = inner && met.open.isNotEmpty
            ? studioConflictMarker
            : met.value;
        _settle(table, key, column, sides, met);
      }
      _put(table, key, merged);
    }
  }

  /// Merges the row [key] of [table] as one thing to choose, since a side has
  /// no row there, has the whole row open, or its values do not go together.
  /// What is open on one of its values stays open beside it, without what the
  /// other side chose against.
  void _wholeRow(StudioTable table, String key, _Sides sides) {
    final (:base, :ours, :theirs) = sides;
    final met = Versions.meet(
      base.folded.whole,
      ours.folded.wholeSince(base.folded),
      theirs.folded.wholeSince(base.folded),
      unknown: _isMarked,
    );
    final row = met.value as _Row?;
    final rows = [met.value, ...met.open].cast<_Row?>();
    final values = jsonDecode(key) as List;
    _put(
      table,
      key,
      inner && met.open.isNotEmpty
          ? {
              for (final column in _names(table)) column: studioConflictMarker,
              for (final (index, column) in table.keys.indexed)
                column.columnName: values[index],
            }
          : row,
    );
    _settle(table, key, "", sides, met);
    for (final column in {...ours.open.keys, ...theirs.open.keys}) {
      if (column.isEmpty) continue;
      if (column == table.only?.columnName) {
        _open(table, key, column, null);
        continue;
      }
      final left = Versions.openOn(
        base.at(column),
        ours.at(column),
        theirs.at(column),
      );
      final held = row?[column];
      final inRows = [
        for (final row in rows) ?row,
      ].map((row) => row[column]).toList();
      final isInRows = left.length < 2 && left.every(inRows.holds);
      final inUse = row != null || inRows.isEmpty ? [held] : inRows;
      _settle(
        table,
        key,
        column,
        sides,
        isInRows
            ? Versions(held)
            : Versions(
                held,
                open: [
                  for (final version in inUse)
                    if (left.length == 1 || left.holds(version)) version,
                  ...left,
                ].distinct,
              ),
      );
    }
  }

  /// Has the file hold what [met] has open on [column] of the row [key].
  void _settle(
    StudioTable table,
    String key,
    String column,
    _Sides sides,
    Versions met,
  ) {
    final (:base, :ours, :theirs) = sides;
    final known = ours.open[column];
    if (met.open.isEmpty) return _open(table, key, column, null);
    final held = column.isEmpty ? ours.whole : ours.at(column);
    if (known != null && met.sameAs(held)) {
      return _open(table, key, column, known);
    }
    final before = column.isEmpty ? base.row : base.row?[column];
    _open(
      table,
      key,
      column,
      StudioConflict.between(
        met.open,
        table: table.name,
        key: (jsonDecode(key) as List).cast<Object?>(),
        column: column.isEmpty ? null : column,
        base: switch (known ?? theirs.open[column]) {
          final conflict? => conflict.base,
          null when _isMarked(before) => null,
          null => before,
        },
      ),
    );
  }

  /// Has the conflicts table hold [conflict] for [column] of the row [key] of
  /// [table], or none.
  void _open(
    StudioTable table,
    String key,
    String column,
    StudioConflict? conflict,
  ) {
    if (conflict != null) return StudioStore.putConflict(db, conflict);
    db.execute(
      "DELETE FROM main.${StudioTable.conflicts.name} WHERE "
      "${[for (final column in StudioTable.conflicts.keys) "${column.columnName} = ?"].join(" AND ")}",
      [table.name, key, column],
    );
  }

  /// Has [table] hold [row] under [key], or no row.
  void _put(StudioTable table, String key, _Row? row) {
    if (row != null) return _insert(table, row);
    db.execute("DELETE FROM main.${table.name} WHERE ${_where(table, key)}");
  }

  /// Whether [version] holds a mark in place of a value.
  static bool _isMarked(Object? version) => switch (version) {
    final _Row row => row.containsValue(studioConflictMarker),
    _ => version == studioConflictMarker,
  };
}

List<String> _names(StudioTable table) => [
  for (final column in table.columns) column.columnName,
];

/// The rows of [table] on [side] by their primary key as JSON, each by its
/// described columns.
Map<String, _Row> _read(Database db, _Side side, StudioTable table) =>
    _readIn(db, side.schema, table, _names(table));

Map<String, _Row> _readIn(
  Database db,
  String schema,
  StudioTable table,
  List<String> columns,
) => {
  for (final row in db.select(
    "SELECT ${columns.join(", ")} FROM $schema.${table.name}",
  ))
    jsonEncode([for (final key in table.keys) row[key.columnName]]): {
      for (final column in columns) column: row[column],
    },
};

String _literal(Object? value) => switch (value) {
  null => "NULL",
  int() || double() => "$value",
  String() => "'${value.replaceAll("'", "''")}'",
  Uint8List() =>
    "X'${value.map((byte) => byte.toRadixString(16).padLeft(2, "0")).join()}'",
  _ => throw StateError("No SQL value: $value"),
};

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
  final talk = _talkOf(path);
  final rows = StudioStore.read(ours, (store) => store.rows);
  final fromRoot = p.isRelative(path) ? ":/$path" : path;
  stderr.write(
    [
      for (final conflict in conflicts)
        (
          conflict,
          conflict.commandsIn(talk, fromRoot, rows: rows, hasTheirs: true),
        ),
    ].reportIn(
      talk,
      path,
      GitMeeting.of(p.dirname(p.absolute(path)), driving: true),
      rows: rows,
      gitPath: fromRoot,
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
        for (final column in columns) {
          if (keys.contains(column)) continue;
          lines.add(
            "${table.name} ${_showKey(key)} $column ${_literal(rows[key]![column])}",
          );
        }
      }
    }
    return "${lines.join("\n")}\n";
  } finally {
    db.close();
  }
}
