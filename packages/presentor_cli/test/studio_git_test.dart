import "dart:async";
import "dart:convert";
import "dart:io";
import "dart:isolate";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/studio/studio_conflicts.dart";
import "package:presentor_cli/src/studio/studio_git.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:sqlite3/sqlite3.dart";
import "package:test/test.dart";

import "studio_test_files.dart";

final _hash = "a" * 64;

/// The rows every side starts from, in the described tables: four holds
/// and a beat length in the settings, and two clips of one sound.
final _seed =
    """
INSERT INTO settings VALUES ('S1', 'hold', 1000), ('S2', 'hold', 2000),
  ('S3', 'hold', 3000), ('S4', 'hold', 4000), ('B1', 'length', 100);
INSERT INTO sounds (hash, name, format, length_ms, start_ms, end_ms)
  VALUES ('$_hash', 'take', 'wav', 4000, 0, 4000);
INSERT INTO clips (id, key, track, sound, offset_ms, gain_db)
  VALUES ('c1', 'K/a', 'sound', '$_hash', 0, 0),
  ('c2', 'K/b', 'sound', '$_hash', 500, 10);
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

  /// Makes a studio file at [path] holding the rows of [_seed].
  void seed(String path) {
    StudioStore.create(path).close();
    sql(path, _seed);
  }

  /// Makes base, ours and theirs from [_seed], with [ours] and [theirs]
  /// run on their copies.
  void sides(String ours, String theirs) {
    for (final side in ["base.db", "ours.db", "theirs.db"]) {
      if (File(at(side)).existsSync()) File(at(side)).deleteSync();
    }
    seed(at("base.db"));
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
  );

  group("row three way merge cases", () {
    final cases = <(String, String, String, Map<String, List<String>>, bool)>[
      (
        "different keys",
        "UPDATE settings SET value = 1100 WHERE key = 'S1' AND setting = 'hold'",
        "UPDATE settings SET value = 3300 WHERE key = 'S3' AND setting = 'hold'",
        {
          "holds": ["S1|1100", "S2|2000", "S3|3300", "S4|4000"],
        },
        false,
      ),
      (
        "neighbouring keys",
        "UPDATE settings SET value = 1100 WHERE key = 'S1' AND setting = 'hold'",
        "UPDATE settings SET value = 2200 WHERE key = 'S2' AND setting = 'hold'",
        {
          "holds": ["S1|1100", "S2|2200", "S3|3000", "S4|4000"],
        },
        false,
      ),
      (
        "same key, different values",
        "UPDATE settings SET value = 1100 WHERE key = 'S1' AND setting = 'hold'",
        "UPDATE settings SET value = 1200 WHERE key = 'S1' AND setting = 'hold'",
        {
          "holds": ["S1|1100", "S2|2000", "S3|3000", "S4|4000"],
        },
        true,
      ),
      (
        "same key, same value",
        "UPDATE settings SET value = 1100 WHERE key = 'S1' AND setting = 'hold'",
        "UPDATE settings SET value = 1100 WHERE key = 'S1' AND setting = 'hold'",
        {
          "holds": ["S1|1100", "S2|2000", "S3|3000", "S4|4000"],
        },
        false,
      ),
      (
        "ours changes, theirs deletes",
        "UPDATE settings SET value = 2200 WHERE key = 'S2' AND setting = 'hold'",
        "DELETE FROM settings WHERE key = 'S2' AND setting = 'hold'",
        {
          "holds": ["S1|1000", "S2|2200", "S3|3000", "S4|4000"],
        },
        true,
      ),
      (
        "ours deletes, theirs changes",
        "DELETE FROM settings WHERE key = 'S2' AND setting = 'hold'",
        "UPDATE settings SET value = 2200 WHERE key = 'S2' AND setting = 'hold'",
        {
          "holds": ["S1|1000", "S3|3000", "S4|4000"],
        },
        true,
      ),
      (
        "both delete",
        "DELETE FROM settings WHERE key = 'S2' AND setting = 'hold'",
        "DELETE FROM settings WHERE key = 'S2' AND setting = 'hold'",
        {
          "holds": ["S1|1000", "S3|3000", "S4|4000"],
        },
        false,
      ),
      (
        "theirs deletes",
        "UPDATE settings SET value = 150 WHERE setting = 'length'",
        "DELETE FROM settings WHERE key = 'S2' AND setting = 'hold'",
        {
          "holds": ["S1|1000", "S3|3000", "S4|4000"],
          "beats": ["B1|150"],
        },
        false,
      ),
      (
        "both add different keys",
        "INSERT INTO settings VALUES ('S5', 'hold', 5000)",
        "INSERT INTO settings VALUES ('S6', 'hold', 6000)",
        {
          "holds": [..._holds, "S5|5000", "S6|6000"],
        },
        false,
      ),
      (
        "both add the same key differently",
        "INSERT INTO settings VALUES ('S5', 'hold', 5000)",
        "INSERT INTO settings VALUES ('S5', 'hold', 5500)",
        {
          "holds": [..._holds, "S5|5000"],
        },
        true,
      ),
      (
        "both add the same key alike",
        "INSERT INTO settings VALUES ('S5', 'hold', 5000)",
        "INSERT INTO settings VALUES ('S5', 'hold', 5000)",
        {
          "holds": [..._holds, "S5|5000"],
        },
        false,
      ),
      (
        "different tables",
        "UPDATE settings SET value = 1100 WHERE key = 'S1' AND setting = 'hold'",
        "UPDATE settings SET value = 150 WHERE setting = 'length'",
        {
          "holds": ["S1|1100", "S2|2000", "S3|3000", "S4|4000"],
          "beats": ["B1|150"],
        },
        false,
      ),
      (
        "ours changes and reverts",
        "UPDATE settings SET value = 1100 WHERE key = 'S1' AND setting = 'hold'; "
            "UPDATE settings SET value = 1000 WHERE key = 'S1' AND setting = 'hold'",
        "UPDATE settings SET value = 1200 WHERE key = 'S1' AND setting = 'hold'",
        {
          "holds": ["S1|1200", "S2|2000", "S3|3000", "S4|4000"],
        },
        false,
      ),
      (
        "a value of another type",
        "INSERT INTO settings VALUES ('b', 'hold', X'00FF'), "
            "('r', 'hold', 1.5), ('t', 'hold', '1')",
        "INSERT INTO settings VALUES ('b', 'hold', X'00FF'), "
            "('r', 'hold', 1.5), ('t', 'hold', 1)",
        {
          "holds": [..._holds, "b|[0, 255]", "r|1.5", "t|1"],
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
      "UPDATE clips SET offset_ms = 700 WHERE id = 'c2'",
      "UPDATE clips SET gain_db = 40 WHERE id = 'c2'",
    );
    expect(merge(), isEmpty, reason: "different columns of one row merge");
    expect(_rows(at("ours.db"))["takes"], [
      "c1|K/a|0|0",
      "c2|K/b|700|40",
    ], reason: "both columns' changes should be kept");

    sides(
      "UPDATE clips SET offset_ms = 700, gain_db = 20 WHERE id = 'c2'",
      "UPDATE clips SET offset_ms = 800, key = 'K/B' WHERE id = 'c2'; "
          "UPDATE settings SET value = 4400 WHERE key = 'S4' AND setting = 'hold'",
    );
    final found = merge();
    expect(
      [
        for (final conflict in found)
          "${conflict.table} ${conflict.key.single} ${conflict.column}",
      ],
      ["clips c2 offset_ms"],
      reason: "only the cell both changed differently should conflict",
    );
    expect(
      (found.single.base, found.single.ours, found.single.theirs),
      (500, 700, 800),
      reason: "the conflict should show base, ours and theirs",
    );
    final merged = _rows(at("ours.db"));
    expect(merged["takes"], [
      "c1|K/a|0|0",
      "c2|K/B|700|20",
    ], reason: "the row should keep ours in the conflict and take theirs' key");
    expect(merged["holds"], [
      "S1|1000",
      "S2|2000",
      "S3|3000",
      "S4|4400",
    ], reason: "a clean change in another table should still merge");
  });

  test("a side that lacks a column is given it before the merge", () {
    sides(
      "ALTER TABLE clips DROP COLUMN muted",
      "UPDATE settings SET value = 1100 WHERE key = 'S1' AND setting = 'hold'",
    );
    merge();
    final store = StudioStore.open(at("ours.db"));
    try {
      expect(
        [store.settings.cells.length, store.clips.length, store.broken],
        [5, 2, isEmpty],
        reason: "the merged file should read as a studio file",
      );
    } finally {
      store.close();
    }
  });

  test("a side of an older schema stops the merge", () {
    sides("", "PRAGMA user_version = ${StudioStore.schemaVersion - 1}");
    final before = File(at("ours.db")).readAsBytesSync();
    expect(
      merge,
      throwsStateError,
      reason: "a file no released Presentor made should not be merged",
    );
    expect(
      File(at("ours.db")).readAsBytesSync(),
      before,
      reason: "ours should stay as it was",
    );
  });

  test("a merge that fails leaves every side as it was", () {
    sides(
      "ALTER TABLE clips DROP COLUMN muted",
      "CREATE TABLE mine (id INTEGER PRIMARY KEY)",
    );
    final names = ["base.db", "ours.db", "theirs.db"];
    final before = [for (final name in names) File(at(name)).readAsBytesSync()];
    expect(
      merge,
      throwsStateError,
      reason: "a table no description has should stop the merge",
    );
    expect(
      [for (final name in names) File(at(name)).readAsBytesSync()],
      before,
      reason: "a side that was brought up to date first should not show it",
    );
    expect(
      folder.listSync().map((entry) => p.basename(entry.path)).toSet(),
      names.toSet(),
      reason: "nothing should be left next to the file",
    );
  });

  test("a side of a newer schema stops the merge", () {
    sides("", "PRAGMA user_version = ${StudioStore.schemaVersion + 1}");
    final before = File(at("ours.db")).readAsBytesSync();
    expect(
      merge,
      throwsStateError,
      reason: "an older Presentor should not merge a newer file",
    );
    expect(
      File(at("ours.db")).readAsBytesSync(),
      before,
      reason: "ours should stay as it was",
    );
  });

  group("what no description has stops the merge", () {
    for (final (name, change) in [
      ("a table", "CREATE TABLE marks (key TEXT PRIMARY KEY, ms INTEGER)"),
      ("a column", "ALTER TABLE clips ADD COLUMN note TEXT"),
      ("an index", "CREATE INDEX by_hand ON settings (setting)"),
    ]) {
      test("$name added by hand", () {
        sides(change, "UPDATE settings SET value = 1100 WHERE key = 'S1'");
        final before = File(at("ours.db")).readAsBytesSync();

        expect(
          merge,
          throwsA(
            isA<StateError>().having(
              (error) => error.message,
              "message",
              contains("ours holds"),
            ),
          ),
          reason: "$name no description has should refuse the merge",
        );
        expect(
          File(at("ours.db")).readAsBytesSync(),
          before,
          reason: "ours should stay as it was",
        );
      });
    }
  });

  test("inner merge marks conflicting cells", () {
    sides(
      "UPDATE settings SET value = 1100 WHERE key = 'S1' AND setting = 'hold'; "
          "DELETE FROM settings WHERE key = 'S2' AND setting = 'hold'; "
          "UPDATE settings SET value = 3300 WHERE key = 'S3' AND setting = 'hold'",
      "UPDATE settings SET value = 1200 WHERE key = 'S1' AND setting = 'hold'; "
          "UPDATE settings SET value = 2200 WHERE key = 'S2' AND setting = 'hold'; "
          "UPDATE settings SET value = 4400 WHERE key = 'S4' AND setting = 'hold'",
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
      "UPDATE settings SET value = 1100 WHERE key = 'S1' AND setting = 'hold'",
      "UPDATE settings SET value = 1200 WHERE key = 'S1' AND setting = 'hold'",
    );
    merge(inner: true);
    File(at("ours.db")).renameSync(at("virtual.db"));
    seed(at("x.db"));
    sql(
      at("x.db"),
      "UPDATE settings SET value = 1200 WHERE key = 'S1' AND setting = 'hold'",
    );
    seed(at("y.db"));
    sql(
      at("y.db"),
      "UPDATE settings SET value = 1100 WHERE key = 'S1' AND setting = 'hold'",
    );
    final found = mergeStudio(
      base: at("virtual.db"),
      ours: at("x.db"),
      theirs: at("y.db"),
    );
    expect(found.map((conflict) => conflict.key.first), [
      "S1",
    ], reason: "a criss cross merge must not take a side silently");
  });

  group("conflicts in the settings table", () {
    late String db;

    setUp(() {
      final talk = Directory(at("talks/intro"))..createSync(recursive: true);
      File(
        p.join(talk.path, "pubspec.yaml"),
      ).writeAsStringSync("name: intro\n");
      db = p.join(talk.path, StudioStore.file);
    });

    /// Makes base, ours and theirs as studio files with [base] settings,
    /// then writes [ours] and [theirs] over their copies.
    void studioSides(
      Map<StudioCell, Object?> base,
      Map<StudioCell, Object?> ours,
      Map<StudioCell, Object?> theirs,
    ) {
      for (final side in ["base.db", "ours.db", "theirs.db"]) {
        if (File(at(side)).existsSync()) File(at(side)).deleteSync();
      }
      StudioStore.create(at("base.db"))
        ..apply(
          StudioChange([
            for (final MapEntry(key: cell, :value) in base.entries)
              RowEdit.cell(cell, value),
          ]),
        )
        ..close();
      File(at("base.db")).copySync(at("ours.db"));
      File(at("base.db")).copySync(at("theirs.db"));
      StudioStore.open(at("ours.db"))
        ..apply(
          StudioChange([
            for (final MapEntry(key: cell, :value) in ours.entries)
              RowEdit.cell(cell, value),
          ]),
        )
        ..close();
      StudioStore.open(at("theirs.db"))
        ..apply(
          StudioChange([
            for (final MapEntry(key: cell, :value) in theirs.entries)
              RowEdit.cell(cell, value),
          ]),
        )
        ..close();
    }

    StudioCell hold(String key) => (key: key, setting: StudioSetting.hold);

    test("are stored in the merged file and resolved by a write", () {
      studioSides(
        {hold("S/1"): 1000.ms, hold("S/2"): 2000.ms, hold("S/3"): 3000.ms},
        {hold("S/1"): 1100.ms, hold("S/2"): 2100.ms},
        {hold("S/1"): 1200.ms, hold("S/2"): null, hold("S/3"): 3300.ms},
      );
      File(at("ours.db")).copySync(db);

      final code = runStudioMerge(at("base.db"), db, at("theirs.db"), db);

      expect(code, 1, reason: "a conflicted merge should fail for git");
      final store = StudioStore.open(db);
      addTearDown(store.close);
      expect(store.conflicts, [
        StudioConflict(
          table: "settings",
          key: ["S/1", "hold"],
          column: "value",
          base: 1000,
          ours: 1100,
          theirs: 1200,
        ),
        const StudioConflict(
          table: "settings",
          key: ["S/2", "hold"],
          base: {"key": "S/2", "setting": "hold", "value": 2000},
          ours: {"key": "S/2", "setting": "hold", "value": 2100},
          theirs: null,
        ),
      ], reason: "each cell both sides changed should be a row of conflicts");
      expect(
        store.overrides.holds,
        {"S/1": 1100.ms, "S/2": 2100.ms, "S/3": 3300.ms},
        reason: "the file should hold ours in a conflict and theirs elsewhere",
      );
      final commands = store.conflicts[0].commandsIn(
        "intro",
        db,
        rows: store.rows,
      );
      expect(
        (commands.takeTheirs, commands.keepOurs),
        (
          "presentor studio set intro S/1 hold=1200ms",
          "presentor studio set intro S/1 hold=1100ms",
        ),
        reason: "the commands should set either side's value of the cell",
      );
      expect(
        store.conflicts[1].commandsIn("intro", db, rows: store.rows).takeTheirs,
        "presentor studio unset intro S/2:hold",
        reason: "taking a removal should unset only that cell",
      );
      expect(
        studioLines(db),
        allOf(
          contains('conflicts settings ["S/1","hold"] value base 1000'),
          contains('conflicts settings ["S/1","hold"] value ours 1100'),
          contains('conflicts settings ["S/1","hold"] value theirs 1200'),
          contains("settings S/3 hold value 3300"),
        ),
        reason: "git diff should show the conflicts and the settings",
      );

      store.update(
        (held) => StudioChange([
          RowEdit.cell(hold("S/1"), 1200.ms),
        ]).settlingIn(held.rows),
      );
      expect(store.conflicts.map((conflict) => conflict.key.first), [
        "S/2",
      ], reason: "setting a cell should resolve its conflict");
      store.update(
        (held) => StudioChange([RowEdit.unset("S/2")]).settlingIn(held.rows),
      );
      expect(store.conflicts, isEmpty, reason: "unset should resolve it too");
    });

    test("the report shows what was written over ours since", () {
      studioSides({hold("S/1"): 1000.ms}, {hold("S/1"): 1100.ms}, {
        hold("S/1"): 1200.ms,
      });
      final conflicts = mergeStudio(
        base: at("base.db"),
        ours: at("ours.db"),
        theirs: at("theirs.db"),
      );
      final store = StudioStore.open(at("ours.db"));
      addTearDown(store.close);
      store.apply(StudioChange([RowEdit.cell(hold("S/1"), 1500.ms)]));

      expect(
        [
          for (final conflict in conflicts)
            (conflict, conflict.commandsIn("intro", db, rows: store.rows)),
        ].reportIn("intro", db, GitMeeting.merge, rows: store.rows),
        allOf(
          contains("ours   1100ms\n"),
          contains("now    1500ms   (current version)"),
          contains(
            "  Use ours\n    presentor studio set intro S/1 hold=1100ms\n",
          ),
          contains(
            "  Keep current version\n    presentor studio resolve intro settings "
            "'[\"S/1\",\"hold\"]' value",
          ),
        ),
        reason: "an edit with the conflict open should not read as ours",
      );
    });

    test("a later merge keeps the conflicts still open", () {
      studioSides(
        {hold("S/1"): 1000.ms, hold("S/2"): 2000.ms},
        {hold("S/1"): 1100.ms, hold("S/2"): 2100.ms},
        {hold("S/1"): 1200.ms},
      );
      final first = mergeStudio(
        base: at("base.db"),
        ours: at("ours.db"),
        theirs: at("theirs.db"),
      );
      File(at("base.db")).copySync(at("later.db"));
      StudioStore.open(at("later.db"))
        ..apply(StudioChange([RowEdit.cell(hold("S/2"), 2200.ms)]))
        ..close();

      final second = mergeStudio(
        base: at("base.db"),
        ours: at("ours.db"),
        theirs: at("later.db"),
      );

      expect(StudioStore.read(at("ours.db"), (store) => store.conflicts), [
        ...first,
        ...second,
      ], reason: "a version nobody chose from yet should not go with a merge");
    });

    test("a clean merge stores no conflicts", () {
      studioSides(
        {hold("S/1"): 1000.ms, hold("S/2"): 2000.ms},
        {hold("S/1"): 1100.ms},
        {hold("S/2"): 2200.ms},
      );
      File(at("ours.db")).copySync(db);
      expect(
        runStudioMerge(at("base.db"), db, at("theirs.db"), db),
        0,
        reason: "a clean merge should succeed for git",
      );
      final store = StudioStore.open(db);
      addTearDown(store.close);
      expect(store.conflicts, isEmpty, reason: "nothing conflicted");
      expect(store.overrides.holds, {
        "S/1": 1100.ms,
        "S/2": 2200.ms,
      }, reason: "both sides' changes should be merged");
    });

    test("rows both sides changed are one conflict with both lists", () {
      final scores = StudioSetting.knob.on("scores");
      List<Map<String, Object>> rows(Map<String, int> points) => [
        for (final MapEntry(key: player, :value) in points.entries)
          {"player": player, "points": value},
      ];
      final ours = rows({"Blue": 5});
      final theirs = rows({"Blue": 3, "Red": 1});
      studioSides(
        {
          scores: rows({"Blue": 3}),
        },
        {scores: ours},
        {scores: theirs},
      );
      final found = merge();
      final (kept, stored) = readOnce(at("ours.db"));
      expect(
        [for (final conflict in found) conflict.key],
        [
          [scores.key, scores.setting.name],
        ],
        reason: "a list is one value, so nothing of it merges by itself",
      );
      expect(
        kept.valueOf<Object>(StudioSetting.knob, "scores"),
        ours,
        reason: "the file should hold ours until someone chooses",
      );
      expect(
        [
          for (final side in [stored.single.ours, stored.single.theirs])
            jsonDecode("$side"),
        ],
        [ours, theirs],
        reason: "the file should keep both lists whole",
      );
    });

    test("a real git merge keeps them in the file, and abort removes them", () {
      final repo = Directory(at("repo"))..createSync();
      final cli = Directory.current.path;
      final driver = at("driver.sh");
      File(driver).writeAsStringSync(
        r'root="$PWD"; cd "$1" && dart run bin/presentor.dart studio merge '
        r'"$root/$2" "$root/$3" "$root/$4" "$5"',
      );
      ProcessResult git(List<String> arguments) {
        final result = Process.runSync(
          "git",
          arguments,
          workingDirectory: repo.path,
        );
        return result;
      }

      for (final arguments in [
        ["init", "-q", "-b", "main"],
        ["config", "user.email", "studio@example.com"],
        ["config", "user.name", "studio"],
        ["config", "merge.presentor-studio.name", "studio"],
        [
          "config",
          "merge.presentor-studio.driver",
          "sh ${driver.forGit} ${cli.forGit} %O %A %B %P",
        ],
      ]) {
        git(arguments);
      }
      File(
        p.join(repo.path, ".gitattributes"),
      ).writeAsStringSync("studio.db merge=presentor-studio -text\n");
      final file = p.join(repo.path, StudioStore.file);
      StudioStore.create(file)
        ..apply(
          StudioChange([
            RowEdit.cell(hold("S/1"), 1000.ms),
            RowEdit.cell(hold("S/2"), 2000.ms),
          ]),
        )
        ..close();
      git(["add", "."]);
      git(["commit", "-qm", "base"]);
      git(["checkout", "-qb", "theirs"]);
      StudioStore.open(file)
        ..apply(
          StudioChange([
            RowEdit.cell(hold("S/1"), 1200.ms),
            RowEdit.cell(hold("S/2"), 2200.ms),
          ]),
        )
        ..close();
      git(["commit", "-qam", "theirs"]);
      git(["checkout", "-q", "main"]);
      StudioStore.open(file)
        ..apply(StudioChange([RowEdit.cell(hold("S/1"), 1100.ms)]))
        ..close();
      git(["commit", "-qam", "ours"]);

      final merged = git(["merge", "theirs"]);

      expect(
        merged.exitCode,
        isNot(0),
        reason: "the same cell changed on both sides: ${merged.stdout}",
      );
      final (overrides, conflicts) = readOnce(file);
      expect(overrides.holds, {
        "S/1": 1100.ms,
        "S/2": 2200.ms,
      }, reason: "the merged file should hold ours and theirs' clean change");
      expect(conflicts.map((conflict) => conflict.key.first), [
        "S/1",
      ], reason: "the conflict should be stored in the merged file");

      final aborted = git(["merge", "--abort"]);
      expect(aborted.exitCode, 0, reason: "abort should work");
      expect(
        readOnce(file).$2,
        isEmpty,
        reason: "abort should remove the conflicts with the merged file",
      );
      expect(readOnce(file).$1.holds, {
        "S/1": 1100.ms,
        "S/2": 2000.ms,
      }, reason: "abort should bring back our file as it was");
    }, timeout: Timeout(2.minutes));

    test("conflict commands quote keys for the shell", () {
      final pwned = at("pwned");
      final spaced = hold("Intro/my title");
      final shell = hold("Intro/\$(touch $pwned)");
      studioSides(
        {spaced: 1000.ms, shell: 1000.ms},
        {spaced: 1100.ms, shell: 1100.ms},
        {spaced: 2500.ms, shell: 2500.ms},
      );
      sql(
        at("theirs.db"),
        "INSERT INTO settings VALUES ('c1', 'tempo', '\$(touch $pwned)')",
      );
      sql(at("ours.db"), "INSERT INTO settings VALUES ('c1', 'tempo', 'ours')");

      final conflicts = {
        for (final conflict in merge())
          conflict.key.first ?? "${conflict.key.first}": conflict,
      };
      final rows = StudioStore.read(at("ours.db"), (store) => store.rows);
      final printed = {
        for (final MapEntry(:key, value: conflict) in conflicts.entries)
          key: (conflict, conflict.commandsIn("intro", db, rows: rows)),
      };
      String take(String key) => printed[key]!.$2.takeTheirs!;

      expect(shellWords(take("Intro/my title")), [
        "presentor",
        "studio",
        "set",
        "intro",
        "Intro/my title",
        "hold=2500ms",
      ], reason: "a key with a space should stay one argument");
      expect(shellWords(take(shell.key)).sublist(4), [
        shell.key,
        "hold=2500ms",
      ], reason: r"a key holding $(...) should reach the command as written");
      final other = shellWords(printed["c1"]!.$2.keepOurs!);
      expect(
        other.sublist(1),
        ["studio", "resolve", "intro", "settings", '["c1","tempo"]'],
        reason:
            "keeping ours of a value no command writes, such as a setting of "
            "a newer Presentor, should name the row and column",
      );
      expect(
        File(pwned).existsSync(),
        isFalse,
        reason: "nothing from the other branch may run as shell",
      );
      expect(
        printed.values.toList().reportIn(
          "intro",
          db,
          GitMeeting.merge,
          rows: rows,
        ),
        contains("\$(touch $pwned)"),
        reason: "the report should still show the value as written",
      );
    });
  });

  test("a copy of a studio file waits for a writer", () async {
    final path = at(StudioStore.file);
    seed(path);
    final writer = sqlite3.open(path)
      ..execute("PRAGMA busy_timeout = 5000")
      ..execute("BEGIN EXCLUSIVE")
      ..execute("UPDATE settings SET value = 9000 WHERE setting = 'hold'")
      ..execute("INSERT INTO settings VALUES ('S9', 'hold', 9)");
    final copy = Isolate.run(() => studioBytesOf(path));
    var done = false;
    unawaited(copy.then((_) => done = true));
    await Future<void>.delayed(300.ms);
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

  group("the clean filter", () {
    test("gives git what it sent for a file that is no SQLite file", () {
      final path = at(StudioStore.file);
      File(path).writeAsStringSync("not a database, but long enough " * 10);
      expect(studioClean(path, [1, 2, 3]), [
        1,
        2,
        3,
      ], reason: "a file of that name that is not a studio file passes as is");
    });

    test("gives git another version it asks about, as it sent it", () {
      final path = at(StudioStore.file);
      seed(path);
      final before = File(path).readAsBytesSync();
      sql(path, "UPDATE settings SET value = 9000");

      expect(
        studioClean(path, before),
        before,
        reason: "a merge asks about versions that are not on disk",
      );
    });

    test("gives git the whole file where it read a save halfway", () {
      final path = at(StudioStore.file);
      seed(path);
      final torn = at("torn.db");
      File(path).copySync(torn);
      damageStudioFile(torn);

      expect(
        studioClean(path, File(torn).readAsBytesSync()),
        File(path).readAsBytesSync(),
        reason: "git should store a file that reads",
      );
      expect(
        studioClean(path, File(path).readAsBytesSync().sublist(0, 5000)),
        File(path).readAsBytesSync(),
        reason: "bytes that are cut short are no studio file",
      );
    });

    test("fails loudly when a writer holds the lock too long", () async {
      final path = at(StudioStore.file);
      seed(path);
      final writer = sqlite3.open(path)..execute("BEGIN EXCLUSIVE");
      addTearDown(() {
        if (!writer.autocommit) writer.execute("ROLLBACK");
        writer.close();
      });

      expect(
        () => studioClean(path, [1, 2, 3], wait: 100.ms),
        throwsA(isA<SqliteException>()),
        reason:
            "a lock held past the timeout should fail, not pass the "
            "bytes git sent",
      );

      final cli = p.join(Directory.current.path, "bin", "presentor.dart");
      final process = await Process.start(dartExecutable, [
        "run",
        cli,
        "studio",
        "clean",
        path,
      ]);
      await process.stdin.close();
      final stderrText = process.stderr.transform(utf8.decoder).join();
      final staged = process.stdout.fold<int>(
        0,
        (all, chunk) => all + chunk.length,
      );
      expect(
        await process.exitCode,
        isNot(0),
        reason: "git should be told the filter failed",
      );
      expect(
        await stderrText,
        allOf(contains("could not copy"), isNot(contains("Unhandled"))),
        reason: "the filter should say what failed, without a trace",
      );
      expect(await staged, 0, reason: "nothing should be given to git");
    }, timeout: Timeout(2.minutes));
  });

  test("textconv lines", () {
    final path = at(StudioStore.file);
    seed(path);
    final lines = studioLines(path).trimRight().split("\n");
    expect(lines.where((line) => line.startsWith("settings S")), [
      "settings S1 hold value 1000",
      "settings S2 hold value 2000",
      "settings S3 hold value 3000",
      "settings S4 hold value 4000",
    ], reason: "each cell should be one sorted table key column value line");
    expect(
      lines,
      contains("clips c2 key 'K/b'"),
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

/// The rows of the studio file at [path] as short lines: the holds and
/// the beat lengths of its settings by key, and its clips as id, key,
/// offset and gain.
Map<String, List<String>> _rows(String path) {
  final db = sqlite3.open(path, mode: OpenMode.readOnly);
  try {
    List<String> lines(String query) =>
        [for (final row in db.select(query)) row.values.join("|")]..sort();
    return {
      "holds": lines("SELECT key, value FROM settings WHERE setting = 'hold'"),
      "beats": lines(
        "SELECT key, value FROM settings WHERE setting = 'length'",
      ),
      "takes": lines(
        "SELECT id, key, offset_ms, CAST(gain_db AS INTEGER) FROM clips",
      ),
    };
  } finally {
    db.close();
  }
}

/// The overrides and conflicts of the studio file at [path], read once.
(Overrides, List<StudioConflict>) readOnce(String path) {
  final store = StudioStore.open(path);
  try {
    return (store.overrides, store.conflicts);
  } finally {
    store.close();
  }
}

extension on Overrides {
  /// The holds of these overrides, by key.
  Map<String, Object> get holds => {
    for (final MapEntry(key: (:key, :setting), :value) in cells.entries)
      if (setting == StudioSetting.hold) key: value,
  };
}
