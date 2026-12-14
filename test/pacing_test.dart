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

/// One frame of a film at 60 frames a second.
const _filmFrame = Duration(microseconds: 16666);

/// The moments, from the start, at which a presentor of [_slides] with
/// [autoplay] and [overrides] moved on to each next stage, filmed a frame
/// at a time.
List<Duration> _filmedPresses(
  Autoplay autoplay,
  Overrides overrides, {
  Duration Function(int frame) at = _onFilmGrid,
}) {
  final presentor = Presentor(
    signals: Signals(overrides: overrides),
    slides: _slides,
    autoplay: autoplay,
  );
  addTearDown(presentor.dispose);
  final presses = <Duration>[];
  var shown = presentor.position.value;
  for (var frame = 0; presses.length < 3 && frame < 2000; frame++) {
    final time = at(frame);
    presentor.tick(time);
    if (presentor.position.value == shown) continue;
    shown = presentor.position.value;
    presses.add(time);
  }
  return presses;
}

/// Frame [frame] of a film at 60 frames a second, a whole [_filmFrame]
/// each.
Duration _onFilmGrid(int frame) => _filmFrame * frame;

/// Frame [frame] of a film at 60 frames a second as the deck tool films
/// one: at the whole microsecond below the exact sixtieth of a second.
Duration _sixtieth(int frame) => Duration(microseconds: frame * 1000000 ~/ 60);

/// When each stage of [_slides] after the first starts, from the start of
/// the deck, as the play with [pacing] and [overrides] says.
List<Duration> _plannedPresses(StagePacing pacing, Overrides overrides) {
  final play = Playthrough(_slides, overrides: overrides, pacing: pacing);
  final presses = <Duration>[];
  var slideStart = Duration.zero;
  for (var slide = 0; slide < _slides.length; slide++) {
    final steps = play.steps(slide);
    for (final step in steps) {
      presses.add(slideStart + step.end);
    }
    slideStart += steps.last.end;
  }
  return presses.take(3).toList();
}

/// [time] on the grid of film frames.
Duration _onFilmFrame(Duration time) =>
    _filmFrame * (time.inMicroseconds / _filmFrame.inMicroseconds).round();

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
        [
          for (final press in _plannedPresses(autoplay.pacing, overrides))
            _onFilmFrame(press),
        ],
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

  test("each stage starts where a film presses next, to the microsecond", () {
    final overrides = Overrides({
      StudioSetting.hold.on("first/quick"): 1250.ms,
    });

    expect(
      _filmedPresses(autoplay, overrides, at: _sixtieth),
      _plannedPresses(autoplay.pacing, overrides),
      reason:
          "the times of the play should add up as a film at 60 frames a "
          "second presses, with no drift of a microsecond a stage",
    );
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
        Animator.onPressFrame(4.seconds),
        Animator.onPressFrame(2.seconds),
        Animator.onPressFrame(3.seconds),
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
        Animator.onPressFrame(1.seconds + 500.ms),
        Animator.onPressFrame(1.seconds),
        Animator.onPressFrame(2.seconds + 500.ms),
      ],
      reason: "Without a hold, next is pressed half a second after the rest",
    );
  });
}
