import "dart:async";
import "dart:io";
import "dart:isolate";

import "package:presentor_studio/presentor_studio.dart";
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

  test("opens with its rollback journal in memory and a busy timeout", () {
    final studio = store();

    expect(
      studio.pragma("journal_mode"),
      "memory",
      reason:
          "a studio file in git must never keep a write ahead log, and "
          "no journal file that a checkout could leave behind",
    );
    expect(
      studio.pragma("busy_timeout"),
      greaterThan(0),
      reason: "two writers should wait for each other instead of failing",
    );
    expect(
      studio.pragma("user_version"),
      StudioStore.schemaVersion,
      reason: "a new file should be made at the current schema",
    );
    final raw = sqlite3.open(path);
    addTearDown(raw.close);
    final tables = {
      for (final row in raw.select(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      ))
        row["name"] as String,
    };
    expect(
      tables,
      containsAll(["holds", "beats", "marks"]),
      reason: "the schema should hold a table per kind of timing",
    );
    expect(
      File("$path-wal").existsSync(),
      isFalse,
      reason: "no write ahead log should appear next to the file",
    );
  });

  test("migrates a file of an older schema and refuses a newer one", () {
    sqlite3.open(path)
      ..execute("PRAGMA user_version = 0")
      ..close();

    expect(
      store().pragma("user_version"),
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

  test("hold, beat and mark rows round trip to times", () {
    final studio = store()
      ..set(StudioKind.hold, "Intro/title", const Duration(seconds: 6))
      ..set(
        StudioKind.beat,
        "Intro/title/rise",
        const Duration(milliseconds: 1400),
      )
      ..set(
        StudioKind.mark,
        "Intro/title/rise@top",
        const Duration(milliseconds: 500),
      )
      ..set(
        StudioKind.beat,
        "Launch/fall/bounce/drop",
        const Duration(milliseconds: 300),
      );
    final expected = StudioTimes(
      holds: {"Intro/title": const Duration(seconds: 6)},
      beats: {
        "Intro/title/rise": const Duration(milliseconds: 1400),
        "Launch/fall/bounce/drop": const Duration(milliseconds: 300),
      },
      marks: {"Intro/title/rise@top": const Duration(milliseconds: 500)},
    );

    expect(
      studio.times,
      expected,
      reason: "the store should read what it wrote",
    );
    studio.close();
    open.remove(studio);
    expect(
      store().times,
      expected,
      reason: "another store on the same file should read the same rows",
    );

    final again = open.last
      ..set(StudioKind.hold, "Intro/title", const Duration(seconds: 7));
    expect(
      again.times.holds["Intro/title"],
      const Duration(seconds: 7),
      reason: "setting a key again should replace its row",
    );
    expect(
      again.unset("Intro/title/rise"),
      isTrue,
      reason: "unset should say it removed a row",
    );
    expect(
      again.unset("Intro/title/rise"),
      isFalse,
      reason: "unset of a key without a row should say nothing was removed",
    );
    expect(again.times.beats.keys, [
      "Launch/fall/bounce/drop",
    ], reason: "unset should remove only that key");
  });

  test("keys are checked by the ScriptKey grammar", () {
    final studio = store();
    for (final (kind, key) in [
      (StudioKind.hold, ""),
      (StudioKind.hold, "Intro//title"),
      (StudioKind.hold, "Intro/title/"),
      (StudioKind.beat, "Intro/title#"),
      (StudioKind.beat, "Intro/title#two"),
      (StudioKind.mark, "Intro/title/rise"),
      (StudioKind.hold, "Intro/title/rise@top"),
      (StudioKind.mark, "Intro/title/rise@"),
    ]) {
      expect(
        () => studio.set(kind, key, const Duration(seconds: 1)),
        throwsA(isA<FormatException>()),
        reason: 'the ${kind.name} key "$key" should be rejected',
      );
    }
    expect(
      studio.times,
      StudioTimes.none,
      reason: "a rejected key should write nothing",
    );
    expect(
      () => studio.set(
        StudioKind.hold,
        "Intro/title",
        const Duration(milliseconds: -1),
      ),
      throwsA(isA<ArgumentError>()),
      reason: "a negative duration should be rejected",
    );
  });

  test("an outside write is seen through data_version", () async {
    final studio = store();
    final seen = <StudioTimes>[];
    final subscription = studio.changes().listen(seen.add);
    addTearDown(subscription.cancel);

    final other = StudioStore.create(path);
    addTearDown(other.close);
    final written = DateTime.now();
    other.set(StudioKind.hold, "Intro/title", const Duration(seconds: 3));

    await _until(() => seen.isNotEmpty);
    final waited = DateTime.now().difference(written);
    expect(seen.last.holds, {
      "Intro/title": const Duration(seconds: 3),
    }, reason: "the open store should read the other process's row");
    expect(
      waited,
      lessThan(const Duration(milliseconds: 200)),
      reason: "an outside write should be seen within a few frames",
    );
    expect(
      studio.times,
      seen.last,
      reason: "the store's times should follow what the stream gave",
    );
  });

  test("a replaced file is seen through its identity and reloaded", () async {
    final studio = store()
      ..set(StudioKind.hold, "Intro/title", const Duration(seconds: 3));
    final seen = <StudioTimes>[];
    final subscription = studio.changes().listen(seen.add);
    addTearDown(subscription.cancel);

    final branch = "${folder.path}/branch.db";
    StudioStore.create(branch)
      ..set(StudioKind.hold, "Intro/title", const Duration(seconds: 9))
      ..set(StudioKind.beat, "Intro/title/rise", const Duration(seconds: 2))
      ..close();
    File(path).deleteSync();
    File(branch).renameSync(path);

    await _until(() => seen.isNotEmpty);
    expect(
      seen.last.holds["Intro/title"],
      const Duration(seconds: 9),
      reason: "the store should read the file that replaced its own",
    );

    studio.set(
      StudioKind.mark,
      "Intro/title/rise@top",
      const Duration(seconds: 1),
    );
    final raw = sqlite3.open(path, mode: OpenMode.readOnly);
    addTearDown(raw.close);
    expect(
      raw.select("SELECT key FROM marks").map((row) => row["key"]).toList(),
      ["Intro/title/rise@top"],
      reason: "a write after the switch should land in the new file",
    );
  });

  test("a write right after a replace lands in the new file", () {
    final studio = store()
      ..set(StudioKind.hold, "Intro/title", const Duration(seconds: 3));
    final branch = "${folder.path}/branch.db";
    StudioStore.create(branch)
      ..set(StudioKind.beat, "Intro/title/rise", const Duration(seconds: 2))
      ..close();
    File(path).deleteSync();
    File(branch).renameSync(path);

    studio.set(
      StudioKind.mark,
      "Intro/title/rise@top",
      const Duration(seconds: 1),
    );

    expect(
      studio.times,
      StudioTimes(
        beats: {"Intro/title/rise": const Duration(seconds: 2)},
        marks: {"Intro/title/rise@top": const Duration(seconds: 1)},
      ),
      reason: "the store should check the file before it writes, not after",
    );
  });

  group("a non atomic replace, as git checks out a file", () {
    late List<int> branch;

    setUp(() {
      final other = "${folder.path}/branch.db";
      StudioStore.create(other)
        ..set(StudioKind.hold, "Intro/title", 9.seconds)
        ..set(StudioKind.beat, "Intro/title/rise", 2.seconds)
        ..close();
      branch = File(other).readAsBytesSync();
      File(other).deleteSync();
    });

    test("a poll never writes into the file git is writing", () async {
      final studio = store()..set(StudioKind.hold, "Intro/title", 3.seconds);
      final seen = <StudioTimes>[];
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
        everyElement(isNot(StudioTimes.none)),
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
      final studio = store()..set(StudioKind.hold, "Intro/title", 3.seconds);
      File(path).deleteSync();
      File(path).writeAsBytesSync(const []);
      final ready = ReceivePort();
      await Isolate.spawn(_writeLater, (ready.sendPort, path, branch));
      await ready.first;

      studio.set(StudioKind.mark, "Intro/title/rise@top", 1.seconds);

      final raw = sqlite3.open(path, mode: OpenMode.readOnly);
      addTearDown(raw.close);
      expect(
        raw.select("PRAGMA integrity_check").first.values.first,
        "ok",
        reason: "the checked out file should stay sound",
      );
      expect(
        {
          for (final table in ["holds", "beats", "marks"])
            for (final row in raw.select("SELECT key, ms FROM $table"))
              "$table ${row["key"]}": row["ms"],
        },
        {
          "holds Intro/title": 9000,
          "beats Intro/title/rise": 2000,
          "marks Intro/title/rise@top": 1000,
        },
        reason: "the write should land in the checked out file, after git",
      );
    });

    test("a write while no file is there fails and makes none", () {
      final studio = store()..set(StudioKind.hold, "Intro/title", 3.seconds);
      File(path).deleteSync();

      expect(
        () => studio.set(StudioKind.hold, "Intro/title", 4.seconds),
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
        empty.times,
        StudioTimes.none,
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
    store().set(StudioKind.hold, "Intro/title", 3.seconds);
    final reader = sqlite3.open(path, mode: OpenMode.readOnly)
      ..execute("BEGIN")
      ..select("SELECT * FROM holds");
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
    final studio = store()..set(StudioKind.hold, "Intro/title", 3.seconds);
    final seen = <StudioTimes>[];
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
      studio.times.holds["Intro/title"],
      3.seconds,
      reason: "the store should keep the times it read last",
    );
    await Future<void>.delayed(100.ms);
    expect(errors, hasLength(1), reason: "one replace should be reported once");

    final good = "${folder.path}/good.db";
    StudioStore.create(good)
      ..set(StudioKind.hold, "Intro/title", 5.seconds)
      ..close();
    File(good).renameSync(path);

    await _until(() => seen.isNotEmpty);
    expect(
      seen.last.holds["Intro/title"],
      5.seconds,
      reason: "the store should follow the next file again",
    );
    studio.set(StudioKind.hold, "Intro/title", 6.seconds);
    expect(
      studio.times.holds["Intro/title"],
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

/// Sets a hold through its own store on the file at the path, which waits
/// for the reader holding its lock, then says it is done.
void _setLater((SendPort, String) job) {
  final (done, path) = job;
  StudioStore.open(path)
    ..set(StudioKind.hold, "Intro/title", 4.seconds)
    ..close();
  done.send(true);
}

extension on int {
  Duration get ms => Duration(milliseconds: this);
  Duration get seconds => Duration(seconds: this);
}

Future<void> _until(bool Function() done) async {
  final deadline = DateTime.now().add(const Duration(seconds: 2));
  while (!done()) {
    if (DateTime.now().isAfter(deadline)) {
      fail("nothing was seen within 2 seconds");
    }
    await Future<void>.delayed(const Duration(milliseconds: 2));
  }
}
