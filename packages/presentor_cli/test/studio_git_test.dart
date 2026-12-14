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

const _schema = """
CREATE TABLE holds (key TEXT PRIMARY KEY NOT NULL, ms INTEGER NOT NULL);
CREATE TABLE beats (key TEXT PRIMARY KEY NOT NULL, ms INTEGER NOT NULL);
CREATE TABLE takes (id TEXT PRIMARY KEY, file TEXT NOT NULL, start_ms INT NOT NULL, trim_ms INT NOT NULL);
INSERT INTO holds VALUES ('S1', 1000), ('S2', 2000), ('S3', 3000), ('S4', 4000);
INSERT INTO beats VALUES ('B1', 100);
INSERT INTO takes VALUES ('c1', 'a.mov', 0, 0), ('c2', 'b.mov', 500, 10);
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
        "UPDATE takes SET start_ms = 700 WHERE id = 'c2'; "
            "INSERT INTO takes VALUES ('c3', 'c.mov', 1, 2)",
        "ALTER TABLE takes ADD COLUMN note TEXT NOT NULL DEFAULT ''; "
            "UPDATE takes SET note = 'intro' WHERE id = 'c1'",
        {
          "takes": ["c1|a.mov|0|0|intro", "c2|b.mov|700|10|", "c3|c.mov|1|2|"],
        },
        false,
      ),
      (
        "ours adds a column",
        "ALTER TABLE takes ADD COLUMN note TEXT NOT NULL DEFAULT ''; "
            "UPDATE takes SET note = 'intro' WHERE id = 'c1'",
        "UPDATE takes SET start_ms = 700 WHERE id = 'c2'; "
            "INSERT INTO takes VALUES ('c3', 'c.mov', 1, 2)",
        {
          "takes": ["c1|a.mov|0|0|intro", "c2|b.mov|700|10|", "c3|c.mov|1|2|"],
        },
        false,
      ),
      (
        "both add a column differently",
        "ALTER TABLE takes ADD COLUMN note TEXT",
        "ALTER TABLE takes ADD COLUMN note INT",
        {
          "takes": ["c1|a.mov|0|0|null", "c2|b.mov|500|10|null"],
        },
        true,
      ),
      (
        "theirs drops a column",
        "UPDATE takes SET trim_ms = 5 WHERE id = 'c1'",
        "ALTER TABLE takes DROP COLUMN trim_ms",
        {
          "takes": ["c1|a.mov|0|5", "c2|b.mov|500|10"],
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
      "UPDATE takes SET start_ms = 700 WHERE id = 'c2'",
      "UPDATE takes SET trim_ms = 40 WHERE id = 'c2'",
    );
    expect(merge(), isEmpty, reason: "different columns of one row merge");
    expect(_rows(at("ours.db"))["takes"], [
      "c1|a.mov|0|0",
      "c2|b.mov|700|40",
    ], reason: "both columns' changes should be kept");

    sides(
      "UPDATE takes SET start_ms = 700, trim_ms = 20 WHERE id = 'c2'",
      "UPDATE takes SET start_ms = 800, file = 'B.mov' WHERE id = 'c2'; "
          "UPDATE holds SET ms = 4400 WHERE key = 'S4'",
    );
    final found = merge();
    expect(
      [
        for (final conflict in found)
          "${conflict.table} ${conflict.key.single} ${conflict.column}",
      ],
      ["takes c2 start_ms"],
      reason: "only the cell both changed differently should conflict",
    );
    expect(
      (found.single.base, found.single.ours, found.single.theirs),
      (500, 700, 800),
      reason: "the conflict should show base, ours and theirs",
    );
    final merged = _rows(at("ours.db"));
    expect(
      merged["takes"],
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

  test("every side is brought to this schema before the merge", () {
    sides("PRAGMA user_version = 1", "PRAGMA user_version = 2");
    merge();
    expect(
      _pragma(at("ours.db"), "user_version"),
      StudioStore.schemaVersion,
      reason: "the merged file should be of this Presentor's schema",
    );
    final store = StudioStore.open(at("ours.db"));
    try {
      expect(
        [store.settings.isEmpty, store.clips, store.broken],
        [true, isEmpty, isEmpty],
        reason: "the merged file should read as a studio file",
      );
    } finally {
      store.close();
    }
  });

  test("a schema 2 file merges with a schema 3 file into a readable one", () {
    void schema2(String path, String hold) {
      final db = sqlite3.open(path);
      try {
        db.execute("PRAGMA journal_mode = DELETE");
        StudioStore.migrate(db, to: 2);
        db.execute(
          "INSERT INTO settings VALUES ('Launch/intro', 'hold', $hold)",
        );
      } finally {
        db.close();
      }
    }

    schema2(at("base.db"), "1000");
    schema2(at("ours.db"), "2000");
    File(at("base.db")).copySync(at("theirs.db"));
    final tick = StudioSound(
      hash: "a" * 64,
      name: "tick",
      format: "wav",
      length: 400.ms,
    );
    final clip = StudioClip(
      id: "tick",
      track: ClipTrack.sound,
      key: "Launch/intro",
      sound: tick,
    );
    StudioStore.create(at("theirs.db"))
      ..putClips([clip], sounds: [tick])
      ..close();

    expect(merge(), isEmpty, reason: "the two sides changed different rows");
    final store = StudioStore.open(at("ours.db"));
    try {
      expect(
        store.error,
        isNull,
        reason: "the merged file should read, conflicts table and all",
      );
      expect(
        [
          store.settings.valueOf<Duration>(StudioSetting.hold, "Launch/intro"),
          store.clips,
          store.broken,
        ],
        [
          2.seconds,
          [clip],
          isEmpty,
        ],
        reason: "ours' setting and theirs' clip should both be in it",
      );
    } finally {
      store.close();
    }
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
    expect(found.map((conflict) => conflict.key.single), [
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
        ..write(base)
        ..close();
      File(at("base.db")).copySync(at("ours.db"));
      File(at("base.db")).copySync(at("theirs.db"));
      StudioStore.open(at("ours.db"))
        ..write(ours)
        ..close();
      StudioStore.open(at("theirs.db"))
        ..write(theirs)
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
      final commands = store.conflicts[0].commandsIn("intro", db);
      expect(
        (commands.takeTheirs, commands.keepOurs),
        (
          "presentor studio set intro S/1 hold=1200ms",
          "presentor studio set intro S/1 hold=1100ms",
        ),
        reason: "the commands should set either side's value of the cell",
      );
      expect(
        store.conflicts[1].commandsIn("intro", db).takeTheirs,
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

      store.write({hold("S/1"): 1200.ms});
      expect(store.conflicts.map((conflict) => conflict.key.first), [
        "S/2",
      ], reason: "setting a cell should resolve its conflict");
      store.unset([("S/2", null)]);
      expect(store.conflicts, isEmpty, reason: "unset should resolve it too");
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
          "sh $driver $cli %O %A %B %P",
        ],
      ]) {
        git(arguments);
      }
      File(
        p.join(repo.path, ".gitattributes"),
      ).writeAsStringSync("studio.db merge=presentor-studio -text\n");
      final file = p.join(repo.path, StudioStore.file);
      StudioStore.create(file)
        ..write({hold("S/1"): 1000.ms, hold("S/2"): 2000.ms})
        ..close();
      git(["add", "."]);
      git(["commit", "-qm", "base"]);
      git(["checkout", "-qb", "theirs"]);
      StudioStore.open(file)
        ..write({hold("S/1"): 1200.ms, hold("S/2"): 2200.ms})
        ..close();
      git(["commit", "-qam", "theirs"]);
      git(["checkout", "-q", "main"]);
      StudioStore.open(file)
        ..write({hold("S/1"): 1100.ms})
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
      sql(at("ours.db"), "CREATE TABLE notes (id TEXT PRIMARY KEY, file TEXT)");
      sql(
        at("theirs.db"),
        "CREATE TABLE notes (id TEXT PRIMARY KEY, file TEXT); "
        "INSERT INTO notes VALUES ('c1', '\$(touch $pwned)')",
      );
      sql(at("ours.db"), "INSERT INTO notes VALUES ('c1', 'ours.mov')");

      final conflicts = {
        for (final conflict in merge())
          conflict.key.first ?? "${conflict.key.first}": conflict,
      };
      String take(String key) =>
          conflicts[key]!.commandsIn("intro", db).takeTheirs;

      expect(_argv(take("Intro/my title")), [
        "presentor",
        "studio",
        "set",
        "intro",
        "Intro/my title",
        "hold=2500ms",
      ], reason: "a key with a space should stay one argument");
      expect(_argv(take(shell.key)).sublist(4), [
        shell.key,
        "hold=2500ms",
      ], reason: r"a key holding $(...) should reach the command as written");
      final other = _argv(conflicts["c1"]!.commandsIn("intro", db).keepOurs);
      expect(
        other.sublist(1),
        ["studio", "resolve", "intro", "notes", '["c1"]'],
        reason: "keeping ours of a table without commands should name the row",
      );
      expect(
        File(pwned).existsSync(),
        isFalse,
        reason: "nothing from the other branch may run as shell",
      );
      expect(
        conflicts.values.toList().reportIn("intro", db),
        contains("\$(touch $pwned)"),
        reason: "the report should still show the value as written",
      );
    });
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

    test("fails loudly when a writer holds the lock too long", () async {
      final path = at(StudioStore.file);
      sql(path, _schema);
      final writer = sqlite3.open(path)..execute("BEGIN EXCLUSIVE");
      addTearDown(() {
        if (!writer.autocommit) writer.execute("ROLLBACK");
        writer.close();
      });

      expect(
        () => studioClean(path, [1, 2, 3], busyTimeout: 100.ms),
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
      contains("takes c2 file 'b.mov'"),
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
