import "dart:async";
import "dart:io";

import "package:presentor_studio/presentor_studio.dart";
import "package:sqlite3/sqlite3.dart";
import "package:test/test.dart";

void main() {
  late Directory folder;
  late String path;
  final open = <StudioStore>[];

  StudioStore store() {
    final studio = StudioStore.open(path);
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

  test("opens in rollback journal mode with a busy timeout", () {
    final studio = store();

    expect(
      studio.pragma("journal_mode"),
      "delete",
      reason: "a studio file in git must never keep a write ahead log",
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

    final other = StudioStore.open(path);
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
    StudioStore.open(branch)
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
    StudioStore.open(branch)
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
