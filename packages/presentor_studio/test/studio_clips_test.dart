import "dart:io";

import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:sqlite3/sqlite3.dart";
import "package:test/test.dart";

final _voice = StudioClip(
  id: "intro",
  track: ClipTrack.voice,
  file: "audio/intro.wav",
  key: "Launch/intro",
  length: 3200.ms,
  offset: 200.ms,
  trimOut: 3.seconds,
  gain: -3,
);

final _tick = StudioClip(
  id: "tick",
  track: ClipTrack.sound,
  file: "audio/tick.wav",
  key: "Launch/fall/bounce/drop",
  length: 120.ms,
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

  test("schema 3 only adds the clips table", () {
    sqlite3.open(path)
      ..execute(StudioStore.migrations[1].join(";\n"))
      ..execute(
        "INSERT INTO settings (key, setting, value) "
        "VALUES ('Launch/intro', 'hold', 6000)",
      )
      ..userVersion = 2
      ..close();
    final before = _tables(path);

    StudioStore.create(path).close();

    expect(_tables(path).difference(before), {
      StudioStore.clipsTable,
    }, reason: "schema 3 should add the clips table and nothing else");
    expect(
      before.difference(_tables(path)),
      isEmpty,
      reason: "schema 3 should keep every table of schema 2",
    );
    expect(
      StudioStore.read(
        path,
        (store) => store.settings,
      ).valueOf<Duration>(StudioSetting.hold, "Launch/intro"),
      6.seconds,
      reason: "the rows of schema 2 should stay as they were",
    );
  });

  test("clips round trip and give voice holds to what decks play", () {
    final store = StudioStore.create(path);
    addTearDown(store.close);

    store.putClips([_voice, _tick]);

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

    store.write({StudioSetting.hold.on("Launch/intro"): 5.seconds});
    expect(
      store.overrides.valueOf<Duration>(StudioSetting.hold, "Launch/intro"),
      5.seconds,
      reason: "a hold set for the stage should win over its voice clip",
    );

    store.removeClips(["intro"]);
    expect(store.clips, [
      _tick,
    ], reason: "a removed clip should be gone from the file");
  });

  test("an outside clip write is seen and changes what decks play", () async {
    final store = StudioStore.create(path);
    addTearDown(store.close);
    final other = StudioStore.open(path);
    addTearDown(other.close);
    final changes = other.changes(every: 5.ms);
    final next = changes.first;

    store.putClips([_voice]);

    final played = await next.timeout(2.seconds);
    expect(
      played.valueOf<Duration>(StudioSetting.hold, "Launch/intro"),
      3200.ms,
      reason: "another store should see the clip and the hold it gives",
    );
  });

  test("writing a clip resolves the conflicts of the cells it names", () {
    final store = StudioStore.create(path);
    addTearDown(store.close);
    store.putClips([_voice]);
    final raw = sqlite3.open(path);
    addTearDown(raw.close);
    raw.execute(
      "INSERT INTO conflicts (key, setting, base, ours, theirs) VALUES "
      "('intro', 'clips.gain_db', '0.0', '-3.0', '-6.0'), "
      "('intro', 'clips.offset_ms', '0', '200', '400')",
    );
    store
      ..refresh()
      ..putClips(
        [_voice.copyWith(gain: -6)],
        fields: {
          "intro": {ClipField.gain},
        },
      );

    expect(
      [for (final conflict in store.conflicts) conflict.setting],
      ["clips.offset_ms"],
      reason: "only the conflict on the gain written should be resolved",
    );
    store.removeClips(["intro"]);
    expect(
      store.conflicts,
      isEmpty,
      reason: "removing a clip resolves every conflict on it",
    );
  });
}
