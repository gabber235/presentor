import "dart:io";

import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:sqlite3/sqlite3.dart";
import "package:test/test.dart";

final _intro = StudioSound(file: "audio/intro.wav", length: 3200.ms);

final _tickSound = StudioSound(
  file: "audio/tick.wav",
  length: 120.ms,
  start: 10.ms,
  end: 100.ms,
);

final _voice = StudioClip(
  track: ClipTrack.voice,
  key: "Launch/intro",
  sound: _intro,
  offset: 200.ms,
  cutOut: 3.seconds,
  gain: -3,
);

final _tick = StudioClip(
  id: "tick",
  track: ClipTrack.sound,
  key: "Launch/fall/bounce/drop",
  sound: _tickSound,
  offset: -40.ms,
);

Set<String> _tables(String path) {
  final db = sqlite3.open(path);
  try {
    return {
      for (final row in db.select(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      ))
        row["name"] as String,
    };
  } finally {
    db.close();
  }
}

void main() {
  late Directory folder;
  late String path;

  setUp(() {
    folder = Directory.systemTemp.createTempSync("studio_clips_test");
    path = "${folder.path}/${StudioStore.file}";
  });
  tearDown(() => folder.deleteSync(recursive: true));

  StudioStore filled() {
    final store = StudioStore.create(path);
    addTearDown(store.close);
    store
      ..putSounds([_intro, _tickSound])
      ..putClips([_voice, _tick]);
    return store;
  }

  test("schema 3 adds sounds and clips and types the conflicts of 2", () {
    final db = sqlite3.open(path);
    StudioStore.migrate(db, to: 2);
    db
      ..execute(
        "INSERT INTO settings (key, setting, value) "
        "VALUES ('Launch/intro', 'hold', 6000)",
      )
      ..execute(
        "INSERT INTO conflicts (key, setting, base, ours, theirs) "
        "VALUES ('Launch/intro', 'hold', 1000, 6000, 7000)",
      )
      ..close();
    final before = _tables(path);

    StudioStore.create(path).close();

    expect(_tables(path).difference(before), {
      StudioStore.soundsTable,
      StudioStore.clipsTable,
    }, reason: "schema 3 should add the sounds and clips tables");
    final (settings, conflicts) = StudioStore.read(
      path,
      (store) => (store.settings, store.conflicts),
    );
    expect(
      settings.valueOf<Duration>(StudioSetting.hold, "Launch/intro"),
      6.seconds,
      reason: "the settings of schema 2 should stay as they were",
    );
    expect(conflicts, [
      StudioConflict.setting(
        "Launch/intro",
        "hold",
        base: 1000,
        ours: 6000,
        theirs: 7000,
      ),
    ], reason: "a conflict of schema 2 should come over as a typed conflict");
  });

  test("clips round trip and give voice holds to what decks play", () {
    final store = filled();

    final read = StudioStore.read(path, (store) => store.clips);
    expect(
      read,
      unorderedEquals([_voice, _tick]),
      reason: "every clip should read back as it was written",
    );
    expect(
      store.settings.isEmpty,
      isTrue,
      reason: "a clip is no setting, so it writes none",
    );
    expect(
      store.overrides.valueOf<Duration>(StudioSetting.hold, "Launch/intro"),
      3200.ms,
      reason: "the voice clip should hold its stage until it ends",
    );
    expect(
      store.layer.sourceOf(StudioSetting.hold, "Launch/intro"),
      StudioSource.voice,
      reason: "the store should say the hold comes from the voice",
    );

    store.write({StudioSetting.hold.on("Launch/intro"): 5.seconds});
    expect(
      store.overrides.valueOf<Duration>(StudioSetting.hold, "Launch/intro"),
      5.seconds,
      reason: "a hold set for the stage should win over its voice clip",
    );

    final dropped = store.removeClips(["Launch/intro"]);
    expect(store.clips, [
      _tick,
    ], reason: "a removed clip should be gone from the file");
    expect(
      [...dropped, "|", ...store.sounds.keys],
      ["audio/intro.wav", "|", "audio/tick.wav"],
      reason: "a sound no clip plays should go with its last clip",
    );
  });

  test("sounds table apart from clips", () {
    final store = filled();
    final tock = _tick.copyWith(id: "tock", key: "Launch/intro");
    store.putClips([tock]);

    expect(store.sounds.keys, [
      "audio/intro.wav",
      "audio/tick.wav",
    ], reason: "one file placed twice should be one sound");
    store.putSounds([
      StudioSound(file: "audio/tick.wav", length: 120.ms, start: 30.ms),
    ]);
    expect(
      [
        for (final clip in store.clips)
          if (clip.id != "Launch/intro") clip.from,
      ],
      [30.ms, 30.ms],
      reason: "a sound measured again should move every clip that plays it",
    );
    expect(
      () => store.putClips([
        _tick.copyWith(
          sound: StudioSound(file: "audio/gone.wav", length: 1.seconds),
        ),
      ]),
      throwsFormatException,
      reason: "a clip of a sound the file does not hold should be refused",
    );
    expect(
      () => store.removeSounds(["audio/tick.wav"]),
      throwsFormatException,
      reason: "a sound a clip plays should stay",
    );
  });

  test("a second voice on a stage replaces the first", () {
    final store = filled();
    final take2 = StudioSound(file: "audio/take2.wav", length: 2.seconds);
    store.putSounds([take2]);

    final dropped = store.putClips([
      StudioClip(track: ClipTrack.voice, key: "Launch/intro", sound: take2),
    ]);

    expect(
      [
        for (final clip in store.clips)
          if (clip.track == ClipTrack.voice) clip.sound.file,
      ],
      ["audio/take2.wav"],
      reason: "a stage should keep one voice, the one written last",
    );
    expect(dropped, [
      "audio/intro.wav",
    ], reason: "the first take's sound should go once no clip plays it");
  });

  test("an outside clip write is seen and changes what decks play", () async {
    final store = StudioStore.create(path);
    addTearDown(store.close);
    final other = StudioStore.open(path);
    addTearDown(other.close);
    final changes = other.changes(every: 5.ms);
    final next = changes.first;

    store
      ..putSounds([_intro])
      ..putClips([_voice]);

    final played = await next.timeout(2.seconds);
    expect(
      played.valueOf<Duration>(StudioSetting.hold, "Launch/intro"),
      3200.ms,
      reason: "another store should see the clip and the hold it gives",
    );
  });

  test("writing a clip resolves the conflicts of the cells it names", () {
    final store = filled();
    final raw = sqlite3.open(path);
    addTearDown(raw.close);
    for (final (column, ours, theirs) in [
      (ClipField.gain.column, 0.0, -6.0),
      (ClipField.offset.column, 0, 400),
    ]) {
      StudioStore.putConflict(
        raw,
        StudioConflict(
          table: StudioStore.clipsTable,
          key: const ["tick"],
          column: column,
          base: ours,
          ours: ours,
          theirs: theirs,
        ),
      );
    }
    store
      ..refresh()
      ..putClips(
        [_tick.copyWith(gain: -6)],
        fields: {
          "tick": {ClipField.gain},
        },
      );

    expect(
      [for (final conflict in store.conflicts) conflict.column],
      [ClipField.offset.column],
      reason: "only the conflict on the gain written should be resolved",
    );
    store.removeClips(["tick"]);
    expect(
      store.conflicts,
      isEmpty,
      reason: "removing a clip resolves every conflict on it",
    );
    expect(
      store.removeClips(["tick"]),
      isEmpty,
      reason: "removing a clip that is gone again changes nothing",
    );
  });

  test("a sound a conflict names stays until it is resolved", () {
    final store = filled();
    final theirs = StudioSound(file: "audio/theirs.wav", length: 4.seconds);
    store.putSounds([theirs]);
    final raw = sqlite3.open(path);
    addTearDown(raw.close);
    final row = rowOfClip(_voice.copyWith(sound: theirs));
    final conflict = StudioConflict(
      table: StudioStore.clipsTable,
      key: const ["Launch/intro"],
      base: null,
      ours: rowOfClip(_voice),
      theirs: row,
    );
    StudioStore.putConflict(raw, conflict);
    store.refresh();

    expect(
      store.putClips([_tick]),
      isEmpty,
      reason: "their voice's sound is named by a conflict, so it stays",
    );
    expect(store.conflicts, [
      conflict,
    ], reason: "a whole row conflict should read back with its rows");
    expect(
      store.resolve(conflict),
      isTrue,
      reason: "resolving a conflict keeps ours and clears it",
    );
    expect(store.putClips([_tick]), [
      "audio/theirs.wav",
    ], reason: "once no conflict names it, an unplayed sound goes");
  });
}
