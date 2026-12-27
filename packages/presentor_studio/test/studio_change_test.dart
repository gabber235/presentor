import "dart:io";
import "dart:math";

import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_studio/testing.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:sqlite3/sqlite3.dart";
import "package:test/test.dart";

import "windows_files.dart";

final _hold = StudioSetting.hold.on("Launch/orbit");
final _length = StudioSetting.length.on("Launch/intro/rise");

void main() {
  late Directory folder;
  late StudioStore store;

  setUp(() {
    folder = Directory.systemTemp.createTempSync("studio_change");
    store = StudioStore.create("${folder.path}/studio.db");
  });
  tearDown(() {
    store.close();
    folder.deleteSync(recursive: true);
  });

  StudioSound take(File file) => file.measuredWav(name: "take");

  File wav(String name) => File("${folder.path}/$name.wav")
    ..writeAsBytesSync(
      wavOf([
        for (var i = 0; i < 4800; i++)
          (sin(i / (name.length + 4)) * 9000).round(),
      ], rate: 48000),
    );

  test("one change is one write that returns its layer and its undo", () {
    store.apply(StudioChange([RowEdit.cell(_hold, 2.seconds)]));
    final source = wav("voice");
    final sound = take(source);
    final voice = StudioClip(
      track: ClipTrack.voice,
      key: "Launch/intro",
      sound: TalkSound(sound),
    );

    final applied = store.apply(
      StudioChange(
        [
          RowEdit.cell(_hold, 3.seconds),
          RowEdit.cell(_length, 400.ms),
          RowEdit.clip(voice.id, voice),
        ],
        audio: {sound.hash: source.path},
      ),
      folder: folder.path,
    );

    expect(
      applied.layer,
      store.layer,
      reason: "the change gives the layer the file holds after it",
    );
    expect(
      applied.layer.settings.cells[_hold],
      3.seconds,
      reason: "the hold is written",
    );
    expect(applied.layer.clips, [voice], reason: "the voice is placed");
    expect(
      File("${folder.path}/${sound.file}").existsSync(),
      isTrue,
      reason: "the new sound's audio is copied into the talk by its hash",
    );
    expect(
      applied.undo.edits,
      [
        RowEdit.cell(_hold, 2.seconds, were: RowEdit.cellWas(_hold, 3.seconds)),
        RowEdit.cell(_length, null, were: RowEdit.cellWas(_length, 400.ms)),
        RowEdit.clip(voice.id, null, were: (row: voice.toRow())),
      ],
      reason:
          "the undo writes back what the cells held and removes the clip "
          "that was not there, each expecting what the change wrote",
    );

    store.apply(applied.undo);
    expect(store.layer.settings.cells, {
      _hold: 2.seconds,
    }, reason: "undo gives the cells back their old values");
    expect(store.layer.clips, isEmpty, reason: "undo removes the voice");
  });

  test("a change that cannot be written writes nothing of it", () {
    final source = wav("voice");
    final sound = take(source);
    final unknown = StudioSound(
      hash: "f" * 64,
      name: "gone",
      format: "wav",
      length: 1.seconds,
    );
    final voice = StudioClip(
      track: ClipTrack.voice,
      key: "Launch/intro",
      sound: TalkSound(sound),
    );

    expect(
      () => store.apply(
        StudioChange(
          [
            RowEdit.cell(_hold, 3.seconds),
            RowEdit.clip(voice.id, voice),
            RowEdit.clip(
              "gone",
              StudioClip(
                id: "gone",
                track: ClipTrack.sound,
                key: "Launch/intro/rise",
                sound: TalkSound(unknown),
              ),
            ),
          ],
          audio: {sound.hash: source.path, unknown.hash: "/no/such/file"},
        ),
        folder: folder.path,
      ),
      throwsA(isA<FileSystemException>()),
      reason: "audio that is not there cannot be copied",
    );
    expect(
      store.layer.isEmpty,
      isTrue,
      reason: "no cell or clip of a failed change is written",
    );
    expect(
      File("${folder.path}/${sound.file}").existsSync(),
      isFalse,
      reason: "audio copied for a failed change is taken out again",
    );

    expect(
      () => store.apply(StudioChange([RowEdit.cell(_hold, "long")])),
      throwsFormatException,
      reason: "a value a setting cannot hold is refused",
    );
  });

  test("an undo skips what another process changed since", () {
    final applied = store.apply(
      StudioChange([
        RowEdit.cell(_hold, 3.seconds),
        RowEdit.cell(_length, 400.ms),
      ]),
    );
    final outside = StudioStore.open("${folder.path}/studio.db");
    addTearDown(outside.close);
    outside.apply(StudioChange([RowEdit.cell(_hold, 5.seconds)]));

    final undone = store.apply(applied.undo);

    expect(
      store.layer.settings.cells[_hold],
      5.seconds,
      reason: "the other process's hold survives the undo",
    );
    expect(
      store.layer.settings.cells.containsKey(_length),
      isFalse,
      reason: "the length nobody else changed is undone",
    );
    expect(
      [for (final edit in undone.skipped.edits) edit.key],
      [
        [_hold.key, _hold.setting.name],
      ],
      reason: "the undo says it skipped the hold",
    );
    expect(undone.undo.edits, [
      RowEdit.cell(_length, 400.ms, were: RowEdit.cellWas(_length, null)),
    ], reason: "redo brings back only what the undo wrote");
  });

  test("an undo of a clip skips a clip another process changed", () {
    final sound = take(wav("tick"));
    final tick = StudioClip(
      id: "tick",
      track: ClipTrack.sound,
      key: "Launch/intro/rise",
      sound: TalkSound(sound),
    );
    store.apply(StudioChange([RowEdit.clip(tick.id, tick)]));
    final applied = store.apply(
      StudioChange([RowEdit.clip("tick", tick.copyWith(offset: 100.ms))]),
    );
    store.apply(StudioChange([RowEdit.clip("tick", tick.copyWith(gain: -6))]));

    final undone = store.apply(applied.undo);

    expect(
      store.clips.single.gain,
      -6,
      reason: "the clip another process changed keeps that change",
    );
    expect(
      [for (final edit in undone.skipped.edits) edit.key],
      [
        ["tick"],
      ],
      reason: "the undo says it skipped the tick",
    );
  });

  test("a write resolves the conflict on a cell even when it holds that "
      "value", () {
    store.apply(StudioChange([RowEdit.cell(_hold, 2.seconds)]));
    final raw = sqlite3.open(store.path);
    addTearDown(raw.close);
    StudioStore.putConflict(
      raw,
      StudioConflict(
        table: StudioTable.settings.name,
        key: [_hold.key, _hold.setting.name],
        column: SettingField.value.columnName,
        base: 1000,
        ours: 2000,
        theirs: 3000,
      ),
    );
    store
      ..refresh()
      ..apply(StudioChange([RowEdit.cell(_hold, 2.seconds)]));

    expect(
      store.conflicts,
      isEmpty,
      reason: "writing the value the file holds should resolve its conflict",
    );
  });

  test("a clip edit of some fields keeps what another process changed in "
      "the others", () {
    final sound = take(wav("tick"));
    final tick = StudioClip(
      id: "tick",
      track: ClipTrack.sound,
      key: "Launch/intro/rise",
      sound: TalkSound(sound),
    );
    store.apply(StudioChange([RowEdit.clip(tick.id, tick)]));
    final agent = StudioStore.open(store.path);
    addTearDown(agent.close);
    agent.apply(StudioChange([RowEdit.clip("tick", tick.copyWith(gain: -6))]));

    final nudged = store.apply(
      StudioChange([
        RowEdit.clipFields(tick.copyWith(offset: 40.ms), {ClipField.offset}),
      ]),
    );

    expect(
      (store.clips.single.offset, store.clips.single.gain),
      (40.ms, -6.0),
      reason: "the nudge should move the clip and keep the agent's gain",
    );
    store.apply(nudged.undo);
    expect(
      (store.clips.single.offset, store.clips.single.gain),
      (Duration.zero, -6.0),
      reason: "the undo should put back only the offset it wrote",
    );
  });

  test("an update works out its change from what the file holds when it "
      "writes", () {
    final sound = take(wav("tick"));
    final tick = StudioClip(
      id: "tick",
      track: ClipTrack.sound,
      key: "Launch/intro/rise",
      sound: TalkSound(sound),
    );
    store.apply(StudioChange([RowEdit.clip(tick.id, tick)]));
    final agent = StudioStore.open(store.path);
    addTearDown(agent.close);
    agent.apply(
      StudioChange([RowEdit.clip("tick", tick.copyWith(offset: 30.ms))]),
    );

    final applied = store.update((held) {
      final clip = held.layer.clips.single;
      return StudioChange([RowEdit.clip(clip.id, clip.copyWith(gain: -6))]);
    });

    expect(
      (store.clips.single.offset, store.clips.single.gain),
      (30.ms, -6.0),
      reason: "the change should start from the other store's write",
    );
    expect(
      applied.skipped.isEmpty,
      isTrue,
      reason: "a change worked out in the write expects nothing to skip",
    );
    expect(
      () => store.update((_) => throw const FormatException("no clip")),
      throwsFormatException,
      reason: "a change that cannot be worked out should fail the write",
    );
    expect(
      store.clips.single.gain,
      -6,
      reason: "a failed update should write nothing",
    );
  });

  test("a file replaced as a read starts is read as the new file", () {
    final other = "${folder.path}/other.db";
    StudioStore.create(other)
      ..apply(StudioChange([RowEdit.cell(_hold, 7.seconds)]))
      ..close();
    StudioStore.beforeRead = (path) {
      StudioStore.beforeRead = null;
      File(other).renameSync(path);
    };
    addTearDown(() => StudioStore.beforeRead = null);

    store
      ..apply(StudioChange([RowEdit.cell(_hold, 3.seconds)]))
      ..refresh();

    expect(
      store.settings.cells[_hold],
      7.seconds,
      reason:
          "rows of the old file should never stay as what the new file "
          "holds",
    );
  }, skip: replacedWhileOpen);

  test("a field edit merged onto a row that no longer reads as a clip is "
      "skipped and never written", () {
    File tone(String name, int samples) =>
        File("${folder.path}/$name.wav")..writeAsBytesSync(
          wavOf([
            for (var i = 0; i < samples; i++)
              (sin(i / (name.length + 4)) * 9000).round(),
          ], rate: 48000),
        );
    final long = take(tone("long", 48000));
    final short = take(tone("short", 9600));
    final voice = StudioClip(
      id: "voice",
      track: ClipTrack.sound,
      key: "Launch/intro/rise",
      sound: TalkSound(long),
    );
    store.apply(StudioChange([RowEdit.clip(voice.id, voice)]));
    final cli = StudioStore.open(store.path);
    addTearDown(cli.close);
    cli.apply(
      StudioChange([
        RowEdit.clipFields(voice.copyWith(sound: TalkSound(short)), {
          ClipField.sound,
        }),
      ]),
    );

    final cut = store.apply(
      StudioChange([
        RowEdit.clipFields(voice.copyWith(cutOut: () => 900.ms), {
          ClipField.cutOut,
        }),
      ]),
    );

    expect(
      store.broken,
      isEmpty,
      reason:
          "the studio's old cut point should never be written onto the "
          "shorter sound the CLI set",
    );
    expect(
      (store.clips.single.sound, store.clips.single.cutOut),
      (TalkSound(short), null),
      reason: "the clip should keep the CLI's sound and no cut",
    );
    expect(
      cut.skipped.isEmpty,
      isFalse,
      reason: "the cut that would not read should be reported as skipped",
    );
  });
}
