import "dart:async";
import "dart:io";
import "dart:isolate";

import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:sqlite3/sqlite3.dart";
import "package:test/test.dart";

import "windows_files.dart";

void main() {
  late Directory folder;
  late String path;
  final open = <StudioStore>[];

  StudioStore store() {
    final studio = StudioStore.create(path);
    open.add(studio);
    return studio;
  }

  setUp(() {
    folder = Directory.systemTemp.createTempSync("studio_store_test");
    path = "${folder.path}/${StudioStore.file}";
  });
  tearDown(() {
    for (final store in open) {
      store.close();
    }
    open.clear();
    folder.deleteSync(recursive: true);
  });

  test("makes the settings, clips and conflicts tables at its schema", () {
    store();

    final raw = sqlite3.open(path);
    addTearDown(raw.close);
    expect(
      raw.userVersion,
      StudioStore.schemaVersion,
      reason: "a new file should be made at the current schema",
    );
    expect(
      {
        for (final row in raw.select(
          "SELECT name FROM sqlite_master WHERE type = 'table'",
        ))
          row["name"] as String,
      },
      {for (final table in StudioTable.all) table.name},
      reason:
          "every setting is a row of one table, not a table per kind, every "
          "sound a row of the sounds table and every clip a row of clips",
    );
    expect(
      File("$path-wal").existsSync(),
      isFalse,
      reason: "no write ahead log should appear next to the file",
    );
  });

  test("no other process writes between what a change reads and writes", () {
    final studio = store();
    final program = "${folder.path}/program";
    final built = Process.runSync("dart", [
      ...["build", "cli", "-t", "test/other_writer.dart", "-o", program],
    ]);
    expect(
      built.exitCode,
      0,
      reason: "the other process should build: ${built.stderr}",
    );
    bool anotherWrites() {
      final result = Process.runSync("$program/bundle/bin/other_writer", [
        path,
      ]);
      expect(
        result.stderr,
        isEmpty,
        reason: "the other process should say whether it could write",
      );
      return "${result.stdout}".trim() == "wrote";
    }

    void nothingLetsGo(String what, void Function() look) {
      studio.update((_) {
        look();
        expect(
          anotherWrites(),
          isFalse,
          reason: "$what should leave the lock of a write in place",
        );
        return StudioChange.nothing;
      });
    }

    expect(anotherWrites(), isTrue, reason: "nothing holds the file yet");
    nothingLetsGo("a look at the file", () => StudioStore.isWhole(path));
    nothingLetsGo("another store", () => StudioStore.open(path).close());
    nothingLetsGo("the backup", () => StudioBackup(path).keep());
  }, timeout: Timeout(1.minutes));

  test("a write waits for another writer instead of failing", () async {
    final studio = store();
    final locked = ReceivePort();
    await Isolate.spawn(_lockFor, (locked.sendPort, path, 300.ms));
    await locked.first;

    final watch = Stopwatch()..start();
    studio.put(StudioSetting.hold, "Intro/title", 3.seconds);

    expect(
      watch.elapsed,
      greaterThan(200.ms),
      reason: "the write should have waited for the other writer's lock",
    );
    expect(
      studio.overrides.valueOf<Duration>(StudioSetting.hold, "Intro/title"),
      3.seconds,
      reason: "the write should land once the lock is gone",
    );
  });

  test("makes an empty file whole and refuses one of a newer schema", () {
    sqlite3.open(path)
      ..execute("PRAGMA user_version = 0")
      ..close();
    store();
    final raw = sqlite3.open(path);
    addTearDown(raw.close);
    expect(
      raw.userVersion,
      StudioStore.schemaVersion,
      reason: "a file without tables should become a studio file",
    );

    final newer = "${folder.path}/newer.db";
    sqlite3.open(newer)
      ..execute("PRAGMA user_version = ${StudioStore.schemaVersion + 1}")
      ..close();
    expect(
      () => StudioStore.read(newer, (store) => store.overrides),
      throwsA(_problem(StudioFileProblem.newer, "presentor upgrade")),
      reason: "a file from a newer Presentor should not be read as this one",
    );
    expect(
      () => StudioStore.create(newer),
      throwsA(_problem(StudioFileProblem.newer, "presentor upgrade")),
      reason: "a file from a newer Presentor should not be written either",
    );
  });

  test("one settings table round trips to overrides", () {
    final studio = store()
      ..apply(
        StudioChange([
          RowEdit.cell(StudioSetting.hold.on("Intro/title"), 6.seconds),
          RowEdit.cell(StudioSetting.length.on("Intro/title/rise"), 1400.ms),
          RowEdit.cell(StudioSetting.at.on("Intro/title/rise@top"), 500.ms),
          RowEdit.cell(
            StudioSetting.length.on("Launch/fall/bounce/drop"),
            300.ms,
          ),
        ]),
      );
    final expected = Overrides({
      StudioSetting.hold.on("Intro/title"): 6.seconds,
      StudioSetting.length.on("Intro/title/rise"): 1400.ms,
      StudioSetting.length.on("Launch/fall/bounce/drop"): 300.ms,
      StudioSetting.at.on("Intro/title/rise@top"): 500.ms,
    });

    expect(
      studio.overrides,
      expected,
      reason: "the store should read what it wrote",
    );
    final raw = sqlite3.open(path, mode: OpenMode.readOnly);
    addTearDown(raw.close);
    expect(
      [
        for (final row in raw.select(
          "SELECT key, setting, value FROM settings ORDER BY key, setting",
        ))
          "${row["key"]} ${row["setting"]} ${row["value"]}",
      ],
      [
        "Intro/title hold 6000",
        "Intro/title/rise length 1400",
        "Intro/title/rise@top at 500",
        "Launch/fall/bounce/drop length 300",
      ],
      reason: "each value should be one row (key, setting) -> value",
    );
    studio.close();
    open.remove(studio);
    expect(
      store().overrides,
      expected,
      reason: "another store on the same file should read the same rows",
    );

    final again = open.last..put(StudioSetting.hold, "Intro/title", 7.seconds);
    expect(
      again.overrides.valueOf<Duration>(StudioSetting.hold, "Intro/title"),
      7.seconds,
      reason: "setting a key again should replace its row",
    );
    expect(
      again
          .apply(
            StudioChange([
              RowEdit.unset("Intro/title/rise"),
              RowEdit.unset("Intro/title/rise@top"),
            ]),
          )
          .count,
      2,
      reason: "unset should say how many settings it removed",
    );
    expect(
      again.apply(StudioChange([RowEdit.unset("Intro/title/rise")])).count,
      0,
      reason: "unset of a key without a row should say nothing was removed",
    );
    expect(again.overrides.cells.keys, [
      StudioSetting.hold.on("Intro/title"),
      StudioSetting.length.on("Launch/fall/bounce/drop"),
    ], reason: "unset should remove only those keys");
    expect(
      again
          .apply(
            StudioChange([
              RowEdit.cell(
                StudioSetting.at.on("Launch/fall/bounce/drop"),
                null,
              ),
            ]),
          )
          .count,
      0,
      reason: "unset of one setting should leave the key's other settings",
    );
    expect(
      again
          .apply(
            StudioChange([
              RowEdit.cell(
                StudioSetting.length.on("Launch/fall/bounce/drop"),
                null,
              ),
            ]),
          )
          .count,
      1,
      reason: "unset of one setting should remove that cell",
    );
    again.apply(
      StudioChange([RowEdit.cell(StudioSetting.hold.on("Intro/title"), null)]),
    );
    expect(
      again.overrides,
      Overrides.none,
      reason: "writing null should remove the setting",
    );
  });

  test("a setting this Presentor does not know stays in the file", () {
    final studio = store()..put(StudioSetting.hold, "Intro/title", 3.seconds);
    sqlite3.open(path)
      ..execute(
        "INSERT INTO settings VALUES ('Intro/title/rise', 'volume', 0.5)",
      )
      ..close();
    studio.refresh();

    expect(studio.overrides.cells.keys, [
      StudioSetting.hold.on("Intro/title"),
    ], reason: "a setting of a newer Presentor should be left out of the read");
    studio.put(StudioSetting.hold, "Intro/title", 4.seconds);
    final raw = sqlite3.open(path, mode: OpenMode.readOnly);
    addTearDown(raw.close);
    expect(
      raw.select("SELECT value FROM settings WHERE setting = 'volume'").length,
      1,
      reason: "a write should keep the rows it does not know",
    );
  });

  test("keys are checked by the ScriptKey grammar", () {
    final studio = store();
    for (final (setting, key) in [
      (StudioSetting.hold, ""),
      (StudioSetting.hold, "Intro//title"),
      (StudioSetting.hold, "Intro/title/"),
      (StudioSetting.length, "Intro/title#"),
      (StudioSetting.length, "Intro/title#two"),
      (StudioSetting.at, "Intro/title/rise"),
      (StudioSetting.hold, "Intro/title/rise@top"),
      (StudioSetting.at, "Intro/title/rise@"),
    ]) {
      expect(
        () => studio.put(setting, key, 1.seconds),
        throwsA(isA<FormatException>()),
        reason: 'the ${setting.name} key "$key" should be rejected',
      );
    }
    expect(
      () => studio.apply(
        StudioChange([
          RowEdit.cell(StudioSetting.hold.on("Intro/title"), 1.seconds),
          RowEdit.cell(StudioSetting.at.on("Intro/title"), 10.ms),
        ]),
      ),
      throwsA(isA<FormatException>()),
      reason: "a batch with one bad cell should be rejected",
    );
    expect(
      studio.overrides,
      Overrides.none,
      reason: "a rejected key should write nothing, also of its batch",
    );
    expect(
      () => studio.put(StudioSetting.hold, "Intro/title", -1.ms),
      throwsA(isA<FormatException>()),
      reason: "a negative duration should be rejected",
    );
  });

  test("conflicts are read from the file and stay until a write settles "
      "them", () {
    final studio = store()
      ..put(StudioSetting.hold, "Intro/title", 3.seconds)
      ..put(StudioSetting.length, "Intro/title/rise", 1.seconds);
    final expected = [
      StudioConflict(
        table: StudioTable.settings.name,
        key: const ["Intro/title", "hold"],
        column: SettingField.value.columnName,
        base: 1000,
        ours: 3000,
        theirs: 4000,
      ),
      StudioConflict(
        table: StudioTable.settings.name,
        key: const ["Intro/title/rise", "length"],
        column: SettingField.value.columnName,
        base: 500,
        ours: 1000,
        theirs: null,
      ),
    ];
    final raw = sqlite3.open(path);
    for (final conflict in expected) {
      StudioStore.putConflict(raw, conflict);
    }
    raw.close();
    studio.refresh();

    expect(
      studio.conflicts,
      expected,
      reason: "the store should list the conflicts the merge stored",
    );
    studio.put(StudioSetting.hold, "Intro/title", 5.seconds);
    expect(
      studio.conflicts,
      expected,
      reason: "a plain write should keep the other version within reach",
    );
    studio.apply(
      expected.first.taking(expected.first.theirs, rows: studio.rows),
    );
    expect(
      studio.overrides.valueOf<Duration>(StudioSetting.hold, "Intro/title"),
      4.seconds,
      reason: "taking their version should write it over the edit",
    );
    expect(studio.conflicts.map((conflict) => conflict.key.first), [
      "Intro/title/rise",
    ], reason: "taking a version should settle its conflict");
    studio.update(
      (held) => StudioChange([
        RowEdit.unset("Intro/title/rise"),
      ]).settlingIn(held.rows),
    );
    expect(
      studio.conflicts,
      isEmpty,
      reason: "unsetting the key should resolve its conflict",
    );
  });

  test("a conflict that does not read is reported, and the rest plays", () {
    final studio = store()..put(StudioSetting.hold, "Intro/title", 3.seconds);
    final raw = sqlite3.open(path)
      ..execute(
        "INSERT INTO conflicts (table_name, row_key, column_name) "
        "VALUES ('settings', 'oops', 'value')",
      );
    addTearDown(raw.close);
    final opened = StudioStore.open(path);
    addTearDown(opened.close);

    expect(opened.error, isNull, reason: "one bad row should not hide a talk");
    expect(
      opened.overrides.valueOf<Duration>(StudioSetting.hold, "Intro/title"),
      3.seconds,
      reason: "what reads should play",
    );
    expect(
      [for (final row in opened.broken) "$row"],
      ['conflicts settings oops value: "oops" is no JSON'],
      reason: "the row should be named with what is wrong",
    );
    expect(
      opened.unsettled,
      hasLength(1),
      reason: "a prune cannot know which sound the conflict was on",
    );

    studio.apply(
      StudioChange([
        RowEdit(StudioTable.conflicts, ["settings", "oops", "value"], null),
      ]),
    );
    opened.refresh();
    expect(
      opened.broken,
      isEmpty,
      reason: "the row should be removable by its own key",
    );
  });

  test("an outside write is seen through data_version", () async {
    final studio = store();
    final seen = <Overrides>[];
    final subscription = studio
        .changes()
        .map((layer) => layer.settings)
        .listen(seen.add);
    addTearDown(subscription.cancel);

    final other = StudioStore.create(path);
    addTearDown(other.close);
    final written = DateTime.now();
    other.put(StudioSetting.hold, "Intro/title", 3.seconds);

    await _until(() => seen.isNotEmpty);
    final waited = DateTime.now().difference(written);
    expect(
      seen.last,
      Overrides({StudioSetting.hold.on("Intro/title"): 3.seconds}),
      reason: "the open store should read the other process's row",
    );
    expect(
      waited,
      lessThan(200.ms),
      reason: "an outside write should be seen within a few frames",
    );
    expect(
      studio.overrides,
      seen.last,
      reason: "the store's times should follow what the stream gave",
    );
  });

  test("a replaced file is seen through its identity and reloaded", () async {
    final studio = store()..put(StudioSetting.hold, "Intro/title", 3.seconds);
    final seen = <Overrides>[];
    final subscription = studio
        .changes()
        .map((layer) => layer.settings)
        .listen(seen.add);
    addTearDown(subscription.cancel);

    final branch = "${folder.path}/branch.db";
    StudioStore.create(branch)
      ..put(StudioSetting.hold, "Intro/title", 9.seconds)
      ..put(StudioSetting.length, "Intro/title/rise", 2.seconds)
      ..close();
    File(path).deleteSync();
    File(branch).renameSync(path);

    await _until(() => seen.isNotEmpty);
    expect(
      seen.last.valueOf<Duration>(StudioSetting.hold, "Intro/title"),
      9.seconds,
      reason: "the store should read the file that replaced its own",
    );

    studio.put(StudioSetting.at, "Intro/title/rise@top", 1.seconds);
    final raw = sqlite3.open(path, mode: OpenMode.readOnly);
    addTearDown(raw.close);
    expect(
      raw
          .select("SELECT key FROM settings WHERE setting = 'at'")
          .map((row) => row["key"])
          .toList(),
      ["Intro/title/rise@top"],
      reason: "a write after the switch should land in the new file",
    );
  }, skip: replacedWhileOpen);

  test("a file locked for longer than the wait is read once it is free", () {
    store().put(StudioSetting.hold, "Intro/title", 3.seconds);
    final other = sqlite3.open(path)..execute("BEGIN EXCLUSIVE");
    addTearDown(other.close);

    final follower = StudioStore.open(path);
    open.add(follower);
    expect(
      follower.error?.problem,
      StudioFileProblem.locked,
      reason: "another program that writes for long is no broken file",
    );
    other.execute("COMMIT");
    follower.refresh();

    expect(
      (
        follower.error,
        follower.overrides.valueOf<Duration>(StudioSetting.hold, "Intro/title"),
      ),
      (null, 3.seconds),
      reason:
          "a lock says nothing about the file, so the next look should read "
          "it, also when nothing in it changed",
    );
  });

  test("a write right after a replace lands in the new file", () {
    final studio = store()..put(StudioSetting.hold, "Intro/title", 3.seconds);
    final branch = "${folder.path}/branch.db";
    StudioStore.create(branch)
      ..put(StudioSetting.length, "Intro/title/rise", 2.seconds)
      ..close();
    File(path).deleteSync();
    File(branch).renameSync(path);

    studio.put(StudioSetting.at, "Intro/title/rise@top", 1.seconds);

    expect(
      studio.overrides,
      Overrides({
        StudioSetting.length.on("Intro/title/rise"): 2.seconds,
        StudioSetting.at.on("Intro/title/rise@top"): 1.seconds,
      }),
      reason: "the store should check the file before it writes, not after",
    );
  }, skip: replacedWhileOpen);

  test("a save is never reported that git took the file away from", () {
    void git(List<String> arguments) {
      final done = Process.runSync(
        "git",
        arguments,
        workingDirectory: folder.path,
      );
      if (done.exitCode != 0) throw StateError("${done.stderr}");
    }

    git(["init", "-q", "-b", "one"]);
    git(["config", "user.email", "studio@example.com"]);
    git(["config", "user.name", "studio"]);
    final studio = store()..put(StudioSetting.hold, "Intro/title", 1.seconds);
    git(["add", StudioStore.file]);
    git(["commit", "-qm", "one"]);
    git(["checkout", "-qb", "two"]);
    studio.put(StudioSetting.hold, "Intro/title", 2.seconds);
    git(["commit", "-qam", "two"]);

    final lost = <int>[];
    for (var round = 0; round < 24; round++) {
      final written = (round + 10).seconds;
      var replaced = 0;
      studio.update((_) {
        if (replaced++ <= round % 3) {
          final branch = (round + replaced).isEven ? "one" : "two";
          git(["checkout", "-qf", branch]);
        }
        return StudioChange([
          RowEdit.cell(StudioSetting.hold.on("Intro/title"), written),
        ]);
      });
      final held = StudioStore.read(path, (store) => store.overrides);
      if (held.valueOf<Duration>(StudioSetting.hold, "Intro/title") !=
          written) {
        lost.add(round);
      }
    }

    expect(
      lost,
      isEmpty,
      reason:
          "what a store says it saved should be in the file that is there, "
          "however often git puts another one in its place meanwhile",
    );
  }, skip: replacedWhileOpen);

  group("a non atomic replace, as git checks out a file", () {
    late List<int> branch;

    setUp(() {
      final other = "${folder.path}/branch.db";
      StudioStore.create(other)
        ..put(StudioSetting.hold, "Intro/title", 9.seconds)
        ..put(StudioSetting.length, "Intro/title/rise", 2.seconds)
        ..close();
      branch = File(other).readAsBytesSync();
      File(other).deleteSync();
    });

    test("a poll never writes into the file git is writing", () async {
      final studio = store()..put(StudioSetting.hold, "Intro/title", 3.seconds);
      final seen = <Overrides>[];
      final subscription = studio
          .changes()
          .map((layer) => layer.settings)
          .listen(seen.add);
      addTearDown(subscription.cancel);

      final sizes = await _checkout(path, branch);

      expect(
        sizes,
        everyElement(0),
        reason: "no poll should write a schema into the empty file git made",
      );
      await _until(() => seen.isNotEmpty);
      expect(
        File(path).readAsBytesSync(),
        branch,
        reason: "the checked out file should hold exactly what git wrote",
      );
      expect(
        seen,
        everyElement(isNot(Overrides.none)),
        reason:
            "a missing, empty or half written file should keep the last "
            "times instead of reading as no times",
      );
      expect(
        seen.last.valueOf<Duration>(StudioSetting.hold, "Intro/title"),
        9.seconds,
        reason: "the store should read the checked out file once it is whole",
      );
    }, skip: replacedWhileOpen);

    test("a write waits for the file git is writing and lands in it", () async {
      final studio = store()..put(StudioSetting.hold, "Intro/title", 3.seconds);
      File(path).deleteSync();
      File(path).writeAsBytesSync(const []);
      final ready = ReceivePort();
      await Isolate.spawn(_writeLater, (ready.sendPort, path, branch));
      await ready.first;

      studio.put(StudioSetting.at, "Intro/title/rise@top", 1.seconds);

      final raw = sqlite3.open(path, mode: OpenMode.readOnly);
      addTearDown(raw.close);
      expect(
        raw.select("PRAGMA integrity_check").first.values.first,
        "ok",
        reason: "the checked out file should stay sound",
      );
      expect(
        {
          for (final row in raw.select("SELECT * FROM settings"))
            "${row["setting"]} ${row["key"]}": row["value"],
        },
        {
          "hold Intro/title": 9000,
          "length Intro/title/rise": 2000,
          "at Intro/title/rise@top": 1000,
        },
        reason: "the write should land in the checked out file, after git",
      );
    }, skip: replacedWhileOpen);

    test("a write while no file is there fails and makes none", () {
      final studio = store()..put(StudioSetting.hold, "Intro/title", 3.seconds);
      File(path).deleteSync();

      expect(
        () => studio.put(StudioSetting.hold, "Intro/title", 4.seconds),
        throwsA(_problem(StudioFileProblem.notWhole, "git checkout --")),
        reason: "a write without a file should fail with a clear error",
      );
      expect(
        File(path).existsSync(),
        isFalse,
        reason: "a write should never make a file git is about to check out",
      );
    }, skip: replacedWhileOpen);

    test("a reader of a missing or empty file makes nothing", () {
      final missing = StudioStore.open(path);
      addTearDown(missing.close);
      expect(
        File(path).existsSync(),
        isFalse,
        reason: "following a talk without a studio file should not make one",
      );
      File(path).writeAsBytesSync(const []);
      final empty = StudioStore.open(path);
      addTearDown(empty.close);

      expect(
        empty.overrides,
        Overrides.none,
        reason: "an empty file has no times",
      );
      expect(
        File(path).lengthSync(),
        0,
        reason: "opening a file git may still be writing should not write it",
      );
    });
  });

  group("an empty file", () {
    setUp(() => File(path).writeAsBytesSync(const []));

    test("is explained once git had the time to write it", () async {
      final studio = StudioStore.open(path);
      addTearDown(studio.close);
      expect(
        (studio.refresh(), studio.error),
        (false, null),
        reason: "git makes a file empty before it writes it",
      );
      await Future<void>.delayed(StudioStore.replaceWait + 100.ms);
      expect(
        studio.refresh,
        throwsA(_problem(StudioFileProblem.empty, "delete it")),
        reason: "a file that stays empty should be told of",
      );
      expect(studio.refresh(), isFalse, reason: "it should be told of once");
    });

    test("is no talk without times to a reader or a writer", () {
      for (final open in [
        () => StudioStore.read(path, (store) => store.overrides),
        () => StudioStore.create(path),
      ]) {
        expect(
          open,
          throwsA(_problem(StudioFileProblem.empty, "git checkout -- $path")),
          reason: "a talk that lost its times should say so",
        );
      }
      expect(
        File(path).lengthSync(),
        0,
        reason: "a file git may hold a good copy of should not be made anew",
      );
    });
  });

  group("the backup", () {
    test("brings back a damaged file and keeps the damaged one", () {
      store().put(StudioSetting.hold, "Intro/title", 3.seconds);
      final backup = StudioBackup(path)..keep();
      final file = File(path);
      final whole = file.readAsBytesSync();
      file.writeAsBytesSync(whole.sublist(0, whole.length ~/ 2));

      expect(
        () => StudioStore.read(path, (store) => store.overrides),
        throwsA(_problem(StudioFileProblem.notWhole, backup.file.path)),
        reason: "the message should name the copy",
      );
      final aside = backup.restore();
      expect(
        StudioStore.read(
          path,
          (store) => store.overrides.valueOf<Duration>(
            StudioSetting.hold,
            "Intro/title",
          ),
        ),
        3.seconds,
        reason: "the copy should be the studio file again",
      );
      expect(
        File(aside!).lengthSync(),
        whole.length ~/ 2,
        reason: "nothing should be thrown away",
      );
    });

    test("clears the way for a new file where there is no copy", () {
      File(path).writeAsBytesSync(const []);
      StudioBackup(path).restore();
      expect(
        StudioStore.exists(path),
        isFalse,
        reason: "the next edit should make a new file",
      );
      store().put(StudioSetting.hold, "Intro/title", 3.seconds);
    });
  });

  test("the backup makes a new file while another program has it open", () {
    store().put(StudioSetting.hold, "Intro/title", 3.seconds);
    final file = File(path);
    final whole = file.readAsBytesSync();
    file.writeAsBytesSync(whole.sublist(0, whole.length ~/ 2));

    final aside = StudioBackup(path).restore();

    expect(
      File(aside!).lengthSync(),
      whole.length ~/ 2,
      reason: "nothing should be thrown away",
    );
    expect(
      StudioStore.read(path, (store) => store.overrides),
      Overrides.none,
      reason: "the talk should start anew",
    );
    final next = StudioStore.create(path);
    open.add(next);
    next.put(StudioSetting.hold, "Intro/title", 5.seconds);
    expect(
      next.overrides.valueOf<Duration>(StudioSetting.hold, "Intro/title"),
      5.seconds,
      reason: "the next edit should be kept",
    );
  });

  test("a write never puts a journal next to the file", () async {
    store().put(StudioSetting.hold, "Intro/title", 3.seconds);
    final reader = sqlite3.open(path, mode: OpenMode.readOnly)
      ..execute("BEGIN")
      ..select("SELECT * FROM settings");
    final done = ReceivePort();
    await Isolate.spawn(_setLater, (done.sendPort, path));

    await Future<void>.delayed(300.ms);
    final journal = File("$path-journal").existsSync();
    reader
      ..execute("COMMIT")
      ..close();
    await done.first;

    expect(
      journal,
      isFalse,
      reason:
          "a journal on disk would be played into the file git checks out "
          "in its place by the next connection that opens it",
    );
  });

  test("a failed reopen keeps the store and reports on the stream", () async {
    final studio = store()..put(StudioSetting.hold, "Intro/title", 3.seconds);
    final seen = <Overrides>[];
    final errors = <Object>[];
    final subscription = studio
        .changes()
        .map((layer) => layer.settings)
        .listen(seen.add, onError: errors.add);
    addTearDown(subscription.cancel);

    final newer = "${folder.path}/newer.db";
    sqlite3.open(newer)
      ..execute("PRAGMA user_version = ${StudioStore.schemaVersion + 1}")
      ..execute("CREATE TABLE later (key TEXT)")
      ..close();
    File(newer).renameSync(path);

    await _until(() => errors.isNotEmpty);
    expect(
      errors.first,
      _problem(StudioFileProblem.newer, "presentor upgrade"),
      reason: "a file of a newer schema should be reported on the stream",
    );
    expect(
      studio.overrides.valueOf<Duration>(StudioSetting.hold, "Intro/title"),
      3.seconds,
      reason: "the store should keep the times it read last",
    );
    await Future<void>.delayed(100.ms);
    expect(errors, hasLength(1), reason: "one replace should be reported once");

    final good = "${folder.path}/good.db";
    StudioStore.create(good)
      ..put(StudioSetting.hold, "Intro/title", 5.seconds)
      ..close();
    File(good).renameSync(path);

    await _until(() => seen.isNotEmpty);
    expect(
      seen.last.valueOf<Duration>(StudioSetting.hold, "Intro/title"),
      5.seconds,
      reason: "the store should follow the next file again",
    );
    studio.put(StudioSetting.hold, "Intro/title", 6.seconds);
    expect(
      studio.overrides.valueOf<Duration>(StudioSetting.hold, "Intro/title"),
      6.seconds,
      reason: "the store should still write after a failed reopen",
    );
  }, skip: replacedWhileOpen);

  test("a file of an older schema is refused and left as it is", () {
    sqlite3.open(path)
      ..execute("PRAGMA user_version = ${StudioStore.schemaVersion - 1}")
      ..close();
    final before = File(path).readAsBytesSync();

    for (final (what, call) in [
      ("a read", () => StudioStore.read(path, (store) => store.overrides)),
      ("a write", () => StudioStore.create(path)),
    ]) {
      expect(
        call,
        throwsA(_problem(StudioFileProblem.older, "move it away")),
        reason: "$what of an older file should say what to do with it",
      );
    }
    expect(
      File(path).readAsBytesSync(),
      before,
      reason: "a refused file should keep every byte",
    );
  });

  test("a damaged file says how to restore it from git", () {
    store()
      ..put(StudioSetting.hold, "Intro/title", 3.seconds)
      ..close();
    open.clear();
    _damage(path);

    for (final (what, call) in [
      ("a read", () => StudioStore.read(path, (store) => store.overrides)),
      ("a write", () => StudioStore.create(path)),
    ]) {
      expect(
        call,
        throwsA(_problem(StudioFileProblem.damaged, "git checkout -- $path")),
        reason: "$what of a damaged file should say how to restore it",
      );
    }
    File(path).writeAsStringSync("not a database, but long enough " * 10);
    expect(
      () => StudioStore.read(path, (store) => store.overrides),
      throwsA(_problem(StudioFileProblem.notWhole, "git checkout -- $path")),
      reason: "a file that is no SQLite file should say how to restore it",
    );
  });

  test("a refused file is opened again only when it changes", () async {
    final newer = "${folder.path}/newer.db";
    sqlite3.open(newer)
      ..execute("PRAGMA user_version = ${StudioStore.schemaVersion + 1}")
      ..execute("CREATE TABLE later (key TEXT)")
      ..close();
    File(newer).renameSync(path);
    final before = StudioStore.connections;
    final studio = StudioStore.open(path);
    addTearDown(studio.close);
    expect(
      studio.error,
      _problem(StudioFileProblem.newer, "presentor upgrade"),
      reason: "opening to follow a file should keep its problem, not throw",
    );
    final seen = <Overrides>[];
    final errors = <Object>[];
    final subscription = studio
        .changes(every: 5.ms)
        .map((layer) => layer.settings)
        .listen(seen.add, onError: errors.add);
    addTearDown(subscription.cancel);
    await Future<void>.delayed(200.ms);

    expect(
      StudioStore.connections - before,
      1,
      reason: "about 40 looks at an unchanged refused file should open it once",
    );
    expect(errors, hasLength(1), reason: "the problem should be told once");

    final good = "${folder.path}/good.db";
    StudioStore.create(good)
      ..put(StudioSetting.hold, "Intro/title", 5.seconds)
      ..close();
    File(good).renameSync(path);
    await _until(() => seen.isNotEmpty);
    expect(
      seen.last.valueOf<Duration>(StudioSetting.hold, "Intro/title"),
      5.seconds,
      reason: "a new file in its place should be read",
    );
  });
}

/// Replaces the file at [path] with [bytes] the way git checks a file out:
/// unlinks it, creates it empty and writes it in steps through one handle,
/// with a pause after each step. Returns the size of the file at the end of
/// the pause after the create, before git writes a byte.
Future<List<int>> _checkout(String path, List<int> bytes) async {
  final pause = 50.ms;
  final sizes = <int>[];
  File(path).deleteSync();
  await Future<void>.delayed(pause);
  final file = File(path).openSync(mode: FileMode.writeOnly);
  await Future<void>.delayed(pause);
  sizes.add(File(path).lengthSync());
  const step = 1024;
  for (var start = 0; start < bytes.length; start += step) {
    file.writeFromSync(bytes, start, (start + step).clamp(0, bytes.length));
    await Future<void>.delayed(pause);
  }
  file.closeSync();
  return sizes;
}

/// Says it is ready, then writes the bytes into the empty file at the path
/// after a pause, as git does after it created the file.
Future<void> _writeLater((SendPort, String, List<int>) job) async {
  final (ready, path, bytes) = job;
  ready.send(true);
  await Future<void>.delayed(150.ms);
  final file = File(path).openSync(mode: FileMode.append);
  const step = 1024;
  for (var start = 0; start < bytes.length; start += step) {
    file.writeFromSync(bytes, start, (start + step).clamp(0, bytes.length));
    await Future<void>.delayed(20.ms);
  }
  file.closeSync();
}

/// Holds a write lock on the file at the path for the time given, after
/// saying it holds it.
void _lockFor((SendPort, String, Duration) job) {
  final (locked, path, time) = job;
  final db = sqlite3.open(path)..execute("BEGIN IMMEDIATE");
  locked.send(true);
  sleep(time);
  db
    ..execute("COMMIT")
    ..close();
}

/// Says whether it could write the studio file it is given at once.
/// Sets a hold through its own store on the file at the path, which waits
/// for the reader holding its lock, then says it is done.
void _setLater((SendPort, String) job) {
  final (done, path) = job;
  StudioStore.open(path)
    ..put(StudioSetting.hold, "Intro/title", 4.seconds)
    ..close();
  done.send(true);
}

extension on StudioStore {
  /// Sets [setting] of [key] to [value].
  void put(StudioSetting setting, String key, Duration value) =>
      apply(StudioChange([RowEdit.cell(setting.on(key), value)]));
}

/// A [StudioFileException] of [problem] whose message holds [fix].
Matcher _problem(StudioFileProblem problem, String fix) =>
    isA<StudioFileException>()
        .having((error) => error.problem, "problem", problem)
        .having((error) => error.message, "message", contains(fix));

Future<void> _until(bool Function() done) async {
  final deadline = DateTime.now().add(2.seconds);
  while (!done()) {
    if (DateTime.now().isAfter(deadline)) {
      fail("nothing was seen within 2 seconds");
    }
    await Future<void>.delayed(2.ms);
  }
}

/// Overwrites the second page of the SQLite file at [path] with noise,
/// keeping its header and length, as a save stopped halfway can.
void _damage(String path) {
  final file = File(path).openSync(mode: FileMode.append);
  try {
    final header = (file..setPositionSync(16)).readSync(2);
    final pageSize = header[0] << 8 | header[1];
    file
      ..setPositionSync(pageSize)
      ..writeFromSync(List.filled(pageSize, 0xA5));
  } finally {
    file.closeSync();
  }
}
