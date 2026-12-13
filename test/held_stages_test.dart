import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

class _Chapter extends Slide {
  const _Chapter(this.generator, {this.id = "_Chapter"});

  @override
  final String id;

  final AnimationGenerator generator;

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Performer> animation(AnimationRef ref) => generator(ref);
}

final _clock = ClockSignal(debugLabel: "clock");
final _rounds = Signal.constant(0, debugLabel: "rounds");

/// Starts the clock and a loop that counts a round every 100 ms, which both
/// keep running through every stage after it; the second stage waits until
/// the clock shows 2 seconds.
Iterable<Performer> _runs(AnimationRef ref) sync* {
  yield* ref.stage("one", (ref) sync* {
    ref.set(_clock.speed, 1.0);
    yield ref.loopScript("round", (ref) sync* {
      yield* ref.waitFor(100.ms);
      ref.update(_rounds, (rounds) => rounds + 1);
    });
    yield* ref.waitFor(500.ms);
  });
  yield* ref.stage("two", (ref) sync* {
    yield* ref.waitUntil(() => ref.read(_clock) >= 2);
  });
  yield* ref.stage("three", (ref) sync* {
    yield* ref.waitFor(300.ms);
  });
}

Iterable<Performer> _rests(AnimationRef ref) sync* {
  yield* ref.stage("one", (ref) sync* {});
}

const _slides = [_Chapter(_runs, id: "runs"), _Chapter(_rests, id: "rests")];

/// How long the presenter talks past the rest of every stage.
const _hold = Duration(seconds: 1);

/// The moments a film of a stage that animates until [end] shows: 30 a
/// second on the frame grid, to [_hold] past [end].
List<Duration> _filmed(Duration end) => [
  for (var time = Duration.zero; time <= end + _hold; time += 33.ms)
    Animator.onFrame(time),
];

void main() {
  late Playthrough play;

  setUp(
    () =>
        play = Playthrough(_slides, pacing: const StagePacing.afterRest(_hold)),
  );

  Presentor present() {
    final presentor = Presentor(
      signals: Signals(),
      slides: _slides,
      playthrough: play,
    );
    addTearDown(presentor.dispose);
    return presentor;
  }

  /// The clock and the rounds at [stage] of [slide], [time] after next was
  /// pressed for it.
  (double, int) at(int slide, int stage, Duration time) {
    final presentor = present()
      ..jumpTo(PresentationPosition(slide, stage), time: time);
    return (presentor.signals.read(_clock), presentor.signals.read(_rounds));
  }

  test("a stage starts where its hold left the stage before", () {
    final steps = play.steps(0);
    for (var stage = 1; stage < steps.length; stage++) {
      final held = at(
        0,
        stage - 1,
        Animator.onFrame(steps[stage - 1].duration + _hold),
      );
      final started = at(0, stage, Duration.zero);
      expect(
        started.$1,
        closeTo(held.$1, 1e-9),
        reason:
            "The clock ran on while the presenter talked, so stage "
            "${stage + 1} starts from where it stood",
      );
      expect(
        started.$2,
        held.$2,
        reason: "The loop counted on while the presenter talked",
      );
    }
  });

  test("a film of the slide and into the next never goes back", () {
    final steps = play.steps(0);
    var last = (double.negativeInfinity, -1);
    final shown = [
      for (final (stage, step) in steps.indexed)
        for (final time in _filmed(step.duration)) (0, stage, time),
      (1, 0, Duration.zero),
    ];
    for (final (slide, stage, time) in shown) {
      final now = at(slide, stage, time);
      expect(
        now.$1,
        greaterThanOrEqualTo(last.$1),
        reason:
            "The clock went back at slide ${slide + 1} stage "
            "${stage + 1}, $time",
      );
      expect(
        now.$2,
        greaterThanOrEqualTo(last.$2),
        reason:
            "The rounds went back at slide ${slide + 1} stage "
            "${stage + 1}, $time",
      );
      last = now;
    }
  });

  test(
    "a stage that waits for the world waits from where the hold left it",
    () {
      final steps = play.steps(0);
      expect(
        steps[1].duration.inMilliseconds,
        closeTo(500, 20),
        reason:
            "The clock showed 1.5 s when next was pressed, a second after the "
            "first stage came to rest at 0.5 s, so it reaches 2 s half a "
            "second later",
      );
    },
  );

  test("a presenter who talks for the hold lands where a jump lands", () {
    final steps = play.steps(0);
    final live = present()..tick(Duration.zero);
    for (var stage = 1; stage < steps.length; stage++) {
      final pressAt =
          live.elapsed -
          live.stageTime +
          Animator.onFrame(steps[stage - 1].duration + _hold);
      while (live.elapsed < pressAt) {
        final next = live.elapsed + Animator.frame;
        live.tick(next < pressAt ? next : pressAt);
      }
      live.nextStage();
      expect(live.position.value, PresentationPosition(0, stage));
      final jumped = at(0, stage, Duration.zero);
      expect(live.signals.read(_clock), closeTo(jumped.$1, 1e-6));
      expect(live.signals.read(_rounds), jumped.$2);
    }
  });
}
