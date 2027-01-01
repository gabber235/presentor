import "dart:convert";

import "package:presentor_timing/presentor_timing.dart";
import "package:presentor_timing/takes.dart";
import "package:test/test.dart";

final _sound = StudioSound(
  hash: "a" * 64,
  name: "bell",
  format: "wav",
  length: 10.seconds,
);
final _placed = PlacedClip(
  StudioClip(
    id: "bell",
    track: ClipTrack.sound,
    key: "one/go",
    sound: TalkSound(_sound),
  ),
  _sound,
  "one/go",
  Duration.zero,
  cents: 23,
  level: -4,
);
final _mix = ClipMix.levelled(
  _placed,
  delay: Duration.zero,
  seek: 1.seconds,
  plays: 8.seconds,
  startsAt: .8,
  fades: const [],
);

PerformanceTake take(
  List<(Duration, String, Map<String, Object?>)> events, {
  Duration? end,
}) {
  final records = <TakeRecord>[
    const TakeVisit(
      order: 1,
      at: Duration.zero,
      id: "v1",
      key: "one/go",
      slide: 0,
      stage: 0,
      within: Duration.zero,
      entry: VisitEntry.start,
    ),
    for (final (index, (at, operation, result)) in events.indexed)
      TakeOutcome(
        order: index + 2,
        at: at,
        id: "a$index",
        visit: "v1",
        operation: operation,
        result: result,
        origin: TakeOrigin.script,
      ),
    TakeEnd(order: events.length + 2, at: end ?? 10.seconds),
  ];
  final manifest = TakeManifest(
    id: "audio",
    talk: "demo",
    title: "Demo",
    started: DateTime.utc(2026),
    slides: const ["one"],
    played: Overrides.none,
    studio: StudioLayer.none,
    initial: const {"audio": 1},
  );
  final read = readTakeLog(
    utf8.encode(encodeTakeHeader(manifest) + encodeTakeBatch(records)),
  );
  expect(
    read.problems,
    isEmpty,
    reason: "resolved audio should survive a durable log round trip",
  );
  return read.take!;
}

void main() {
  test("resolved sources retain their exact pitch, seek and gain", () {
    final json =
        jsonDecode(jsonEncode(TakeAudio(_mix).toJson(part: "effects")))
            as Map<String, Object?>;
    final result = TakeAudio.decode(json);
    expect(
      (
        result.placed.sound.hash,
        result.placed.cents,
        result.placed.gain,
        result.seek,
        result.plays,
      ),
      (_sound.hash, 23, -4, 1.seconds, 8.seconds),
      reason: "playback should use the resolved recording and pitch",
    );
  });
  for (final (what, part, sound) in [
    ("an effect the library picked", "effects", const AutoSound()),
    ("a pinned effect", "effects", PinnedSound(_sound.hash)),
    ("a bed of the library", "music", PinnedSound(_sound.hash)),
  ]) {
    test("$what is heard again from the library, as $part", () {
      final pick = ClipMix.levelled(
        PlacedClip(
          StudioClip(track: ClipTrack.pick, key: "one/go/hit", sound: sound),
          _sound,
          "one/go/hit",
          Duration.zero,
        ),
        delay: Duration.zero,
        seek: Duration.zero,
        plays: 8.seconds,
        startsAt: 1,
        fades: const [],
      );
      final performance = take([
        (Duration.zero, "audio.start@1", TakeAudio(pick).toJson(part: part)),
      ]);
      final resolved = ResolvedTake(performance);
      final heard = resolved.recordedSound.single;
      const folders = AudioFolders(talk: "talk", library: "library");
      expect(
        folders.sourceOf(heard.placed),
        "library/${_sound.file}",
        reason: "its audio was pinned in the library of the recording",
      );
      expect(
        [
          for (final channel in ["voice", "effects", "music"])
            if (resolved.recordedMix(parts: {channel}).isNotEmpty) channel,
        ],
        [part],
        reason: "a film without $part should leave it out",
      );
    });
  }

  test("review pauses audio and a trim resumes its original sample", () {
    final performance = take([
      (Duration.zero, "audio.start@1", TakeAudio(_mix).toJson(part: "voice")),
      (2.seconds, "audio.pause@1", {"voice": "a0"}),
      (5.seconds, "audio.resume@1", {"voice": "a0"}),
      (7.seconds, "audio.stop@1", {"voice": "a0", "fadeUs": 200000}),
    ]);
    final mix = ResolvedTake(performance, [
      TrimTake(1.seconds, 8.seconds),
    ]).recordedSound;
    expect(mix.map((clip) => (clip.delay, clip.seek, clip.plays)), [
      (Duration.zero, 2.seconds, 1.seconds),
      (4.seconds, 3.seconds, 2200.ms),
    ], reason: "review must add silence without consuming the recording");
    expect(
      mix.last.levelAt(2200.ms),
      0,
      reason: "a cancelled voice should finish its recorded release",
    );
  });
  group("going back to an earlier stage", () {
    PerformanceTake reviewed(Duration resumed) => take([
      (Duration.zero, "audio.start@1", TakeAudio(_mix).toJson(part: "voice")),
      (2.seconds, "audio.pause@1", {"voice": "a0", "fadeUs": 400000}),
      (resumed, "audio.resume@1", {"voice": "a0"}),
      (7.seconds, "audio.stop@1", {"voice": "a0", "fadeUs": 0}),
    ]);

    test("fades the sound out as it was heard, and goes on from the pause", () {
      final mix = ResolvedTake(reviewed(5.seconds)).recordedSound;
      expect(
        [for (final clip in mix) (clip.delay, clip.seek, clip.plays)],
        [
          (Duration.zero, 1.seconds, 2.seconds),
          (2.seconds, 3.seconds, 400.ms),
          (5.seconds, 3.seconds, 2.seconds),
        ],
        reason: "the tail should not use up the recording",
      );
      expect(
        [mix[1].levelAt(Duration.zero), mix[1].levelAt(200.ms)],
        [closeTo(.8, .001), closeTo(.4, .001)],
        reason: "the tail should fade from the level it had",
      );
    });

    test("ends the fade when the sound goes on during it", () {
      final mix = ResolvedTake(reviewed(2100.ms)).recordedSound;
      expect(
        [for (final clip in mix) (clip.delay, clip.plays)],
        [(Duration.zero, 2.seconds), (2.seconds, 100.ms), (2100.ms, 4900.ms)],
        reason: "the sound should never be heard twice at once",
      );
    });
  });
  test("correction before a scheduled hit leaves it unheard", () {
    final delayed = ClipMix.levelled(
      _placed,
      delay: 1.seconds,
      seek: Duration.zero,
      plays: 1.seconds,
      startsAt: 1,
      fades: const [],
    );
    final performance = take([
      (
        Duration.zero,
        "audio.start@1",
        TakeAudio(delayed).toJson(part: "effects"),
      ),
      (100.ms, "audio.stop@1", {"voice": "a0", "fadeUs": 0}),
    ]);
    expect(
      ResolvedTake(performance).recordedSound,
      isEmpty,
      reason: "a cancelled pending sound must never return in replay",
    );
  });
  test("a pending hit keeps the rest of its delay during review", () {
    final delayed = ClipMix.levelled(
      _placed,
      delay: 1.seconds,
      seek: Duration.zero,
      plays: 1.seconds,
      startsAt: 1,
      fades: const [],
    );
    final performance = take([
      (
        Duration.zero,
        "audio.start@1",
        TakeAudio(delayed).toJson(part: "effects"),
      ),
      (200.ms, "audio.pause@1", {"voice": "a0"}),
      (3.seconds, "audio.resume@1", {"voice": "a0"}),
    ]);
    final mix = ResolvedTake(performance).recordedSound.single;
    expect(
      mix.delay,
      3800.ms,
      reason: "the 800 ms pending wait must follow the return",
    );
  });
  test("looped accompaniment retains its source phase after a trim", () {
    final loop = ClipMix.levelled(
      _placed,
      delay: Duration.zero,
      seek: 1.seconds,
      plays: 2.seconds,
      startsAt: 1,
      fades: const [],
    );
    final performance = take([
      (
        Duration.zero,
        "audio.start@1",
        {...TakeAudio(loop).toJson(part: "music"), "repeatUs": 2000000},
      ),
      (7.seconds, "audio.stop@1", {"voice": "a0", "fadeUs": 0}),
    ]);
    final mix = ResolvedTake(performance, [
      TrimTake(3.seconds, 6.seconds),
    ]).recordedSound;
    expect(
      mix.map((item) => (item.delay, item.seek, item.plays)),
      [
        (Duration.zero, 2.seconds, 1.seconds),
        (1.seconds, 1.seconds, 2.seconds),
      ],
      reason:
          "trimmed music should continue at its original sample and loop seam",
    );
    expect(
      (
        ResolvedTake(performance).recordedMix(parts: {"music"}).length,
        ResolvedTake(performance).recordedMix(parts: {"effects"}).length,
      ),
      (ResolvedTake(performance).recordedSound.length, 0),
      reason: "export should preserve the recorded mixer channel",
    );
  });
  test("channel changes affect active voices and are retained offline", () {
    final performance = take([
      (Duration.zero, "audio.start@1", TakeAudio(_mix).toJson(part: "music")),
      (2.seconds, "audio.gain@1", {"part": "music", "gain": .25}),
      (4.seconds, "audio.stop@1", {"voice": "a0", "fadeUs": 0}),
    ]);
    final mix = ResolvedTake(performance).recordedSound;
    expect(
      mix.map((clip) => (clip.delay, clip.startsAt)),
      [(Duration.zero, .8), (2.seconds, .2)],
      reason: "the recorded mixer setting should be heard on the same samples",
    );
  });
  test(
    "private recorded speech stays silent until the replay explicitly reveals it",
    () {
      final performance = take([
        (
          Duration.zero,
          "audio.start@1",
          {...TakeAudio(_mix).toJson(part: "voice"), "secret": true},
        ),
      ]);
      final resolved = ResolvedTake(performance);
      expect(
        resolved.recordedMix(includeSecrets: false),
        isEmpty,
        reason:
            "a covered preview or film must not disclose recorded private speech",
      );
      expect(
        resolved.recordedMix(includeSecrets: true),
        isNotEmpty,
        reason:
            "an explicitly revealed replay should retain its recorded speech",
      );
    },
  );
  test(
    "unsupported audio operations fail with an explicit compatibility message",
    () {
      final performance = take([(Duration.zero, "audio.start@2", const {})]);
      expect(
        () => ResolvedTake(performance).recordedSound,
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            "message",
            contains("audio.start@2"),
          ),
        ),
        reason: "a newer recording must not be replayed as silence",
      );
    },
  );
  test("editing a result preserves the original and is durable", () {
    final performance = take([
      (Duration.zero, "prize.draw@1", {"prize": 3}),
    ]);
    final edit = TakeEdit.fromJson(
      jsonDecode(jsonEncode(const ReplaceOutcome("a0", {"prize": 7}).toJson())),
    );
    final resolved = ResolvedTake(performance, [edit]);
    expect(resolved.outcomes.single.record.result, {
      "prize": 7,
    }, reason: "the editor should see the replacement value");
    expect(performance.outcomes["a0"]!.result, {
      "prize": 3,
    }, reason: "editing must retain the immutable performed result");
  });
}
