import "dart:async";
import "dart:io";
import "dart:isolate";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/studio/studio_git.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:sqlite3/sqlite3.dart";
import "package:test/test.dart";

const _schema = """
CREATE TABLE holds (key TEXT PRIMARY KEY NOT NULL, ms INTEGER NOT NULL);
CREATE TABLE beats (key TEXT PRIMARY KEY NOT NULL, ms INTEGER NOT NULL);
CREATE TABLE clips (id TEXT PRIMARY KEY, file TEXT NOT NULL, start_ms INT NOT NULL, trim_ms INT NOT NULL);
INSERT INTO holds VALUES ('S1', 1000), ('S2', 2000), ('S3', 3000), ('S4', 4000);
INSERT INTO beats VALUES ('B1', 100);
INSERT INTO clips VALUES ('c1', 'a.mov', 0, 0), ('c2', 'b.mov', 500, 10);
""";

const _holds = ["S1|1000", "S2|2000", "S3|3000", "S4|4000"];

void main() {
  late Directory folder;
  String at(String name) => p.join(folder.path, name);

  setUp(() => folder = Directory.systemTemp.createTempSync("studio_git"));
  tearDown(() => folder.deleteSync(recursive: true));

  void sql(String path, String statements) {
    final db = sqlite3.open(path)..execute("PRAGMA journal_mode = DELETE");
    try {
      db.execute(statements);
    } finally {
      db.close();
    }
  }

  /// Makes base, ours and theirs from the schema, with [ours] and [theirs]
  /// run on their copies.
  void sides(String ours, String theirs) {
    for (final side in ["base.db", "ours.db", "theirs.db"]) {
      if (File(at(side)).existsSync()) File(at(side)).deleteSync();
    }
    sql(at("base.db"), _schema);
    File(at("base.db")).copySync(at("ours.db"));
    File(at("base.db")).copySync(at("theirs.db"));
    sql(at("ours.db"), ours);
    sql(at("theirs.db"), theirs);
  }

  List<StudioConflict> merge({bool inner = false}) => mergeStudio(
    base: at("base.db"),
    ours: at("ours.db"),
    theirs: at("theirs.db"),
    inner: inner,
    talk: "intro",
  );

  group("row three way merge cases", () {
    final cases = <(String, String, String, Map<String, List<String>>, bool)>[
      (
        "different keys",
        "UPDATE holds SET ms = 1100 WHERE key = 'S1'",
        "UPDATE holds SET ms = 3300 WHERE key = 'S3'",
        {
          "holds": ["S1|1100", "S2|2000", "S3|3300", "S4|4000"],
        },
        false,
      ),
      (
        "neighbouring keys",
        "UPDATE holds SET ms = 1100 WHERE key = 'S1'",
        "UPDATE holds SET ms = 2200 WHERE key = 'S2'",
        {
          "holds": ["S1|1100", "S2|2200", "S3|3000", "S4|4000"],
        },
        false,
      ),
      (
        "same key, different values",
        "UPDATE holds SET ms = 1100 WHERE key = 'S1'",
        "UPDATE holds SET ms = 1200 WHERE key = 'S1'",
        {
          "holds": ["S1|1100", "S2|2000", "S3|3000", "S4|4000"],
        },
        true,
      ),
      (
        "same key, same value",
        "UPDATE holds SET ms = 1100 WHERE key = 'S1'",
        "UPDATE holds SET ms = 1100 WHERE key = 'S1'",
        {
          "holds": ["S1|1100", "S2|2000", "S3|3000", "S4|4000"],
        },
        false,
      ),
      (
        "ours changes, theirs deletes",
        "UPDATE holds SET ms = 2200 WHERE key = 'S2'",
        "DELETE FROM holds WHERE key = 'S2'",
        {
          "holds": ["S1|1000", "S2|2200", "S3|3000", "S4|4000"],
        },
        true,
      ),
      (
        "ours deletes, theirs changes",
        "DELETE FROM holds WHERE key = 'S2'",
        "UPDATE holds SET ms = 2200 WHERE key = 'S2'",
        {
          "holds": ["S1|1000", "S3|3000", "S4|4000"],
        },
        true,
      ),
      (
        "both delete",
        "DELETE FROM holds WHERE key = 'S2'",
        "DELETE FROM holds WHERE key = 'S2'",
        {
          "holds": ["S1|1000", "S3|3000", "S4|4000"],
        },
        false,
      ),
      (
        "theirs deletes",
        "UPDATE beats SET ms = 150",
        "DELETE FROM holds WHERE key = 'S2'",
        {
          "holds": ["S1|1000", "S3|3000", "S4|4000"],
          "beats": ["B1|150"],
        },
        false,
      ),
      (
        "both add different keys",
        "INSERT INTO holds VALUES ('S5', 5000)",
        "INSERT INTO holds VALUES ('S6', 6000)",
        {
          "holds": [..._holds, "S5|5000", "S6|6000"],
        },
        false,
      ),
      (
        "both add the same key differently",
        "INSERT INTO holds VALUES ('S5', 5000)",
        "INSERT INTO holds VALUES ('S5', 5500)",
        {
          "holds": [..._holds, "S5|5000"],
        },
        true,
      ),
      (
        "both add the same key alike",
        "INSERT INTO holds VALUES ('S5', 5000)",
        "INSERT INTO holds VALUES ('S5', 5000)",
        {
          "holds": [..._holds, "S5|5000"],
        },
        false,
      ),
      (
        "different tables",
        "UPDATE holds SET ms = 1100 WHERE key = 'S1'",
        "UPDATE beats SET ms = 150 WHERE key = 'B1'",
        {
          "holds": ["S1|1100", "S2|2000", "S3|3000", "S4|4000"],
          "beats": ["B1|150"],
        },
        false,
      ),
      (
        "ours changes and reverts",
        "UPDATE holds SET ms = 1100 WHERE key = 'S1'; "
            "UPDATE holds SET ms = 1000 WHERE key = 'S1'",
        "UPDATE holds SET ms = 1200 WHERE key = 'S1'",
        {
          "holds": ["S1|1200", "S2|2000", "S3|3000", "S4|4000"],
        },
        false,
      ),
      (
        "theirs adds a table",
        "UPDATE holds SET ms = 1100 WHERE key = 'S1'",
        "CREATE TABLE marks (key TEXT PRIMARY KEY NOT NULL, ms INTEGER NOT NULL); "
            "INSERT INTO marks VALUES ('B1@hit', 10)",
        {
          "holds": ["S1|1100", "S2|2000", "S3|3000", "S4|4000"],
          "marks": ["B1@hit|10"],
        },
        false,
      ),
      (
        "theirs adds a column",
        "UPDATE clips SET start_ms = 700 WHERE id = 'c2'; "
            "INSERT INTO clips VALUES ('c3', 'c.mov', 1, 2)",
        "ALTER TABLE clips ADD COLUMN note TEXT NOT NULL DEFAULT ''; "
            "UPDATE clips SET note = 'intro' WHERE id = 'c1'",
        {
          "clips": ["c1|a.mov|0|0|intro", "c2|b.mov|700|10|", "c3|c.mov|1|2|"],
        },
        false,
      ),
      (
        "ours adds a column",
        "ALTER TABLE clips ADD COLUMN note TEXT NOT NULL DEFAULT ''; "
            "UPDATE clips SET note = 'intro' WHERE id = 'c1'",
        "UPDATE clips SET start_ms = 700 WHERE id = 'c2'; "
            "INSERT INTO clips VALUES ('c3', 'c.mov', 1, 2)",
        {
          "clips": ["c1|a.mov|0|0|intro", "c2|b.mov|700|10|", "c3|c.mov|1|2|"],
        },
        false,
      ),
      (
        "both add a column differently",
        "ALTER TABLE clips ADD COLUMN note TEXT",
        "ALTER TABLE clips ADD COLUMN note INT",
        {
          "clips": ["c1|a.mov|0|0|null", "c2|b.mov|500|10|null"],
        },
        true,
      ),
      (
        "theirs drops a column",
        "UPDATE clips SET trim_ms = 5 WHERE id = 'c1'",
        "ALTER TABLE clips DROP COLUMN trim_ms",
        {
          "clips": ["c1|a.mov|0|5", "c2|b.mov|500|10"],
        },
        true,
      ),
      (
        "a value of another type",
        "CREATE TABLE meta (key TEXT PRIMARY KEY, v); "
            "INSERT INTO meta VALUES ('b', X'00FF'), ('r', 1.5), ('t', '1')",
        "CREATE TABLE meta (key TEXT PRIMARY KEY, v); "
            "INSERT INTO meta VALUES ('b', X'00FF'), ('r', 1.5), ('t', 1)",
        {
          "meta": ["b|[0, 255]", "r|1.5", "t|1"],
        },
        true,
      ),
    ];
    for (final (name, ours, theirs, expected, conflicts) in cases) {
      test(name, () {
        sides(ours, theirs);
        final found = merge();
        final merged = _rows(at("ours.db"));
        for (final MapEntry(key: table, value: rows) in expected.entries) {
          expect(
            merged[table],
            rows,
            reason: "$name: the merged $table should hold these rows",
          );
        }
        expect(
          found.isNotEmpty,
          conflicts,
          reason: conflicts
              ? "$name should be a conflict"
              : "$name should merge clean, but found ${found.map((c) => "${c.table} ${c.key} ${c.column}").join(", ")}",
        );
        expect(
          _pragma(at("ours.db"), "journal_mode"),
          "delete",
          reason: "the merged file should stay in rollback journal mode",
        );
        expect(
          _pragma(at("ours.db"), "integrity_check"),
          "ok",
          reason: "the merged file should be sound",
        );
      });
    }
  });

  test("column level merge", () {
    sides(
      "UPDATE clips SET start_ms = 700 WHERE id = 'c2'",
      "UPDATE clips SET trim_ms = 40 WHERE id = 'c2'",
    );
    expect(merge(), isEmpty, reason: "different columns of one row merge");
    expect(_rows(at("ours.db"))["clips"], [
      "c1|a.mov|0|0",
      "c2|b.mov|700|40",
    ], reason: "both columns' changes should be kept");

    sides(
      "UPDATE clips SET start_ms = 700, trim_ms = 20 WHERE id = 'c2'",
      "UPDATE clips SET start_ms = 800, file = 'B.mov' WHERE id = 'c2'; "
          "UPDATE holds SET ms = 4400 WHERE key = 'S4'",
    );
    final found = merge();
    expect(
      [
        for (final conflict in found)
          "${conflict.table} ${conflict.key} ${conflict.column}",
      ],
      ["clips c2 start_ms"],
      reason: "only the cell both changed differently should conflict",
    );
    expect(
      (found.single.base, found.single.ours, found.single.theirs),
      ("500", "700", "800"),
      reason: "the conflict should show base, ours and theirs",
    );
    final merged = _rows(at("ours.db"));
    expect(
      merged["clips"],
      ["c1|a.mov|0|0", "c2|B.mov|700|20"],
      reason: "the row should keep ours in the conflict and take theirs' file",
    );
    expect(merged["holds"], [
      "S1|1000",
      "S2|2000",
      "S3|3000",
      "S4|4400",
    ], reason: "a clean change in another table should still merge");
  });

  test("the merged file keeps the newer schema version", () {
    sides("PRAGMA user_version = 1", "PRAGMA user_version = 2");
    merge();
    expect(
      _pragma(at("ours.db"), "user_version"),
      2,
      reason: "tables theirs migrated to should be known as migrated",
    );
  });

  test("inner merge marks conflicting cells", () {
    sides(
      "UPDATE holds SET ms = 1100 WHERE key = 'S1'; "
          "DELETE FROM holds WHERE key = 'S2'; "
          "UPDATE holds SET ms = 3300 WHERE key = 'S3'",
      "UPDATE holds SET ms = 1200 WHERE key = 'S1'; "
          "UPDATE holds SET ms = 2200 WHERE key = 'S2'; "
          "UPDATE holds SET ms = 4400 WHERE key = 'S4'",
    );
    final found = merge(inner: true);
    expect(found, hasLength(2), reason: "S1 and S2 differ on both sides");
    expect(
      _rows(at("ours.db"))["holds"],
      [
        "S1|$studioConflictMarker",
        "S2|$studioConflictMarker",
        "S3|3300",
        "S4|4400",
      ],
      reason:
          "conflicting cells should hold the marker in the virtual base, "
          "so the outer merge sees both sides changed them",
    );
  });

  test("an outer merge over a marked base conflicts instead of picking", () {
    sides(
      "UPDATE holds SET ms = 1100 WHERE key = 'S1'",
      "UPDATE holds SET ms = 1200 WHERE key = 'S1'",
    );
    merge(inner: true);
    File(at("ours.db")).renameSync(at("virtual.db"));
    sql(at("x.db"), _schema);
    sql(at("x.db"), "UPDATE holds SET ms = 1200 WHERE key = 'S1'");
    sql(at("y.db"), _schema);
    sql(at("y.db"), "UPDATE holds SET ms = 1100 WHERE key = 'S1'");
    final found = mergeStudio(
      base: at("virtual.db"),
      ours: at("x.db"),
      theirs: at("y.db"),
    );
    expect(found.map((conflict) => conflict.key), [
      "S1",
    ], reason: "a criss cross merge must not take a side silently");
  });

  test("conflict report written and cleared", () {
    final talk = Directory(at("talks/intro"))..createSync(recursive: true);
    File(p.join(talk.path, "pubspec.yaml")).writeAsStringSync("name: intro\n");
    final db = p.join(talk.path, StudioStore.file);
    sides(
      "UPDATE holds SET ms = 1100 WHERE key = 'S1'; "
          "UPDATE holds SET ms = 2100 WHERE key = 'S2'",
      "UPDATE holds SET ms = 1200 WHERE key = 'S1'; "
          "DELETE FROM holds WHERE key = 'S2'",
    );
    File(at("ours.db")).copySync(db);
    final report = File(conflictsFileOf(db));

    final code = runStudioMerge(at("base.db"), db, at("theirs.db"), db);

    expect(code, isNot(0), reason: "a conflicted merge should fail for git");
    expect(report.existsSync(), isTrue, reason: "the report should be written");
    final text = report.readAsStringSync();
    for (final part in [
      "table holds  key S1  column ms",
      "base   1000",
      "ours   1100",
      "theirs 1200",
      "presentor studio set intro S1 1200ms",
      "presentor studio unset intro S2",
    ]) {
      expect(text, contains(part), reason: "the report should say $part");
    }

    resolveStudioConflicts(db, "S1");
    expect(
      report.readAsStringSync(),
      isNot(contains("key S1 ")),
      reason: "a resolved key should leave the report",
    );
    resolveStudioConflicts(db, "S2");
    expect(
      report.existsSync(),
      isFalse,
      reason: "the report should go once every conflict is resolved",
    );

    report.writeAsStringSync("stale");
    sides(
      "UPDATE holds SET ms = 1100 WHERE key = 'S1'",
      "UPDATE holds SET ms = 3300 WHERE key = 'S3'",
    );
    File(at("ours.db")).copySync(db);
    expect(
      runStudioMerge(at("base.db"), db, at("theirs.db"), db),
      0,
      reason: "a clean merge should succeed for git",
    );
    expect(
      report.existsSync(),
      isFalse,
      reason: "a clean merge should remove an old report",
    );
  });

  test("conflict commands quote keys and values for the shell", () {
    final pwned = at("pwned");
    sides(
      "UPDATE holds SET ms = 1100 WHERE key = 'S1'; "
          "UPDATE holds SET key = 'Intro/my title' WHERE key = 'S2'; "
          "UPDATE clips SET file = 'ours.mov' WHERE id = 'c1'",
      "UPDATE holds SET ms = 1200 WHERE key = 'S1'; "
          "UPDATE holds SET key = 'Intro/my title', ms = 2500 "
          "WHERE key = 'S2'; "
          "UPDATE clips SET file = '\$(touch $pwned)' WHERE id = 'c1'",
    );

    final conflicts = merge();

    final commands = {
      for (final conflict in conflicts) conflict.key: conflict.takeTheirs,
    };
    expect(_argv(commands["Intro/my title"]!), [
      "presentor",
      "studio",
      "set",
      "intro",
      "Intro/my title",
      "2500ms",
    ], reason: "a key with a space should stay one argument");
    final clip = _argv(commands["c1"]!);
    expect(
      File(pwned).existsSync(),
      isFalse,
      reason: "a value from the other branch must never run as shell",
    );
    expect(
      clip.last,
      contains("'\$(touch $pwned)'"),
      reason: "the value should reach sqlite3 as written",
    );
  });

  test("clean filter copies under a shared lock", () async {
    final path = at(StudioStore.file);
    sql(path, _schema);
    final writer = sqlite3.open(path)
      ..execute("PRAGMA busy_timeout = 5000")
      ..execute("BEGIN EXCLUSIVE")
      ..execute("UPDATE holds SET ms = 9000")
      ..execute("INSERT INTO holds VALUES ('S9', 9)");
    final copy = Isolate.run(() => studioCleanCopy(path));
    var done = false;
    unawaited(copy.then((_) => done = true));
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(
      done,
      isFalse,
      reason: "the copy should wait while a writer is halfway",
    );
    writer
      ..execute("COMMIT")
      ..close();

    final bytes = await copy;
    File(at("copy.db")).writeAsBytesSync(bytes);
    expect(_rows(at("copy.db"))["holds"], [
      "S1|9000",
      "S2|9000",
      "S3|9000",
      "S4|9000",
      "S9|9",
    ], reason: "the copy should hold the whole transaction once it committed");
  });

  test("textconv lines", () {
    final path = at(StudioStore.file);
    sql(path, _schema);
    final lines = studioLines(path).trimRight().split("\n");
    expect(lines.where((line) => line.startsWith("holds ")), [
      "holds S1 ms 1000",
      "holds S2 ms 2000",
      "holds S3 ms 3000",
      "holds S4 ms 4000",
    ], reason: "each cell should be one sorted table key column value line");
    expect(
      lines,
      contains("clips c2 file 'b.mov'"),
      reason: "text values should be quoted",
    );
    expect(
      lines.first,
      startsWith("schema "),
      reason: "the schema should come first",
    );
  });
}

Object? _pragma(String path, String name) {
  final db = sqlite3.open(path, mode: OpenMode.readOnly);
  try {
    return db.select("PRAGMA $name").first.values.first;
  } finally {
    db.close();
  }
}

Map<String, List<String>> _rows(String path) {
  final db = sqlite3.open(path, mode: OpenMode.readOnly);
  try {
    return {
      for (final table in db.select(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      ))
        table["name"] as String: [
          for (final row in db.select('SELECT * FROM "${table["name"]}"'))
            row.values.join("|"),
        ]..sort(),
    };
  } finally {
    db.close();
  }
}

/// The arguments a POSIX shell splits [command] into, without running it.
List<String> _argv(String command) {
  final result = Process.runSync("/bin/sh", [
    "-c",
    "set -- $command; for a; do printf '%s\\0' \"\$a\"; done",
  ]);
  final out = result.stdout as String;
  return out.split("\u0000")..removeLast();
}
