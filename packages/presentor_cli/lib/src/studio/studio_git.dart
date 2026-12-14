import "dart:convert";
import "dart:io";
import "dart:typed_data";

import "package:path/path.dart" as p;
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:sqlite3/sqlite3.dart";
import "package:yaml/yaml.dart";

/// What the virtual base of a criss cross merge holds in a cell both
/// merge bases changed differently, so the merge after it sees that both
/// sides changed the cell, as text conflict markers do.
const studioConflictMarker = "<<<presentor studio conflict>>>";

/// What a row that is not there shows in a conflict.
const _absent = "(no row)";

/// The setting of a conflict between the schemas of the two sides.
const _schema = "(schema)";

/// Merges the studio files [base], [ours] and [theirs] into [ours], per
/// table, per primary key and per column, and returns what both sides
/// changed differently, which it also stores in the conflicts table of
/// [ours] ([StudioStore.conflictsTable]): a cell of the settings table by
/// its key and setting with the values of each side, any other cell by its
/// row's key and `table.column` with the values as SQL text, and a schema
/// difference by its table and `(schema)`. `git merge --abort` then removes
/// them with the merged file, and a write of the cell resolves one.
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
/// Throws a [StateError], and leaves [ours] as it was, when a side is not a
/// sound SQLite file or the merged rows break a constraint.
List<StudioConflict> mergeStudio({
  required String base,
  required String ours,
  required String theirs,
  bool inner = false,
}) {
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
    if (inner || conflicts.isEmpty) return;
    db.execute(StudioStore.conflictsSchema);
    for (final conflict in conflicts) {
      db.execute(
        "INSERT OR REPLACE INTO main.${StudioStore.conflictsTable} "
        "(key, setting, base, ours, theirs) VALUES (?, ?, ?, ?, ?)",
        [
          conflict.key,
          conflict.setting,
          conflict.base,
          conflict.ours,
          conflict.theirs,
        ],
      );
    }
  }

  static int _max(int a, int b) => a > b ? a : b;

  void _schemaConflict(String name, String base, String ours, String theirs) {
    conflicts.add(
      StudioConflict(
        key: name,
        setting: _schema,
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
            null,
            (bv, ov, tv),
            (
              _showRow(columns, bv),
              _showRow(columns, ov),
              _showRow(columns, tv),
            ),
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
            (bv, ov, tv),
            (_literal(bv[index]), _literal(ov[index]), _literal(tv[index])),
          ),
        );
      }
    }
  }

  /// The conflict on [column] of the row [key] of [table], or on the whole
  /// row without a column, from its [rows] on each side (base, ours,
  /// theirs) and their [texts]: a cell of the settings table keeps its key,
  /// setting and values, any other its shown key, `table.column` and texts.
  StudioConflict _conflict(
    _Table table,
    String key,
    String? column,
    (List<Object?>?, List<Object?>?, List<Object?>?) rows,
    (String, String, String) texts,
  ) {
    if (table.name == StudioStore.settingsTable &&
        table.keys.join(",") == "key,setting") {
      final [cellKey as String, setting as String] = jsonDecode(key) as List;
      final at = table.names.indexOf("value");
      Object? value(List<Object?>? row) => row?[at];
      return StudioConflict(
        key: cellKey,
        setting: setting,
        base: value(rows.$1),
        ours: value(rows.$2),
        theirs: value(rows.$3),
      );
    }
    return StudioConflict(
      key: _showKey(key),
      setting: column == null ? table.name : "${table.name}.$column",
      base: texts.$1,
      ours: texts.$2,
      theirs: texts.$3,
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
        StudioConflict(
          key: id,
          setting: _schema,
          base: b[id] ?? _absent,
          ours: o[id] ?? _absent,
          theirs: t[id] ?? _absent,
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

String _showRow(List<String> columns, List<Object?>? row) => row == null
    ? _absent
    : [
        for (var index = 0; index < columns.length; index++)
          "${columns[index]}=${_literal(row[index])}",
      ].join(" ");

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
  stderr.write(studioConflictReport(_talkOf(path), path, conflicts));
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

/// The one command that takes their side of [conflict] in the studio file
/// at [path] of [talk], and the one that keeps ours; each resolves it.
///
/// For a value of a clip they are `presentor studio clip set` or `clip rm`
/// ([ClipField]). For a setting they are `presentor studio set` with the key and
/// `setting=value`, or `unset` with `key:setting`, which name the cell, so
/// they touch no other setting of the key; for anything
/// else, which needs a person, they say so and give the `sqlite3` command
/// that clears the conflict once it is fixed. Every word is quoted for a
/// POSIX shell ([shellCommand]).
({String takeTheirs, String keepOurs}) studioConflictCommands(
  String talk,
  String path,
  StudioConflict conflict,
) {
  if (_clipCommands(talk, path, conflict) case final commands?) {
    return commands;
  }
  final setting = StudioSetting.named(conflict.setting);
  if (setting == null) {
    final byHand = _byHand(conflict, path);
    return (takeTheirs: byHand, keepOurs: byHand);
  }
  String command(Object? stored) => switch (setting.value.load(stored)) {
    null => shellCommand([
      "presentor",
      "studio",
      "unset",
      talk,
      "${conflict.key}:${setting.name}",
    ]),
    final value => shellCommand([
      "presentor",
      "studio",
      "set",
      talk,
      conflict.key,
      "${setting.name}=${setting.value.show(value)}",
    ]),
  };
  return (
    takeTheirs: command(conflict.theirs),
    keepOurs: command(conflict.ours),
  );
}

/// The commands that resolve [conflict] on a clip of [talk], or null when
/// it is on no clip, or a side needs a hand.
///
/// A conflict on one value of a clip (`clips.<column>`, [ClipField]) is
/// resolved by `presentor studio clip set` with that side's value. One on
/// the whole clip, a removal against a change, keeps the file's side: a
/// side without the clip removes it (`clip rm`), and ours, which the file
/// holds, is written again by setting its gain. Their clip, which ours
/// removed, needs a hand.
({String takeTheirs, String keepOurs})? _clipCommands(
  String talk,
  String path,
  StudioConflict conflict,
) {
  final table = StudioStore.clipsTable;
  if (conflict.setting == table) {
    String? command(Object? row, {required bool ours}) {
      if (row == null || row == _absent) {
        return shellCommand([
          "presentor",
          "studio",
          "clip",
          "rm",
          talk,
          conflict.key,
        ]);
      }
      if (!ours) return null;
      final gain = RegExp(r"gain_db=(-?[0-9.]+)").firstMatch("$row")?[1];
      if (gain == null) return null;
      return shellCommand([
        "presentor",
        "studio",
        "clip",
        "set",
        talk,
        conflict.key,
        "gain=${ClipField.gain.showStored(num.parse(gain))}",
      ]);
    }

    final keepOurs = command(conflict.ours, ours: true);
    final takeTheirs = command(conflict.theirs, ours: false);
    if (keepOurs == null) return null;
    return (
      takeTheirs: takeTheirs ?? _byHand(conflict, path),
      keepOurs: keepOurs,
    );
  }
  if (!conflict.setting.startsWith("$table.")) return null;
  final field = ClipField.ofColumn(
    conflict.setting.substring(table.length + 1),
  );
  if (field == null) return null;
  String? command(Object? stored) {
    final shown = field.showStored(_fromLiteral(stored));
    if (shown == null) return null;
    return shellCommand([
      "presentor",
      "studio",
      "clip",
      "set",
      talk,
      conflict.key,
      "${field.word}=$shown",
    ]);
  }

  final takeTheirs = command(conflict.theirs);
  final keepOurs = command(conflict.ours);
  if (takeTheirs == null || keepOurs == null) return null;
  return (takeTheirs: takeTheirs, keepOurs: keepOurs);
}

/// What a person does to resolve [conflict] by hand in the studio file at
/// [path]: change it, then clear it with `sqlite3`.
String _byHand(StudioConflict conflict, String path) {
  final clear = shellCommand([
    "sqlite3",
    path,
    "DELETE FROM ${StudioStore.conflictsTable} WHERE key = "
        "${_literal(conflict.key)} AND setting = ${_literal(conflict.setting)}",
  ]);
  return "change it by hand, then $clear";
}

/// The value of [text], a value as SQL text ([_literal]), such as a
/// conflict on a table other than the settings keeps.
Object? _fromLiteral(Object? text) {
  if (text is! String || text == "NULL") return null;
  if (text.startsWith("'") && text.endsWith("'") && text.length >= 2) {
    return text.substring(1, text.length - 1).replaceAll("''", "'");
  }
  return int.tryParse(text) ?? double.tryParse(text);
}

/// The report of [conflicts] in the studio file at [path] of [talk]: per
/// conflict its key and setting, the base, our and their values, and the
/// one command that takes their side or keeps ours.
String studioConflictReport(
  String talk,
  String path,
  List<StudioConflict> conflicts,
) {
  final out = StringBuffer()
    ..writeln("CONFLICT in $path: both sides changed these differently.")
    ..writeln(
      "The file holds your side (ours), every clean change from theirs, and "
      "these conflicts in its ${StudioStore.conflictsTable} table.",
    )
    ..writeln();
  for (final conflict in conflicts) {
    final setting = StudioSetting.named(conflict.setting);
    String shown(Object? stored) =>
        switch ((stored, setting?.value.load(stored))) {
          (null, _) => _absent,
          (_, final Object value) => setting!.value.show(value),
          (final stored, null) => "$stored",
        };
    final commands = studioConflictCommands(talk, path, conflict);
    out
      ..writeln("${conflict.key}  ${conflict.setting}")
      ..writeln("  base   ${shown(conflict.base)}")
      ..writeln("  ours   ${shown(conflict.ours)}   (kept now)")
      ..writeln("  theirs ${shown(conflict.theirs)}")
      ..writeln("  take theirs: ${commands.takeTheirs}")
      ..writeln("  keep ours:   ${commands.keepOurs}")
      ..writeln();
  }
  out
    ..writeln(
      "Run one command per conflict; presentor studio check $talk fails "
      "until none are left.",
    )
    ..writeln("Then: ${shellCommand(["git", "add", path])} && git commit");
  return out.toString();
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
