import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

final _height = Signal.constant(0.0, debugLabel: "height");

abstract final class _Sounds {
  static const whoosh = SoundKind("whoosh", importance: SoundImportance.low);
  static const pop = SoundKind("pop");
  static const impact = SoundKind("impact", importance: SoundImportance.high);
}

class _Launch extends Slide {
  const _Launch();

  @override
  String get id => "Launch";

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("intro", (ref) sync* {
      yield* ref.waitFor(100.ms);
      yield* ref.beat(
        "rise",
        400.ms,
        (time) => _height(1.0, time),
        sounds: const [_Sounds.whoosh],
      );
      yield* ref.beat(
        "land",
        400.ms,
        (time) => _height(0.0, time),
        marks: const {"touch": 0.25},
        sounds: [_Sounds.pop.at("touch"), _Sounds.impact.atEnd],
      );
      yield* ref.beat(
        "settle",
        200.ms,
        (time) => _height(0.5, time),
        sounds: [_Sounds.impact.atEnd],
      );
    });
  }
}

class _Leaves extends Slide {
  const _Leaves();

  @override
  String get id => "Leaves";

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("intro", (ref) => ref(_height(1.0, 100.ms)));
    yield* ref.beat(
      "leave",
      300.ms,
      (time) => _height(0, time),
      sounds: const [_Sounds.whoosh],
    );
  }
}

class _Clash extends Slide {
  const _Clash();

  @override
  String get id => "Clash";

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("intro", (ref) sync* {
      yield* ref.beat(
        "a",
        200.ms,
        (time) => _height(1.0, time),
        sounds: const [_Sounds.whoosh],
      );
      yield* ref.beat(
        "b",
        200.ms,
        (time) => _height(0.0, time),
        sounds: const [SoundKind("whoosh", importance: SoundImportance.high)],
      );
    });
  }
}

String _hashOf(String name) => [
  for (final unit in name.codeUnits) unit.toRadixString(16).padLeft(2, "0"),
].join().padRight(64, "0").substring(0, 64);

StudioSound _sound(String name) => StudioSound(
  hash: _hashOf(name),
  name: name,
  format: "wav",
  length: 300.ms,
  loudness: -18,
  peak: -10,
);

SoundLibrary _library() => SoundLibrary(
  {
    for (final name in ["whoosh_a", "pop_a", "impact_a"])
      _hashOf(name): _sound(name),
  },
  {
    "whoosh": [_hashOf("whoosh_a")],
    "pop": [_hashOf("pop_a")],
    "impact": [_hashOf("impact_a")],
  },
);

void main() {
  setUp(Playthrough.forgetShared);

  test("marks and a beat's end send cues, as stages and beats do", () {
    final presentor = Presentor(signals: Signals(), slides: const [_Launch()]);
    addTearDown(presentor.dispose);
    final cues = <StudioCue>[];
    presentor.addCueListener(cues.add);

    for (var time = Duration.zero; time <= 1500.ms; time += 50.ms) {
      presentor.tick(time);
    }

    expect(
      [
        for (final cue in cues)
          if (cue.kind == StudioKind.mark) (cue.key, cue.at),
      ],
      [
        ("Launch/intro/rise@end", 500.ms),
        ("Launch/intro/land@touch", 600.ms),
        ("Launch/intro/land@end", 900.ms),
        ("Launch/intro/settle@end", 1100.ms),
      ],
      reason:
          "each mark should be cued at its moment, and each beat's end "
          "under its reserved mark end",
    );
    expect(
      [
        for (final cue in cues)
          if (cue.kind == StudioKind.beat) cue.key,
      ],
      ["Launch/intro/rise", "Launch/intro/land", "Launch/intro/settle"],
      reason: "each beat should be told once, at its start",
    );
  });

  test("a beat of the slide's exit keeps its sounds", () {
    final timeline = StudioTimeline.of(
      Playthrough(const [_Leaves()]),
      studio: StudioLayer.none,
    );
    expect(
      timeline.silentHits.map((hit) => (hit.key, hit.kind, hit.muted)),
      [("Leaves/leave", _Sounds.whoosh, false)],
      reason:
          "a sound of the exit should be asked for, and be said to be "
          "missing without a library",
    );
  });

  test("the play records each beat's sounds by the cue they play at", () {
    final beats = Playthrough(const [_Launch()]).steps(0).first.beats;
    expect(
      [for (final beat in beats) beat.sounds],
      [
        {"Launch/intro/rise": _Sounds.whoosh},
        {
          "Launch/intro/land@touch": _Sounds.pop,
          "Launch/intro/land@end": _Sounds.impact,
        },
        {"Launch/intro/settle@end": _Sounds.impact},
      ],
      reason: "a beat should record each kind it hits under its cue's key",
    );
  });

  test("a beat refuses a sound at a missing mark, two at one moment and a "
      "mark named end", () {
    expect(
      () => Beat(
        "land",
        400.ms,
        (time) => _height(0.0, time),
        sounds: [_Sounds.pop.at("touch")],
      ),
      throwsArgumentError,
      reason: "a kind can only hit a mark its beat names",
    );
    expect(
      () => Beat(
        "land",
        400.ms,
        (time) => _height(0.0, time),
        sounds: const [_Sounds.pop, _Sounds.whoosh],
      ),
      throwsArgumentError,
      reason: "two sounds should not hit one moment of a beat",
    );
    expect(
      () => Beat(
        "land",
        400.ms,
        (time) => _height(0.0, time),
        marks: const {"end": 0.5},
      ),
      throwsArgumentError,
      reason: "the mark end is the name of the beat's end",
    );
  });

  test("one kind twice at a moment is one sound; two importances are "
      "refused by name", () {
    final pop = [
      for (final _ in [1, 2]) SoundKind(["p", "o", "p"].join()),
    ];
    final beat = Beat(
      "land",
      400.ms,
      (time) => _height(0.0, time),
      sounds: pop,
    );
    expect(
      beat.sounds.length,
      2,
      reason: "the same kind given twice, built at run time, should be taken",
    );
    expect(
      () => Beat(
        "land",
        400.ms,
        (time) => _height(0.0, time),
        sounds: const [
          _Sounds.pop,
          SoundKind("pop", importance: SoundImportance.high),
        ],
      ),
      throwsA(
        isA<ArgumentError>().having(
          (error) => "${error.message}",
          "message",
          allOf(contains("normal"), contains("high")),
        ),
      ),
      reason: "one kind at two importances should be refused naming both",
    );
  });

  test("a beat's cues are its start, its marks and its end", () {
    final beat = Playthrough(const [_Launch()]).steps(0).first.beats[1];
    expect(
      [for (final cue in beat.cues) (cue.key, cue.kind, cue.at)],
      [
        ("Launch/intro/land", StudioKind.beat, Duration.zero),
        ("Launch/intro/land@touch", StudioKind.mark, 100.ms),
        ("Launch/intro/land@end", StudioKind.mark, 400.ms),
      ],
      reason:
          "a beat should cue its start, each mark and its end, from its "
          "start",
    );
  });

  test("the timeline JSON carries each cue's kind with its importance", () {
    final timeline = StudioTimeline.of(
      Playthrough(const [_Launch()]),
      studio: StudioLayer.none.withLibrary(_library()),
    );
    expect(timeline.json["kinds"], {
      "Launch/intro/rise": {"name": "whoosh", "importance": "low"},
      "Launch/intro/land@touch": {"name": "pop", "importance": "normal"},
      "Launch/intro/land@end": {"name": "impact", "importance": "high"},
      "Launch/intro/settle@end": {"name": "impact", "importance": "high"},
    }, reason: "a reader of the timeline should find each cue's kind by key");
  });

  test("a pin of another kind's sound and a cut that keeps nothing are "
      "named", () {
    final stray = StudioClip(
      track: ClipTrack.pick,
      key: "Launch/intro/rise",
      sound: PinnedSound(_hashOf("pop_a")),
    );
    final empty = StudioClip(
      track: ClipTrack.pick,
      key: "Launch/intro/land@touch",
      sound: PinnedSound(_hashOf("pop_a")),
      cutIn: 500.ms,
    );
    final timeline = StudioTimeline.of(
      Playthrough(const [_Launch()]),
      studio: StudioLayer(Overrides.none, [stray, empty], library: _library()),
    );
    expect(
      [for (final clip in timeline.strayPins) clip.key],
      ["Launch/intro/rise"],
      reason: "a whoosh beat pinned to a pop should be named",
    );
    expect(
      [for (final clip in timeline.emptyPicks) clip.key],
      ["Launch/intro/land@touch"],
      reason: "a pick cut past its 300 ms sound should be named",
    );
    expect(
      [timeline.json["strayPins"], timeline.json["emptyPicks"]],
      [
        [
          {
            "key": "Launch/intro/rise",
            "sound": _hashOf("pop_a"),
            "kind": "whoosh",
          },
        ],
        [
          {
            "key": "Launch/intro/land@touch",
            "sound": _hashOf("pop_a"),
            "kind": "pop",
          },
        ],
      ],
      reason: "studio check should read both",
    );
  });

  test("a pick cut out past the end of a sound it keeps some of is not "
      "named empty", () {
    final long = StudioClip(
      track: ClipTrack.pick,
      key: "Launch/intro/land@touch",
      sound: const AutoSound(),
      cutOut: 400.ms,
    );
    final timeline = StudioTimeline.of(
      Playthrough(const [_Launch()]),
      studio: StudioLayer(Overrides.none, [long], library: _library()),
    );
    expect(
      timeline.emptyPicks,
      isEmpty,
      reason:
          "a pick cut out at 400 ms of a 300 ms sound plays all of it, so "
          "check should not name it",
    );
    expect(
      [
        for (final clip in timeline.clips)
          if (clip.key == "Launch/intro/land@touch") clip.played,
      ],
      [300.ms],
      reason: "the pick should play its whole 300 ms sound",
    );
  });

  test("a beat with several sounds plays each at its hit", () {
    final timeline = StudioTimeline.of(
      Playthrough(const [_Launch()]),
      studio: StudioLayer.none.withLibrary(_library()),
    );

    expect(
      [
        for (final clip in timeline.clips)
          (clip.key, clip.sound.name, clip.start),
      ],
      [
        ("Launch/intro/rise", "whoosh_a", 100.ms),
        ("Launch/intro/land@touch", "pop_a", 600.ms),
        ("Launch/intro/land@end", "impact_a", 900.ms),
        ("Launch/intro/settle@end", "impact_a", 1100.ms),
      ],
      reason:
          "each kind should play a pick at its start, mark or end, two on "
          "the beat land",
    );
    final land = timeline.stages.single.beats[1];
    expect(
      [for (final clip in land.clips) clip.key],
      ["Launch/intro/land@touch", "Launch/intro/land@end"],
      reason: "a beat should list the clips at its marks and end",
    );
  });

  test("a plain sound clip plays at a mark", () {
    final tick = _sound("tick");
    final timeline = StudioTimeline.of(
      Playthrough(const [_Launch()]),
      studio: StudioLayer(Overrides.none, [
        StudioClip(
          id: "tick",
          track: ClipTrack.sound,
          key: "Launch/intro/land@touch",
          sound: TalkSound(tick),
        ),
      ]),
    );
    expect(
      [
        for (final clip in timeline.clips)
          if (clip.clip.track == ClipTrack.sound) (clip.key, clip.start),
      ],
      [("Launch/intro/land@touch", 600.ms)],
      reason: "a sound clip keyed by a mark should start at that mark",
    );
    expect(
      timeline.unreachedClips,
      isEmpty,
      reason: "a sound clip on a mark the play has is reached",
    );
  });

  test("a kind without sounds, an orphaned pick row and a missing pin are "
      "named", () {
    final library = SoundLibrary(
      {_hashOf("whoosh_a"): _sound("whoosh_a")},
      {
        "whoosh": [_hashOf("whoosh_a")],
      },
    );
    final orphan = StudioClip(
      track: ClipTrack.pick,
      key: "Launch/intro/gone",
      sound: const AutoSound(),
      gain: -3,
    );
    final lost = StudioClip(
      track: ClipTrack.pick,
      key: "Launch/intro/rise",
      sound: PinnedSound(_hashOf("whoosh_z")),
    );
    final timeline = StudioTimeline.of(
      Playthrough(const [_Launch()]),
      studio: StudioLayer(Overrides.none, [orphan, lost], library: library),
    );

    expect(timeline.silentKinds, [
      "impact",
      "pop",
    ], reason: "the kinds with no group should be named and stay silent");
    expect(timeline.unreachedClips, [
      orphan,
    ], reason: "a pick row no sound of a beat hits should be named");
    expect(timeline.unknownPins, [
      lost,
    ], reason: "a pin of a sound the library lacks should be named");
    expect(
      [for (final clip in timeline.clips) clip.key],
      isNot(contains("Launch/intro/rise")),
      reason: "a pin the library lacks should play nothing",
    );
    expect(timeline.json["unknownPins"], [
      {"key": "Launch/intro/rise", "sound": _hashOf("whoosh_z")},
    ], reason: "studio check should read the missing pins");
  });

  test("a kind given two importances keeps each in the timeline", () {
    final timeline = StudioTimeline.of(
      Playthrough(const [_Clash()]),
      studio: StudioLayer.none.withLibrary(_library()),
    );
    expect(
      timeline.json["kinds"],
      {
        "Clash/intro/a": {"name": "whoosh", "importance": "low"},
        "Clash/intro/b": {"name": "whoosh", "importance": "high"},
      },
      reason:
          "the timeline should carry both importances, which doctor compares "
          "across the folder",
    );
    expect(
      [for (final clip in timeline.clips) clip.level],
      [SoundImportance.low.level, SoundImportance.high.level],
      reason: "each pick should still play at its own beat's importance",
    );
  });
}
