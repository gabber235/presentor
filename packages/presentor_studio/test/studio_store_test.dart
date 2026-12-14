import "dart:async";
import "dart:io";
import "dart:isolate";

import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:sqlite3/sqlite3.dart";
import "package:test/test.dart";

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

  test("makes one settings table and a conflicts table at its schema", () {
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
      {StudioStore.settingsTable, StudioStore.conflictsTable},
      reason: "every setting is a row of one table, not a table per kind",
    );
    expect(
      File("$path-wal").existsSync(),
      isFalse,
      reason: "no write ahead log should appear next to the file",
    );
  });

  test("a write waits for another writer instead of failing", () async {
    final studio = store();
    final locked = ReceivePort();
    await Isolate.spawn(_lockFor, (locked.sendPort, path, 300.ms));
    await locked.first;

    final watch = Stopwatch()..start();
    studio.put(StudioKind.stage, "Intro/title", 3.seconds);

    expect(
      watch.elapsed,
      greaterThan(200.ms),
      reason: "the write should have waited for the other writer's lock",
    );
    expect(
      studio.overrides.holdOf("Intro/title"),
      3.seconds,
      reason: "the write should land once the lock is gone",
    );
  });

  test("migrates a file of an older schema and refuses a newer one", () {
    sqlite3.open(path)
      ..execute("PRAGMA user_version = 0")
      ..close();
    store();
    final raw = sqlite3.open(path);
    addTearDown(raw.close);
    expect(
      raw.userVersion,
      StudioStore.schemaVersion,
      reason: "an older file should be brought to the current schema",
    );

    sqlite3.open("${folder.path}/newer.db")
      ..execute("PRAGMA user_version = ${StudioStore.schemaVersion + 1}")
      ..close();
    expect(
      () => StudioStore.open("${folder.path}/newer.db"),
      throwsA(isA<StateError>()),
      reason: "a file from a newer Presentor should not be read as this one",
    );
  });

  test("one settings table round trips to overrides", () {
    final studio = store()
      ..write({
        (key: "Intro/title", setting: StudioSetting.hold): 6000,
        (key: "Intro/title/rise", setting: StudioSetting.length): 1400,
        (key: "Intro/title/rise@top", setting: StudioSetting.at): 500,
        (key: "Launch/fall/bounce/drop", setting: StudioSetting.length): 300,
      });
    final expected = Overrides(
      holds: {"Intro/title": 6.seconds},
      beats: {"Intro/title/rise": 1400.ms, "Launch/fall/bounce/drop": 300.ms},
      marks: {"Intro/title/rise@top": 500.ms},
    );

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

    final again = open.last..put(StudioKind.stage, "Intro/title", 7.seconds);
    expect(
      again.overrides.holds["Intro/title"],
      7.seconds,
      reason: "setting a key again should replace its row",
    );
    expect(
      again.unset(["Intro/title/rise", "Intro/title/rise@top"]),
      2,
      reason: "unset should say how many settings it removed",
    );
    expect(
      again.unset(["Intro/title/rise"]),
      0,
      reason: "unset of a key without a row should say nothing was removed",
    );
    expect(again.overrides.beats.keys, [
      "Launch/fall/bounce/drop",
    ], reason: "unset should remove only those keys");
    again.write({
      (key: "Launch/fall/bounce/drop", setting: StudioSetting.length): null,
    });
    expect(
      again.overrides.beats,
      isEmpty,
      reason: "writing null should remove the setting",
    );
  });

  test("a setting this Presentor does not know stays in the file", () {
    final studio = store()..put(StudioKind.stage, "Intro/title", 3.seconds);
    sqlite3.open(path)
      ..execute(
        "INSERT INTO settings VALUES ('Intro/title/rise', 'volume', 0.5)",
      )
      ..close();
    studio.refresh();

    expect(studio.settings.keys, [
      (key: "Intro/title", setting: StudioSetting.hold),
    ], reason: "a setting of a newer Presentor should be left out of the read");
    studio.put(StudioKind.stage, "Intro/title", 4.seconds);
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
    for (final (kind, key) in [
      (StudioKind.stage, ""),
      (StudioKind.stage, "Intro//title"),
      (StudioKind.stage, "Intro/title/"),
      (StudioKind.beat, "Intro/title#"),
      (StudioKind.beat, "Intro/title#two"),
      (StudioKind.mark, "Intro/title/rise"),
      (StudioKind.stage, "Intro/title/rise@top"),
      (StudioKind.mark, "Intro/title/rise@"),
    ]) {
      expect(
        () => studio.put(kind, key, 1.seconds),
        throwsA(isA<FormatException>()),
        reason: 'the ${kind.name} key "$key" should be rejected',
      );
    }
    expect(
      () => studio.write({
        (key: "Intro/title", setting: StudioSetting.hold): 1000,
        (key: "Intro/title", setting: StudioSetting.at): 10,
      }),
      throwsA(isA<FormatException>()),
      reason: "a batch with one bad cell should be rejected",
    );
    expect(
      studio.overrides,
      Overrides.none,
      reason: "a rejected key should write nothing, also of its batch",
    );
    expect(
      () => studio.put(StudioKind.stage, "Intro/title", -1.ms),
      throwsA(isA<FormatException>()),
      reason: "a negative duration should be rejected",
    );
  });

  test("conflicts are read from the file and resolved by a write", () {
    final studio = store()
      ..put(StudioKind.stage, "Intro/title", 3.seconds)
      ..put(StudioKind.beat, "Intro/title/rise", 1.seconds);
    sqlite3.open(path)
      ..execute(
        "INSERT INTO conflicts VALUES "
        "('Intro/title', 'hold', 1000, 3000, 4000), "
        "('Intro/title/rise', 'length', 500, 1000, NULL)",
      )
      ..close();
    studio.refresh();

    expect(studio.conflicts, [
      const StudioConflict(
        key: "Intro/title",
        setting: "hold",
        base: 1000,
        ours: 3000,
        theirs: 4000,
      ),
      const StudioConflict(
        key: "Intro/title/rise",
        setting: "length",
        base: 500,
        ours: 1000,
        theirs: null,
      ),
    ], reason: "the store should list the conflicts the merge stored");
    studio.put(StudioKind.stage, "Intro/title", 4.seconds);
    expect(studio.conflicts.map((conflict) => conflict.key), [
      "Intro/title/rise",
    ], reason: "writing the cell should resolve its conflict");
    studio.unset(["Intro/title/rise"]);
    expect(
      studio.conflicts,
      isEmpty,
      reason: "unsetting the key should resolve its conflict",
    );
  });

  test("an outside write is seen through data_version", () async {
    final studio = store();
    final seen = <Overrides>[];
    final subscription = studio.changes().listen(seen.add);
    addTearDown(subscription.cancel);

    final other = StudioStore.create(path);
    addTearDown(other.close);
    final written = DateTime.now();
    other.put(StudioKind.stage, "Intro/title", 3.seconds);

    await _until(() => seen.isNotEmpty);
    final waited = DateTime.now().difference(written);
    expect(seen.last.holds, {
      "Intro/title": 3.seconds,
    }, reason: "the open store should read the other process's row");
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
    final studio = store()..put(StudioKind.stage, "Intro/title", 3.seconds);
    final seen = <Overrides>[];
    final subscription = studio.changes().listen(seen.add);
    addTearDown(subscription.cancel);

    final branch = "${folder.path}/branch.db";
    StudioStore.create(branch)
      ..put(StudioKind.stage, "Intro/title", 9.seconds)
      ..put(StudioKind.beat, "Intro/title/rise", 2.seconds)
      ..close();
    File(path).deleteSync();
    File(branch).renameSync(path);

    await _until(() => seen.isNotEmpty);
    expect(
      seen.last.holds["Intro/title"],
      9.seconds,
      reason: "the store should read the file that replaced its own",
    );

    studio.put(StudioKind.mark, "Intro/title/rise@top", 1.seconds);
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
  });

  test("a write right after a replace lands in the new file", () {
    final studio = store()..put(StudioKind.stage, "Intro/title", 3.seconds);
    final branch = "${folder.path}/branch.db";
    StudioStore.create(branch)
      ..put(StudioKind.beat, "Intro/title/rise", 2.seconds)
      ..close();
    File(path).deleteSync();
    File(branch).renameSync(path);

    studio.put(StudioKind.mark, "Intro/title/rise@top", 1.seconds);

    expect(
      studio.overrides,
      Overrides(
        beats: {"Intro/title/rise": 2.seconds},
        marks: {"Intro/title/rise@top": 1.seconds},
      ),
      reason: "the store should check the file before it writes, not after",
    );
  });

  group("a non atomic replace, as git checks out a file", () {
    late List<int> branch;

    setUp(() {
      final other = "${folder.path}/branch.db";
      StudioStore.create(other)
        ..put(StudioKind.stage, "Intro/title", 9.seconds)
        ..put(StudioKind.beat, "Intro/title/rise", 2.seconds)
        ..close();
      branch = File(other).readAsBytesSync();
      File(other).deleteSync();
    });

    test("a poll never writes into the file git is writing", () async {
      final studio = store()..put(StudioKind.stage, "Intro/title", 3.seconds);
      final seen = <Overrides>[];
      final subscription = studio.changes().listen(seen.add);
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
        seen.last.holds["Intro/title"],
        9.seconds,
        reason: "the store should read the checked out file once it is whole",
      );
    });

    test("a write waits for the file git is writing and lands in it", () async {
      final studio = store()..put(StudioKind.stage, "Intro/title", 3.seconds);
      File(path).deleteSync();
      File(path).writeAsBytesSync(const []);
      final ready = ReceivePort();
      await Isolate.spawn(_writeLater, (ready.sendPort, path, branch));
      await ready.first;

      studio.put(StudioKind.mark, "Intro/title/rise@top", 1.seconds);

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
    });

    test("a write while no file is there fails and makes none", () {
      final studio = store()..put(StudioKind.stage, "Intro/title", 3.seconds);
      File(path).deleteSync();

      expect(
        () => studio.put(StudioKind.stage, "Intro/title", 4.seconds),
        throwsA(isA<StateError>()),
        reason: "a write without a file should fail with a clear error",
      );
      expect(
        File(path).existsSync(),
        isFalse,
        reason: "a write should never make a file git is about to check out",
      );
    });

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

  test("a write never puts a journal next to the file", () async {
    store().put(StudioKind.stage, "Intro/title", 3.seconds);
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
    final studio = store()..put(StudioKind.stage, "Intro/title", 3.seconds);
    final seen = <Overrides>[];
    final errors = <Object>[];
    final subscription = studio.changes().listen(seen.add, onError: errors.add);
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
      isA<StateError>(),
      reason: "a file of a newer schema should be reported on the stream",
    );
    expect(
      studio.overrides.holds["Intro/title"],
      3.seconds,
      reason: "the store should keep the times it read last",
    );
    await Future<void>.delayed(100.ms);
    expect(errors, hasLength(1), reason: "one replace should be reported once");

    final good = "${folder.path}/good.db";
    StudioStore.create(good)
      ..put(StudioKind.stage, "Intro/title", 5.seconds)
      ..close();
    File(good).renameSync(path);

    await _until(() => seen.isNotEmpty);
    expect(
      seen.last.holds["Intro/title"],
      5.seconds,
      reason: "the store should follow the next file again",
    );
    studio.put(StudioKind.stage, "Intro/title", 6.seconds);
    expect(
      studio.overrides.holds["Intro/title"],
      6.seconds,
      reason: "the store should still write after a failed reopen",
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

/// Sets a hold through its own store on the file at the path, which waits
/// for the reader holding its lock, then says it is done.
void _setLater((SendPort, String) job) {
  final (done, path) = job;
  StudioStore.open(path)
    ..put(StudioKind.stage, "Intro/title", 4.seconds)
    ..close();
  done.send(true);
}

extension on StudioStore {
  /// Sets what a key of [kind] sets ([StudioSetting.of]) for [key].
  void put(StudioKind kind, String key, Duration value) => write({
    (key: key, setting: StudioSetting.of(kind)): value.inMilliseconds,
  });
}

Future<void> _until(bool Function() done) async {
  final deadline = DateTime.now().add(2.seconds);
  while (!done()) {
    if (DateTime.now().isAfter(deadline)) {
      fail("nothing was seen within 2 seconds");
    }
    await Future<void>.delayed(2.ms);
  }
}
