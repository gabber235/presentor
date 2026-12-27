import "dart:convert";
import "dart:io";
import "dart:math";
import "dart:typed_data";

import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor/takes.dart";
import "package:presentor_launcher/src/studio/take_store.dart";
import "package:presentor_launcher/src/studio/take_store_io.dart";
import "package:presentor_studio/presentor_studio.dart";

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

  test("a failed archive preserves the performance log", () async {
    store = FileTakeStore("${root.path}/launch", workspacePath: root.path);
    await expectLater(
      record("missing_source"),
      throwsA(isA<TakeStoreException>()),
      reason: "Closing must report that the source could not be pinned",
    );
    final stored = await store.open("missing_source");
    expect(
      stored.isDamaged,
      isTrue,
      reason: "A missing archive must prevent a misleading replay",
    );
    expect(
      stored.take.isClosed,
      isTrue,
      reason: "An archive error must not discard the final log batch",
    );
    expect(
      stored.take.visits.single.key,
      _visit.key,
      reason: "The visit must survive for recovery",
    );
  });

  test(
    "a performance that could not be written is saved by a second try",
    () async {
      final sink = store.begin(_manifest("later"))..add(_visit);
      final log = fileOf("later", "take.jsonl");
      while (!log.existsSync() || log.lengthSync() == 0) {
        await Future<void>.delayed(5.ms);
      }
      Process.runSync("chmod", ["a-w", log.path]);
      sink.add(const TakeEnd(order: 2, at: Duration(seconds: 3)));
      await expectLater(
        sink.close(),
        throwsA(isA<TakeStoreException>()),
        reason: "the presenter should hear that it is not saved",
      );
      Process.runSync("chmod", ["u+w", log.path]);
      log.writeAsStringSync('{"half": "a li', mode: FileMode.append);
      await sink.close();
      final stored = await store.open("later");
      expect(
        (stored.take.isClosed, stored.take.visits.single.key, stored.isDamaged),
        (true, _visit.key, false),
        reason: "the second try should save what the first could not",
      );
    },
    testOn: "!windows",
  );

  test("recording closes only after its source archive is complete", () async {
    final workspace = Directory("${root.path}/workspace")..createSync();
    final config = File("${workspace.path}/.dart_tool/package_config.json");
    config.parent.createSync(recursive: true);
    config.writeAsStringSync(
      jsonEncode({
        "configVersion": 2,
        "packages": [
          {"name": "launch", "rootUri": "../", "packageUri": "lib/"},
        ],
      }),
    );
    File("${config.parent.path}/package_graph.json").writeAsStringSync(
      jsonEncode({"roots": <String>[], "packages": <Object>[]}),
    );
    File("${workspace.path}/pubspec.yaml").writeAsStringSync("name: launch\n");
    final source = File("${workspace.path}/lib/launch.dart");
    source.parent.createSync();
    source.writeAsStringSync("const title = 1;\n");
    store = FileTakeStore("${root.path}/launch", workspacePath: workspace.path);
    await record("archived");
    await record("again");
    final code = [
      for (final id in ["archived", "again"])
        File("${store.folder}/$id/source/lib/launch.dart"),
    ];
    expect(
      code.first.resolveSymbolicLinksSync(),
      code.last.resolveSymbolicLinksSync(),
      reason: "two performances of one talk should keep its code once",
    );
    final entry = (await store.list()).first;
    expect(
      entry.bytes,
      greaterThan(fileOf(entry.id, "take.jsonl").lengthSync()),
      reason: "the size of a performance should count the code it keeps",
    );
    await store.delete("again");
    final recorded = await store.open("archived");
    expect(
      recorded.take.manifest.initial["sourceSnapshot"],
      1,
      reason: "the durable manifest should require its archived definition",
    );
    expect(
      recorded.currentDefinition,
      isTrue,
      reason: "unchanged source should use the current executable",
    );
    source.writeAsStringSync("const title = 2;\n");
    final changed = await store.open("archived");
    expect(
      changed.currentDefinition,
      isFalse,
      reason: "a changed deck should require its recorded source for rendering",
    );
    expect(
      changed.isDamaged,
      isFalse,
      reason: "changes to the current workspace cannot damage the pinned copy",
    );
    final pinned = File("${changed.sourceRoot}/lib/launch.dart");
    expect(
      pinned.readAsStringSync(),
      "const title = 1;\n",
      reason: "the original authored source must survive later edits",
    );
    pinned.writeAsStringSync("changed archive\n");
    expect(
      (await store.open("archived")).isDamaged,
      isTrue,
      reason: "an altered source archive must be diagnosed before rendering",
    );
  });

  test(
    "a recording pins every selected pitch and detects later source damage",
    () async {
      final input = Directory("${root.path}/input")..createSync();
      final data = ByteData(44 + 9600);
      void text(int offset, String text) {
        for (var i = 0; i < text.length; i++) {
          data.setUint8(offset + i, text.codeUnitAt(i));
        }
      }

      text(0, "RIFF");
      data.setUint32(4, data.lengthInBytes - 8, Endian.little);
      text(8, "WAVEfmt ");
      data
        ..setUint32(16, 16, Endian.little)
        ..setUint16(20, 1, Endian.little)
        ..setUint16(22, 1, Endian.little)
        ..setUint32(24, 48000, Endian.little)
        ..setUint32(28, 96000, Endian.little)
        ..setUint16(32, 2, Endian.little)
        ..setUint16(34, 16, Endian.little);
      text(36, "data");
      data.setUint32(40, 9600, Endian.little);
      for (var i = 0; i < 4800; i++) {
        data.setInt16(
          44 + i * 2,
          (8000 * sin(i * pi / 40)).round(),
          Endian.little,
        );
      }
      final source = File("${input.path}/tone.wav")
        ..writeAsBytesSync(data.buffer.asUint8List());
      final sound = source.measuredWav(name: "tone");
      final folders = AudioFolders(talk: input.path, library: input.path);
      final base = PlacedClip(
        StudioClip(
          id: "tone",
          track: ClipTrack.sound,
          key: "one/rise",
          sound: TalkSound(sound),
        ),
        sound,
        "one/rise",
        Duration.zero,
      );
      final kept = File(folders.sourceOf(base));
      kept.parent.createSync(recursive: true);
      source.renameSync(kept.path);
      store = FileTakeStore("${root.path}/launch", sources: folders);
      final sink = store.begin(_manifest("pinned")) as TakeMediaSink
        ..add(_visit);
      for (final (index, cents) in [0, 20, -20].indexed) {
        final clip = PlacedClip(
          base.clip,
          sound,
          base.key,
          base.at,
          cents: cents,
        );
        sink.pinSound(clip);
        final mix = [clip].mixFrom(Duration.zero).single;
        sink.add(
          TakeOutcome(
            order: index + 2,
            at: index.ms,
            id: "sound$index",
            visit: "v1",
            operation: "audio.start@1",
            result: TakeAudio(mix).toJson(part: "effects"),
            origin: TakeOrigin.script,
          ),
        );
      }
      sink.add(TakeEnd(order: 5, at: 1.seconds));
      await sink.close();
      kept.deleteSync();
      final stored = await store.open("pinned");
      expect(
        stored.isDamaged,
        isFalse,
        reason:
            "the current library can disappear after a take has pinned its sources",
      );
      for (final cents in [0, 20, -20]) {
        final clip = PlacedClip(
          base.clip,
          sound,
          base.key,
          base.at,
          cents: cents,
        );
        expect(
          File(stored.audioFolders!.pathOf(clip)).existsSync(),
          isTrue,
          reason: "pitch $cents should be available offline",
        );
      }
      File(stored.audioFolders!.sourceOf(base)).writeAsStringSync("changed");
      expect(
        (await store.open("pinned")).isDamaged,
        isTrue,
        reason: "changed pinned audio must be diagnosed before export",
      );
    },
  );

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

  test("edits nobody can read do not stand in the way of new ones", () async {
    await record("take");
    fileOf("take", "edits.json").writeAsStringSync('{"revision":7}');
    final opened = await store.open("take");
    await store.saveEdits(
      opened.branch.adding([TrimTake(1.seconds, 3.seconds)]),
      over: 0,
    );
    expect(
      (await store.open("take")).branch.revision,
      1,
      reason: "a number in a broken file is no version of someone else",
    );
    expect(
      fileOf("take", "edits.json.unread").readAsStringSync(),
      '{"revision":7}',
      reason: "the broken file should be kept aside",
    );
  });

  test("an older version never takes the place of a later one", () async {
    await record("take");
    final opened = await store.open("take");
    final later = opened.branch.adding([TrimTake(1.seconds, 3.seconds)]);
    await store.saveEdits(later, over: 0);
    await expectLater(
      store.saveEdits(opened.branch, over: 1),
      throwsA(isA<TakeEditConflict>()),
      reason: "going back in revisions would lose the edit",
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

  group("a performance that is being recorded", () {
    late TakeSink sink;
    late FileTakeStore other;

    setUp(() async {
      sink = store.begin(_manifest("live"))..add(_visit);
      other = FileTakeStore(store.folder);
      final log = fileOf("live", "take.jsonl");
      while (!log.existsSync() || !log.readAsStringSync().contains("sum")) {
        await Future<void>.delayed(20.ms);
      }
    });

    Matcher saysItIsRecorded() => throwsA(
      isA<TakeStoreException>().having(
        (error) => error.message,
        "message",
        contains("still being recorded"),
      ),
    );

    test(
      "is listed as such and stays out of the hands of another Studio",
      () async {
        final entry = (await other.list()).single;
        expect(
          entry.isRecording,
          isTrue,
          reason: "it should not look like one that broke off",
        );
        await expectLater(
          other.open("live"),
          saysItIsRecorded(),
          reason: "edits made to a part would not fit the whole",
        );
        final part = PerformanceTake(_manifest("live"), const [_visit]);
        await expectLater(
          other.saveEdits(
            TakeBranch.of(part).adding([RetimeVisit("v1", 9.seconds)]),
            over: 0,
          ),
          saysItIsRecorded(),
          reason: "edits that go missing later should never look saved",
        );
        await expectLater(
          other.delete("live"),
          saysItIsRecorded(),
          reason: "a performance should not vanish while it is played",
        );
        sink.add(TakeEnd(order: 2, at: 4.seconds));
        await sink.close();
        expect(
          (
            (await other.list()).single.isRecording,
            (await other.open("live")).isDamaged,
          ),
          (false, false),
          reason: "once it ended it is as any other",
        );
        await other.delete("live");
        expect(await store.list(), isEmpty, reason: "and can be removed");
      },
      timeout: Timeout(20.seconds),
    );

    test("can be opened once its recorder let go of it", () async {
      sink.abandon();
      final opened = await other.open("live");
      expect(
        (opened.take.isClosed, opened.take.visits.length),
        (false, 1),
        reason: "what was saved of it should not stay locked away",
      );
    });
  });

  test("a performance whose program died can be opened", () async {
    await record("broken", ends: false);
    expect(
      (
        (await store.list()).single.isRecording,
        (await store.open("broken")).take.isClosed,
      ),
      (false, false),
      reason: "the lock should go with the program that held it",
    );
  });

  test("a letter that was cut in half costs only what was not saved", () async {
    await record("torn", ends: false);
    fileOf(
      "torn",
      "take.jsonl",
    ).writeAsBytesSync([...utf8.encode('{"'), 0xC3], mode: FileMode.append);
    final opened = await store.open("torn");
    expect(
      (opened.take.visits.length, opened.isDamaged),
      (1, false),
      reason: "every whole save before it should still play",
    );
    expect(
      (await store.list()).single.visits,
      1,
      reason: "the list should read it the same way",
    );
  });

  test(
    "a removed performance is gone also when its files cannot be tidied",
    () async {
      await record("take");
      for (final name in [".files", ".files.lock"]) {
        Directory("${store.folder}/$name").createSync();
      }
      await store.delete("take");
      expect(
        await store.list(),
        isEmpty,
        reason: "the removal itself was done",
      );
    },
  );
}
