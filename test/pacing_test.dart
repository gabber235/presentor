import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

class _Chapter extends Slide {
  const _Chapter(this.id, this.script);

  @override
  final String id;

  final AnimationGenerator script;

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Performer> animation(AnimationRef ref) => script(ref);
}

final _moved = Signal.constant(0.0, debugLabel: "moved");

/// A stage that moves for a second, one planned for 2 seconds that moves
/// for half a second, and one that moves for 2 seconds without a plan.
Iterable<Performer> _stages(AnimationRef ref) sync* {
  yield* ref.stage("quick", (ref) sync* {
    yield* ref(_moved(1, 1.seconds));
  });
  yield* ref.stage("planned", (ref) sync* {
    ref.plan(2.seconds);
    yield* ref(_moved(2, 500.ms));
  });
  yield* ref.stage("long", (ref) sync* {
    yield* ref(_moved(3, 2.seconds));
  });
}

Iterable<Performer> _closing(AnimationRef ref) sync* {
  yield* ref.stage("end", (ref) sync* {});
}

final _slides = [
  const _Chapter("first", _stages),
  const _Chapter("second", _closing),
];

/// The moments, from the start, at which a presentor of [_slides] with
/// [autoplay] and [overrides] moved on to each next stage, filmed a frame
/// at a time on the frame grid ([Animator.timeOf]).
List<Duration> _filmedPresses(Autoplay autoplay, Overrides overrides) {
  final presentor = Presentor(
    signals: Signals(overrides: overrides),
    slides: _slides,
    autoplay: autoplay,
  );
  addTearDown(presentor.dispose);
  final presses = <Duration>[];
  var shown = presentor.position.value;
  for (var frame = 0; presses.length < 3 && frame < 2000; frame++) {
    final time = Animator.timeOf(frame);
    presentor.tick(time);
    if (presentor.position.value == shown) continue;
    shown = presentor.position.value;
    presses.add(time);
  }
  return presses;
}

/// When each stage of [_slides] after the first starts, from the start of
/// the deck, as the play with [pacing] and [overrides] says, counted in
/// whole frames.
List<Duration> _plannedPresses(StagePacing pacing, Overrides overrides) {
  final play = Playthrough(_slides, overrides: overrides, pacing: pacing);
  final presses = <Duration>[];
  var slideFrame = 0;
  for (var slide = 0; slide < _slides.length; slide++) {
    final steps = play.steps(slide);
    for (final step in steps) {
      presses.add(Animator.timeOf(slideFrame + step.endFrame));
    }
    slideFrame += steps.last.endFrame;
  }
  return presses.take(3).toList();
}

void main() {
  setUp(Playthrough.forgetShared);

  const autoplay = Autoplay(step: Duration(seconds: 3), loop: false);

  for (final (name, overrides) in [
    ("without holds", Overrides.none),
    (
      "with a hold",
      Overrides({StudioSetting.hold.on("first/quick"): 4.seconds}),
    ),
  ]) {
    test("a film presses next where the steps of its play say, $name", () {
      expect(
        _filmedPresses(autoplay, overrides),
        _plannedPresses(autoplay.pacing, overrides),
        reason:
            "The film and the steps of the play it is paced by agree on "
            "every press",
      );
    });

    test("the presentor's own play is paced by its autoplay, $name", () {
      final presentor = Presentor(
        signals: Signals(overrides: overrides),
        slides: _slides,
        autoplay: autoplay,
      );
      addTearDown(presentor.dispose);
      expect(
        presentor.playthrough.pacing,
        autoplay.pacing,
        reason: "The play a presentation jumps through presses as it does",
      );
    });
  }

  test("script steps hold whole frames and give them as time", () {
    final play = Playthrough(
      _slides,
      overrides: Overrides({StudioSetting.hold.on("first/quick"): 4010.ms}),
    );
    final first = play.steps(0);
    expect(
      [for (final step in first) (step.restFrames, step.lengthFrames)],
      [(60, 241), (30, 30), (120, 120)],
      reason:
          "the stages rest after 1, 0.5 and 2 seconds of whole frames, and "
          "the 4.01s hold presses next on the nearest frame",
    );
    final second = play.steps(1).single;
    expect(
      second.origin,
      first.last.endFrame,
      reason: "the second chapter starts on the frame the first one ends",
    );
    for (final step in [...first, second]) {
      Duration at(int frame) =>
          Animator.timeOf(step.origin + frame) - Animator.timeOf(step.origin);
      expect(
        (step.start, step.end, step.length, step.duration),
        (
          at(step.startFrame),
          at(step.endFrame),
          at(step.endFrame) - at(step.startFrame),
          at(step.startFrame + step.restFrames) - at(step.startFrame),
        ),
        reason: "${step.key} gives its frames as time on the talk's grid",
      );
    }
  });

  test("autoplay paces a stage by its hold, its plan or its step", () {
    final steps = Playthrough(
      _slides,
      overrides: Overrides({StudioSetting.hold.on("first/quick"): 4.seconds}),
      pacing: autoplay.pacing,
    ).steps(0);
    expect(
      [for (final step in steps) step.length],
      [
        Animator.onFrame(4.seconds),
        Animator.onFrame(2.seconds),
        Animator.onFrame(3.seconds),
      ],
      reason: "A hold wins, then a plan, and without either the step",
    );
  });

  test("a play through presses next its hold past the rest by default", () {
    final steps = Playthrough(
      _slides,
      pacing: const StagePacing.afterRest(Duration(milliseconds: 500)),
    ).steps(0);
    expect(
      [for (final step in steps) step.length],
      [
        Animator.onFrame(1.seconds + 500.ms),
        Animator.onFrame(1.seconds),
        Animator.onFrame(2.seconds + 500.ms),
      ],
      reason: "Without a hold, next is pressed half a second after the rest",
    );
  });
}
