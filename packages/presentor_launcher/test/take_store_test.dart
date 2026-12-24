import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor/takes.dart";
import "package:presentor_launcher/src/studio/take_store.dart";
import "package:presentor_launcher/src/studio/take_store_io.dart";

TakeManifest _manifest(String id, {int day = 1}) => TakeManifest(
  id: id,
  talk: "launch",
  title: "Launch",
  started: DateTime.utc(2026, 1, day),
  slides: const ["one"],
  played: Overrides.none,
  studio: StudioLayer.none,
  library: const [],
  initial: const {},
);

const _visit = TakeVisit(
  order: 1,
  at: Duration.zero,
  id: "v1",
  key: "one/rise",
  slide: 0,
  stage: 0,
  within: Duration.zero,
  entry: VisitEntry.start,
);

void main() {
  late Directory root;
  late FileTakeStore store;

  setUp(() {
    root = Directory.systemTemp.createTempSync("takes");
    store = FileTakeStore("${root.path}/launch");
  });
  tearDown(() => root.deleteSync(recursive: true));

  Future<void> record(String id, {int day = 1, bool ends = true}) async {
    final sink = store.begin(_manifest(id, day: day))..add(_visit);
    if (ends) sink.add(TakeEnd(order: 2, at: 4.seconds));
    await sink.close();
  }

  File fileOf(String id, String name) => File("${store.folder}/$id/$name");

  test("nothing is made on disk until a take is recorded", () async {
    expect(await store.list(), isEmpty, reason: "there is no take yet");
    expect(
      Directory(store.folder).existsSync(),
      isFalse,
      reason: "looking for takes should leave no trace",
    );
  });

  test("takes are listed newest first and say when they broke off", () async {
    await record("old");
    await record("new", day: 2, ends: false);
    final takes = await store.list();
    expect(
      [for (final take in takes) (take.id, take.isWhole)],
      [("new", false), ("old", true)],
      reason: "a take without its end was cut short",
    );
    expect(takes.last.length, 4.seconds, reason: "the end gives the length");
  });

  test("a batch that was cut off by a crash is left out", () async {
    await record("take");
    fileOf(
      "take",
      "take.jsonl",
    ).writeAsStringSync('{"type":"end"', mode: FileMode.append);
    final stored = await store.open("take");
    expect(
      stored.take.records,
      hasLength(2),
      reason: "what was whole before the crash should be kept",
    );
  });

  test("edits are kept beside a recording that never changes", () async {
    await record("take");
    final before = fileOf("take", "take.jsonl").readAsStringSync();
    final opened = await store.open("take");
    final edited = opened.branch.adding([TrimTake(1.seconds, 3.seconds)]);
    await store.saveEdits(edited, over: opened.branch.revision);
    final again = await store.open("take");
    expect(again.branch.revision, 1, reason: "the edit should be read back");
    expect(
      ResolvedTake(again.take, again.branch.edits.toList()).length,
      2.seconds,
      reason: "the edit should trim what plays",
    );
    expect(
      fileOf("take", "take.jsonl").readAsStringSync(),
      before,
      reason: "the recording should stay as it was",
    );
  });

  test("saving over the edits of someone else is refused", () async {
    await record("take");
    final opened = await store.open("take");
    final mine = opened.branch.adding([TrimTake(1.seconds, 3.seconds)]);
    final theirs = opened.branch.adding([TrimTake(2.seconds, 3.seconds)]);
    await store.saveEdits(theirs, over: 0);
    await expectLater(
      store.saveEdits(mine, over: 0),
      throwsA(isA<TakeEditConflict>()),
      reason: "the edits saved in between should not be lost",
    );
    expect(
      (await store.open("take")).branch.encode(),
      theirs.encode(),
      reason: "a refused save should change nothing",
    );
  });

  test("edits that cannot be read are told and kept aside", () async {
    await record("take");
    fileOf("take", "edits.json").writeAsStringSync("no edits");
    final opened = await store.open("take");
    expect(opened.isDamaged, isTrue, reason: "lost edits should be told");
    await store.saveEdits(
      opened.branch.adding([TrimTake(1.seconds, 3.seconds)]),
      over: 0,
    );
    expect(
      fileOf("take", "edits.json.unread").readAsStringSync(),
      "no edits",
      reason: "what could not be read should not be thrown away",
    );
  });

  test("a take that cannot be written says so when it closes", () async {
    File(store.folder).writeAsStringSync("in the way");
    final sink = store.begin(_manifest("take"))..add(_visit);
    await expectLater(
      sink.close(),
      throwsA(isA<TakeStoreException>()),
      reason: "a take that is not on disk should not look saved",
    );
  });

  test("an id cannot lead out of the folder, and a take is removed", () async {
    await record("take");
    await expectLater(
      store.delete("../launch"),
      throwsA(isA<TakeStoreException>()),
      reason: "only takes can be removed",
    );
    await store.delete("take");
    expect(await store.list(), isEmpty, reason: "the take should be gone");
  });
}
