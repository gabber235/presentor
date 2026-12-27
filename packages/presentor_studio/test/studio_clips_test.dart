import "dart:io";

import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:sqlite3/sqlite3.dart";
import "package:test/test.dart";

/// A made up sha256 of the audio called [name].
String _hashOf(String name) => [
  for (final unit in name.codeUnits) unit.toRadixString(16).padLeft(2, "0"),
].join().padRight(64, "0").substring(0, 64);

StudioSound _sound(String name, Duration length) =>
    StudioSound(hash: _hashOf(name), name: name, format: "wav", length: length);

final _intro = _sound("intro", 3200.ms);

final _tickSound = StudioSound(
  hash: _hashOf("tick"),
  name: "tick",
  format: "wav",
  length: 120.ms,
  start: 10.ms,
  end: 100.ms,
);

final _voice = StudioClip(
  track: ClipTrack.voice,
  key: "Launch/intro",
  sound: TalkSound(_intro),
  offset: 200.ms,
  cutOut: 3.seconds,
  gain: -3,
);

final _tick = StudioClip(
  id: "tick",
  track: ClipTrack.sound,
  key: "Launch/fall/bounce/drop",
  sound: TalkSound(_tickSound),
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
    store.apply(
      StudioChange([
        for (final clip in [_voice, _tick]) RowEdit.clip(clip.id, clip),
      ]),
    );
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

    expect(
      _tables(path).difference(before),
      {StudioTable.sounds.name, StudioTable.clips.name, StudioTable.notes.name},
      reason:
          "schema 3 should add the sounds and clips tables, and every "
          "file gets the notes table",
    );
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
      StudioConflict(
        table: StudioTable.settings.name,
        key: const ["Launch/intro", "hold"],
        column: SettingField.value.columnName,
        base: 1000,
        ours: 6000,
        theirs: 7000,
      ),
    ], reason: "a conflict of schema 2 should come over as a typed conflict");
  });

  test("a schema conflict of schema 2 is refused, not brought over", () {
    final db = sqlite3.open(path);
    StudioStore.migrate(db, to: 2);
    db
      ..execute(
        "INSERT INTO conflicts (key, setting, base, ours, theirs) "
        "VALUES ('table settings', '(schema)', 'a', 'b', 'c')",
      )
      ..close();

    expect(
      () => StudioStore.create(path),
      throwsA(
        isA<StudioFileException>().having(
          (error) => error.message,
          "message",
          contains("finish or abort that merge"),
        ),
      ),
      reason: "a pending schema conflict should stop the upgrade with a fix",
    );
    final refused = sqlite3.open(path);
    addTearDown(refused.close);
    expect(
      refused.userVersion,
      2,
      reason: "a refused upgrade should leave the file at schema 2",
    );
  });

  test("every table of a new file is made from its description", () {
    StudioStore.create(path).close();
    final db = sqlite3.open(path);
    addTearDown(db.close);

    for (final table in StudioTable.all) {
      expect(
        db.select("SELECT sql FROM sqlite_master WHERE name = ?", [
          table.name,
        ]).single["sql"],
        table.schema,
        reason: "the ${table.name} table should be made as it is described",
      );
    }
  });

  test("a file brought up gets the columns a description adds", () {
    final db = sqlite3.open(path);
    StudioStore.migrate(db);
    db
      ..execute("DROP TABLE clips")
      ..execute(
        "CREATE TABLE clips (id TEXT NOT NULL, key TEXT NOT NULL, track TEXT "
        "NOT NULL, sound TEXT NOT NULL, PRIMARY KEY (id))",
      )
      ..close();

    StudioStore.create(path).close();

    final columns = sqlite3.open(path);
    addTearDown(columns.close);
    expect(
      {
        for (final row in columns.select(
          "SELECT name FROM pragma_table_info('clips')",
        ))
          row["name"],
      },
      {for (final field in ClipField.values) field.columnName},
      reason: "every described column should be added to an older table",
    );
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

    store.apply(
      StudioChange([
        RowEdit.cell(StudioSetting.hold.on("Launch/intro"), 5.seconds),
      ]),
    );
    expect(
      store.overrides.valueOf<Duration>(StudioSetting.hold, "Launch/intro"),
      5.seconds,
      reason: "a hold set for the stage should win over its voice clip",
    );

    store.apply(StudioChange([RowEdit.clip("Launch/intro", null)]));
    expect(store.clips, [
      _tick,
    ], reason: "a removed clip should be gone from the file");
    expect(
      store.sounds.values,
      unorderedEquals([_intro, _tickSound]),
      reason: "a sound should stay when its last clip goes: sounds only grow",
    );
  });

  test("a prune keeps the sound a note could bring back", () {
    final store = filled()
      ..apply(
        StudioChange([
          RowEdit(
            StudioTable.notes,
            ["1"],
            StudioNote(
              id: "1",
              key: "Launch/intro",
              sounds: [_intro.hash],
            ).toRow(),
          ),
          RowEdit.clip("Launch/intro", null),
        ]),
      );

    expect(
      store.unplayed,
      isEmpty,
      reason: "the presenter may still choose the sound of the note",
    );
    store.apply(
      StudioChange([
        RowEdit(StudioTable.notes, ["1"], null),
      ]),
    );
    expect(store.unplayed, [
      _intro,
    ], reason: "once the note is done nothing holds on to the sound");
  });

  test("sounds only grow, and a prune removes those no clip plays", () {
    final store = filled()
      ..apply(StudioChange([RowEdit.clip("Launch/intro", null)]));

    expect(store.unplayed, [
      _intro,
    ], reason: "the sound of the removed voice should be named as unplayed");
    expect(
      [
        for (final row
            in store.apply(store.pruning).undo.putsInto(StudioTable.sounds))
          StudioSound.ofRow(row),
      ],
      [_intro],
      reason: "a prune should remove and name every sound no clip plays",
    );
    expect(
      [...store.sounds.values, "|", ...store.unplayed],
      [_tickSound, "|"],
      reason: "after a prune only the played sounds should be left",
    );
    expect(
      [
        for (final row
            in store.apply(store.pruning).undo.putsInto(StudioTable.sounds))
          StudioSound.ofRow(row),
      ],
      isEmpty,
      reason: "a second prune should find nothing to remove",
    );
  });

  test("sounds by content: one audio placed twice is one sound", () {
    final store = filled();
    final tock = _tick.copyWith(id: "tock", key: "Launch/intro");
    store.apply(StudioChange([RowEdit.clip(tock.id, tock)]));

    expect(
      store.sounds.keys,
      unorderedEquals([_intro.hash, _tickSound.hash]),
      reason: "one audio placed twice should be one sound, by its hash",
    );
    final other = _sound("other", 1.seconds);
    store.apply(
      StudioChange([
        RowEdit.clip("tick", _tick.copyWith(sound: TalkSound(other))),
      ]),
    );
    expect(
      store.sounds[other.hash],
      other,
      reason: "a clip of a sound the file does not hold should bring it",
    );
  });

  test("a second voice on a stage replaces the first", () {
    final store = filled();
    final take2 = _sound("take2", 2.seconds);

    store.apply(
      StudioChange([
        for (final clip in [
          StudioClip(
            track: ClipTrack.voice,
            key: "Launch/intro",
            sound: TalkSound(take2),
          ),
        ])
          RowEdit.clip(clip.id, clip),
      ]),
    );

    expect(
      [
        for (final clip in store.clips)
          if (clip.track == ClipTrack.voice) clip.sound,
      ],
      [TalkSound(take2)],
      reason: "a stage should keep one voice, the one written last",
    );
    expect(store.unplayed, [
      _intro,
    ], reason: "the first take's sound should stay, unplayed, until a prune");
  });

  test("an outside clip write is seen and changes what decks play", () async {
    final store = StudioStore.create(path);
    addTearDown(store.close);
    final other = StudioStore.open(path);
    addTearDown(other.close);
    final changes = other.changes(every: 5.ms);
    final next = changes.first;

    store.apply(StudioChange([RowEdit.clip(_voice.id, _voice)]));

    final played = await next.timeout(2.seconds);
    expect(
      played.overrides.valueOf<Duration>(StudioSetting.hold, "Launch/intro"),
      3200.ms,
      reason: "another store should see the clip and the hold it gives",
    );
  });

  test("a gain change on a sound clip is a change of the layer", () async {
    final store = filled();
    final other = StudioStore.open(path);
    addTearDown(other.close);
    final next = other.changes(every: 5.ms).first;

    store.apply(
      StudioChange([
        for (final clip in [_tick.copyWith(gain: -9)])
          RowEdit.clip(clip.id, clip),
      ]),
    );

    final layer = await next.timeout(
      2.seconds,
      onTimeout: () => fail("a gain change should be a change of the layer"),
    );
    expect(
      [for (final clip in layer.clips) clip.gain],
      unorderedEquals([-3.0, -9.0]),
      reason: "the layer should carry the new gain of the sound clip",
    );
  });

  test("rows that do not read are reported, not dropped without a word", () {
    final store = filled();
    final raw = sqlite3.open(path);
    addTearDown(raw.close);
    raw
      ..execute(
        "INSERT INTO clips (id, key, track, sound) VALUES "
        "('lost', 'Launch/intro', 'sound', '${_hashOf("lost")}')",
      )
      ..execute(
        "INSERT INTO settings (key, setting, value) VALUES "
        "('Launch/intro', 'hold', 'long')",
      );
    store.refresh();

    expect(
      [for (final row in store.broken) "${row.table} ${row.key.join(" ")}"],
      unorderedEquals(["clips lost", "settings Launch/intro hold"]),
      reason:
          "a clip whose sound is gone and a setting that does not read "
          "should be reported",
    );
    expect(
      [for (final clip in store.clips) clip.id],
      unorderedEquals(["Launch/intro", "tick"]),
      reason: "the clips that read should still play",
    );
    expect(
      store.layer,
      store.rows.layer,
      reason:
          "the store should read its layer from its rows as the launcher "
          "does, so both read one file the same",
    );
  });

  test("writing a clip resolves the conflicts of the cells it names", () {
    final store = filled();
    final raw = sqlite3.open(path);
    addTearDown(raw.close);
    for (final (column, ours, theirs) in [
      (ClipField.gain.columnName, 0.0, -6.0),
      (ClipField.offset.columnName, 0, 400),
    ]) {
      StudioStore.putConflict(
        raw,
        StudioConflict(
          table: StudioTable.clips.name,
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
      ..apply(
        StudioChange([
          RowEdit.clipFields(_tick.copyWith(gain: -6), {ClipField.gain}),
        ]),
      );

    expect(
      [for (final conflict in store.conflicts) conflict.column],
      [ClipField.offset.columnName],
      reason: "only the conflict on the gain written should be resolved",
    );
    store.apply(StudioChange([RowEdit.clip("tick", null)]));
    expect(
      store.conflicts,
      isEmpty,
      reason: "removing a clip resolves every conflict on it",
    );
    expect(
      store.apply(StudioChange([RowEdit.clip("tick", null)])).count,
      0,
      reason: "removing a clip that is gone again changes nothing",
    );
  });

  test("a sound only a conflict names goes: the conflict names it by its "
      "hash and its audio", () {
    final store = filled();
    final theirs = _sound("theirs", 4.seconds);
    final raw = sqlite3.open(path);
    addTearDown(raw.close);
    final conflict = StudioConflict(
      table: StudioTable.clips.name,
      key: const ["Launch/intro"],
      base: null,
      ours: _voice.toRow(),
      theirs: _voice.copyWith(sound: TalkSound(theirs)).toRow(),
    );
    StudioStore.putConflict(raw, conflict);
    store.refresh();

    expect(store.conflicts, [
      conflict,
    ], reason: "a whole row conflict should read back with its rows");
    expect(
      store
          .apply(
            StudioChange(
              [],
              keptConflicts: [
                (
                  table: conflict.table,
                  row: conflict.key,
                  column: conflict.column,
                ),
              ],
            ),
          )
          .skipped
          .isEmpty,
      isTrue,
      reason: "resolving a conflict keeps ours and clears it",
    );
  });
}
