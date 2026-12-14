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
        sound: _Sounds.whoosh,
      );
      yield* ref.beat(
        "land",
        400.ms,
        (time) => _height(0.0, time),
        marks: const {"touch": 0.25},
        sound: _Sounds.pop.at("touch"),
      );
      yield* ref.beat(
        "settle",
        200.ms,
        (time) => _height(0.5, time),
        sound: _Sounds.impact.atEnd,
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

void main() {
  setUp(Playthrough.forgetShared);

  test("a beat's sound cue carries its kind at its start, mark or end", () {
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
          if (cue.sound case final sound?) (cue.key, sound.name, cue.at),
      ],
      [
        ("Launch/intro/rise", "whoosh", 100.ms),
        ("Launch/intro/land", "pop", 600.ms),
        ("Launch/intro/settle", "impact", 1100.ms),
      ],
      reason:
          "whoosh should hit the start of rise, pop the mark a quarter into "
          "land, and impact the end of settle",
    );
    expect(
      [
        for (final cue in cues)
          if (cue.sound == null && cue.kind == StudioKind.beat) cue.key,
      ],
      ["Launch/intro/rise", "Launch/intro/land", "Launch/intro/settle"],
      reason: "each beat should still be told once without a sound",
    );
  });

  test("the play records each beat's kind and where it hits", () {
    final beats = Playthrough(const [_Launch()]).steps(0).first.beats;
    expect(
      [for (final beat in beats) (beat.sound?.name, beat.soundAt)],
      [("whoosh", Duration.zero), ("pop", 100.ms), ("impact", 200.ms)],
      reason: "a beat should record its kind and when in it the kind hits",
    );
  });

  test("a sound at a mark the beat does not have is refused", () {
    expect(
      () => Beat(
        "land",
        400.ms,
        (time) => _height(0.0, time),
        sound: _Sounds.pop.at("touch"),
      ),
      throwsArgumentError,
      reason: "a kind can only hit a mark its beat names",
    );
  });

  test("the studio timeline plays a pick from the library for each kind", () {
    final library = SoundLibrary(
      {
        for (final name in ["whoosh_a", "pop_a"]) _hashOf(name): _sound(name),
      },
      {
        "whoosh": [_hashOf("whoosh_a")],
        "pop": [_hashOf("pop_a")],
      },
    );
    final timeline = StudioTimeline.of(
      Playthrough(const [_Launch()]),
      studio: StudioLayer.none.withLibrary(library),
    );

    expect(
      [for (final clip in timeline.clips) (clip.key, clip.clip.sound!.name)],
      [("Launch/intro/rise", "whoosh_a"), ("Launch/intro/land", "pop_a")],
      reason: "each kind with sounds should play a pick on its beat",
    );
    expect(timeline.silentKinds, [
      "impact",
    ], reason: "the kind with no group should be named and stay silent");
    expect(timeline.json["silentKinds"], [
      "impact",
    ], reason: "studio show and check should read the silent kinds");
  });
}
