import "package:presentor_timing/presentor_timing.dart";
import "package:test/test.dart";

StudioSound _sound(
  String name, {
  Duration length = const Duration(seconds: 4),
  Duration start = Duration.zero,
  Duration? end,
}) => StudioSound(
  hash: _hashOf(name),
  name: name,
  format: "wav",
  length: length,
  start: start,
  end: end,
);

/// A made up sha256 of the audio called [name], the same for one name.
String _hashOf(String name) => [
  for (final unit in name.codeUnits) unit.toRadixString(16).padLeft(2, "0"),
].join().padRight(64, "0").substring(0, 64);

StudioClip _voice(
  String key, {
  Duration offset = Duration.zero,
  Duration? cutIn,
  Duration? cutOut,
}) => StudioClip(
  track: ClipTrack.voice,
  key: key,
  sound: _sound(key.split("/").last),
  offset: offset,
  cutIn: cutIn,
  cutOut: cutOut,
);

StudioClip _tick(String id, String key, StudioSound sound) =>
    StudioClip(id: id, track: ClipTrack.sound, key: key, sound: sound);

void main() {
  group("sounds apart from clips", () {
    test("one sound placed by two clips, measured once for both", () {
      final tick = _sound("tick", length: 600.ms, start: 100.ms, end: 400.ms);
      final first = _tick("tick", "Launch/fall/bounce/drop", tick);
      final second = _tick("tock", "Launch/intro/rise", tick);

      expect(
        [first.played, second.played],
        [300.ms, 300.ms],
        reason: "both clips should play where the one sound sounds",
      );
      expect(
        first.sound,
        same(second.sound),
        reason: "both clips should play the one sound of their audio",
      );
    });

    test("a sound checks what was measured of it", () {
      expect(
        () => StudioSound(
          hash: _hashOf("a"),
          name: "a",
          format: "wav",
          length: Duration.zero,
        ),
        throwsFormatException,
        reason: "an empty sound is no sound",
      );
      expect(
        () => StudioSound(
          hash: _hashOf("a"),
          name: "a",
          format: "wav",
          length: 1.seconds,
          end: 2.seconds,
        ),
        throwsFormatException,
        reason: "a sound cannot sound past its end",
      );
    });
  });

  group("tracks", () {
    test("a voice is keyed by its stage, so a second one replaces it", () {
      final first = _voice("Launch/intro");
      final second = StudioClip(
        track: ClipTrack.voice,
        key: "Launch/intro",
        sound: _sound("take2"),
      );

      expect(
        [first.id, second.id],
        ["Launch/intro", "Launch/intro"],
        reason: "two voices on one stage should share their id, the stage",
      );
      expect(
        () => StudioClip(
          id: "intro_2",
          track: ClipTrack.voice,
          key: "Launch/intro",
          sound: _sound("take2"),
        ),
        throwsFormatException,
        reason: "a voice cannot take an id of its own",
      );
      expect(
        () => _tick("Launch/intro", "Launch/intro", _sound("tick")),
        throwsFormatException,
        reason: "a sound's id can never be the id of a voice",
      );
    });

    test("each track says what it may do", () {
      bool reached(StudioKind kind, String key) =>
          kind == StudioKind.beat && key == "Launch/intro/rise";

      expect(
        ClipTrack.voice.reaches("Launch/intro/rise", reached),
        isFalse,
        reason: "a voice plays with a stage only",
      );
      expect(
        ClipTrack.sound.reaches("Launch/intro/rise", reached),
        isTrue,
        reason: "a sound may play with a beat",
      );
      expect(
        {for (final track in ClipTrack.values) track.name: track.playsOn},
        {"voice": false, "sound": false, "pick": false, "music": true},
        reason: "only music starts once and plays on across stages",
      );
      expect(
        [
          for (final track in ClipTrack.values)
            if (track.picks) track,
        ],
        [ClipTrack.pick],
        reason: "only the pick track plays with a kind's cue",
      );
    });

    test("a clip set to the sound track is trimmed to its sound", () {
      final quiet = _sound("whoosh", start: 200.ms, end: 3.seconds);
      final voice = StudioClip(
        track: ClipTrack.voice,
        key: "Launch/intro",
        sound: quiet,
      );

      final sound = voice.copyWith(track: ClipTrack.sound);

      expect(voice.played, 4.seconds, reason: "a voice plays its sound whole");
      expect(
        (sound.id, sound.from, sound.to),
        ("whoosh", 200.ms, 3.seconds),
        reason:
            "as a sound it should get the sound's name as id and play only "
            "where it sounds",
      );
      expect(
        sound.copyWith(cutIn: () => 100.ms).from,
        100.ms,
        reason: "a cut of the clip wins over the sound's trim",
      );
    });
  });

  group("bounded values", () {
    test("an out past the end of the sound is refused", () {
      expect(
        () => _voice("Launch/intro", cutOut: 60.seconds),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            "message",
            contains("past its end at 4000ms"),
          ),
        ),
        reason: "an out past the sound's length should be refused, saying so",
      );
    });

    test("a gain that is not finite is refused", () {
      for (final text in ["Infinity", "NaN", "-Infinity", "1e999"]) {
        expect(
          () => StudioValue.decibels.parse(text),
          throwsFormatException,
          reason: "$text is no gain",
        );
      }
      expect(
        () => StudioClip(
          id: "tick",
          track: ClipTrack.sound,
          key: "Launch/intro",
          sound: _sound("tick"),
          gain: double.infinity,
        ),
        throwsFormatException,
        reason: "a clip should refuse a gain that is not finite",
      );
    });

    test("a clip checks its key and its cut", () {
      expect(
        () => _voice("Launch/intro/rise@top"),
        throwsFormatException,
        reason: "a clip is tied to a stage or a beat, never a mark",
      );
      expect(
        () => _voice("Launch/intro", cutIn: 3.seconds, cutOut: 2.seconds),
        throwsFormatException,
        reason: "a cut must keep some of the sound",
      );
    });

    test("signed times and decibels read back what they show", () {
      final samples = <StudioValue, Map<String, Object>>{
        StudioValue.offset: {
          "-0.2s": -200.ms,
          "120ms": 120.ms,
          "1.5s": 1500.ms,
        },
        StudioValue.decibels: {"-6dB": -6.0, "3": 3.0, "-1.5db": -1.5},
      };
      for (final MapEntry(key: kind, value: texts) in samples.entries) {
        for (final MapEntry(key: text, value: value) in texts.entries) {
          expect(kind.parse(text), value, reason: "$kind should read $text");
          expect(
            kind.parse(kind.show(value)),
            value,
            reason: "$kind should read back what it shows of $value",
          );
          expect(
            kind.load(kind.store(value)),
            value,
            reason: "$kind should load what it stores of $value",
          );
        }
      }
    });
  });

  group("voice holds", () {
    test("a stage without a hold holds until its voice clip ends", () {
      final layer = StudioLayer(Overrides.none, [
        _voice(
          "Launch/intro",
          offset: 300.ms,
          cutIn: 500.ms,
          cutOut: 3.seconds,
        ),
        _voice("Launch/orbit"),
      ]);

      expect(
        layer.overrides.valueOf<Duration>(StudioSetting.hold, "Launch/intro"),
        2800.ms,
        reason: "the hold should be the offset plus the cut length",
      );
      expect(
        layer.overrides.valueOf<Duration>(StudioSetting.hold, "Launch/orbit"),
        4.seconds,
        reason: "an uncut voice holds for its whole sound",
      );
      expect(
        layer.sourceOf(StudioSetting.hold, "Launch/orbit"),
        StudioSource.voice,
        reason: "the hold should keep that its voice gave it",
      );
    });

    test("a hold wins over the clip", () {
      final layer = StudioLayer(
        Overrides({StudioSetting.hold.on("Launch/intro"): 1.seconds}),
        [_voice("Launch/intro")],
      );

      expect(
        layer.overrides.valueOf<Duration>(StudioSetting.hold, "Launch/intro"),
        1.seconds,
        reason: "an explicit hold should win over the voice clip",
      );
      expect(
        layer.sourceOf(StudioSetting.hold, "Launch/intro"),
        StudioSource.studio,
        reason: "the hold comes from the studio setting",
      );
    });

    test("only voice clips hold their stage, never below zero", () {
      final layer = StudioLayer(Overrides.none, [
        _tick("tick", "Launch/intro", _sound("tick", length: 9.seconds)),
        _voice("Launch/orbit", offset: -5.seconds),
      ]);

      expect(
        layer.overrides.valueOf<Duration>(StudioSetting.hold, "Launch/intro"),
        isNull,
        reason: "a sound clip should never hold a stage",
      );
      expect(
        layer.overrides.valueOf<Duration>(StudioSetting.hold, "Launch/orbit"),
        Duration.zero,
        reason: "a clip that ends before its stage starts holds it for nothing",
      );
      expect(
        layer.sourceOf(StudioSetting.hold, "Launch/intro"),
        StudioSource.code,
        reason: "a stage without a hold or a voice keeps its code",
      );
    });
  });

  group("one clip placement", () {
    test("clips play for every cue their key covers, in order", () {
      final tick = _tick(
        "tick",
        "Launch/fall/bounce/drop",
        _sound("tick", length: 100.ms),
      ).copyWith(offset: -20.ms);
      final second = _tick(
        "second",
        "Launch/fall/bounce#2/drop",
        _sound("tock", length: 100.ms),
      );
      final voice = _voice("Launch/fall");

      final placed = placeClips(
        [
          (key: "Launch/fall", kind: StudioKind.stage, at: 500.ms, sound: null),
          (
            key: "Launch/fall/bounce#1/drop",
            kind: StudioKind.beat,
            at: 500.ms,
            sound: null,
          ),
          (
            key: "Launch/fall/bounce#2/drop",
            kind: StudioKind.beat,
            at: 800.ms,
            sound: null,
          ),
        ],
        [tick, second, voice, voice.copyWith(key: "Launch/fall/bounce/drop")],
      );

      expect(
        [
          for (final clip in placed)
            (clip.clip.id, clip.key, clip.round, clip.start),
        ],
        [
          ("tick", "Launch/fall/bounce#1/drop", 1, 480.ms),
          ("Launch/fall", "Launch/fall", null, 500.ms),
          ("tick", "Launch/fall/bounce#2/drop", 2, 780.ms),
          ("second", "Launch/fall/bounce#2/drop", 2, 800.ms),
        ],
        reason:
            "a key without rounds plays every round, a key with one only "
            "that round, each at its cue moved by its offset; a voice on a "
            "beat plays nowhere",
      );
    });

    test("music starts once at the first start of its stage and plays on "
        "across stages, even in a looped chapter", () {
      final bed = StudioClip(
        id: "bed",
        track: ClipTrack.music,
        key: "Breath/in",
        sound: _sound("bed", length: 30.seconds),
      );

      final placed = placeClips(
        [
          (
            key: "Breath#1/in",
            kind: StudioKind.stage,
            at: 1.seconds,
            sound: null,
          ),
          (
            key: "Breath#1/out",
            kind: StudioKind.stage,
            at: 3.seconds,
            sound: null,
          ),
          (
            key: "Breath#2/in",
            kind: StudioKind.stage,
            at: 5.seconds,
            sound: null,
          ),
          (
            key: "Breath#3/in",
            kind: StudioKind.stage,
            at: 9.seconds,
            sound: null,
          ),
        ],
        [bed],
      );

      expect(
        [for (final clip in placed) (clip.key, clip.start, clip.end)],
        [("Breath#1/in", 1.seconds, 31.seconds)],
        reason:
            "music should start once, at the first round, and play on "
            "until it ends, never again per round",
      );
    });

    test("a later music clip takes over with a short fade", () {
      final first = StudioClip(
        id: "first",
        track: ClipTrack.music,
        key: "Launch/intro",
        sound: _sound("first", length: 30.seconds),
      );
      final second = StudioClip(
        id: "second",
        track: ClipTrack.music,
        key: "Launch/fall",
        sound: _sound("second", length: 2.seconds),
      );

      final placed = placeClips(
        [
          (
            key: "Launch/intro",
            kind: StudioKind.stage,
            at: 1.seconds,
            sound: null,
          ),
          (
            key: "Launch/fall",
            kind: StudioKind.stage,
            at: 6.seconds,
            sound: null,
          ),
        ],
        [first, second],
      );

      expect(
        [
          for (final clip in placed)
            (clip.clip.id, clip.start, clip.end, clip.fadeAt),
        ],
        [
          ("first", 1.seconds, 6.seconds + ClipTrack.handover, 6.seconds),
          ("second", 6.seconds, 8.seconds, null),
        ],
        reason:
            "the first piece should fade out over the handover once the "
            "second starts, and the second should play to its end",
      );
    });

    test("rounds read through the key grammar", () {
      expect(
        [
          ScriptKey.roundOf("Launch/fall/bounce#12/drop"),
          ScriptKey.roundOf("Launch/a#2/b#3/c"),
          ScriptKey.roundOf("Launch/fall"),
        ],
        [12, 3, null],
        reason: "the round is the one of the innermost loop",
      );
    });
  });
}
