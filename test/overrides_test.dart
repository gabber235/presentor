import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

final _lift = Knob.duration("lift", 400.ms);
final _height = Signal.constant(0.0, debugLabel: "height");

class _Launch extends Slide {
  const _Launch();

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("liftoff", (ref) sync* {
      yield* ref.waitFor(ref.read(_lift));
      yield* ref.beat("climb", 1.seconds, (time) => _height(1.0, time));
    });
    yield* ref.stage("orbit", (ref) sync* {});
  }
}

void main() {
  setUp(Playthrough.forgetShared);

  const overrides = Overrides(
    knobs: {"lift": 200},
    beats: {"_Launch/liftoff/climb": Duration(milliseconds: 600)},
    holds: {"_Launch/liftoff": Duration(seconds: 2)},
  );

  test("one value sets the knobs and the times of a deck", () {
    final [liftoff, orbit] = Playthrough([
      const _Launch(),
    ], overrides: overrides).steps(0);
    expect(
      liftoff.beats.single.start,
      200.ms,
      reason: "The knob sets how long the stage waits before its beat",
    );
    expect(
      liftoff.beats.single.length,
      600.ms,
      reason: "The beat lasts as long as the overrides say",
    );
    expect(
      orbit.start,
      Animator.onFrame(2.seconds),
      reason: "The stage is held as long as the overrides say",
    );
  });

  test("equal overrides share one play of the deck", () {
    const slides = [_Launch()];
    expect(
      Playthrough.shared(slides, overrides: overrides),
      same(
        Playthrough.shared(
          slides,
          overrides: const Overrides(
            knobs: {"lift": 200},
            beats: {"_Launch/liftoff/climb": Duration(milliseconds: 600)},
            holds: {"_Launch/liftoff": Duration(seconds: 2)},
          ),
        ),
      ),
      reason: "Overrides are compared by value",
    );
    expect(
      Playthrough.shared(slides, overrides: overrides),
      isNot(same(Playthrough.shared(slides))),
      reason: "Other overrides play the deck again",
    );
  });

  test("merging overrides lets the later entries win", () {
    final merged = overrides.merge(
      const Overrides(
        knobs: {"lift": 300},
        marks: {"_Launch/liftoff/climb@top": Duration(milliseconds: 300)},
      ),
    );
    expect(
      merged,
      const Overrides(
        knobs: {"lift": 300},
        beats: {"_Launch/liftoff/climb": Duration(milliseconds: 600)},
        marks: {"_Launch/liftoff/climb@top": Duration(milliseconds: 300)},
        holds: {"_Launch/liftoff": Duration(seconds: 2)},
      ),
      reason: "Every kind of entry merges by key",
    );
    expect(Overrides.none.isEmpty, isTrue, reason: "No entries override");
  });

  test("a deck carries its overrides to every slide it builds", () {
    final deck = Deck(
      title: "Launch",
      slides: const [_Launch()],
    ).copyWith(overrides: overrides);
    expect(
      deck.overrides,
      overrides,
      reason: "A copy of a deck takes the overrides it is given",
    );
    expect(
      deck.copyWith(autoplay: const Autoplay()).overrides,
      overrides,
      reason: "A copy keeps what it is not given",
    );
  });
}
