import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

class _Chapter extends Slide {
  const _Chapter();

  @override
  String get id => "chapter";

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("first", (ref) sync* {
      yield* ref(_moved(1, 1.seconds));
    });
    yield* ref.stage("second", (ref) sync* {
      yield* ref(_moved(2, 1.seconds));
    });
  }
}

final _moved = Signal.constant(0.0, debugLabel: "moved");

void main() {
  setUp(Playthrough.forgetShared);

  test("a live press lands on a frame of the talk's grid", () {
    final presentor = Presentor(signals: Signals(), slides: const [_Chapter()]);
    addTearDown(presentor.dispose);
    final animator = presentor.animationRef.animator;
    var elapsed = Duration.zero;
    presentor.tick(elapsed);
    while (!animator.waitsForInput) {
      elapsed += 7.ms;
      presentor.tick(elapsed);
    }

    presentor.nextStage();

    final press = animator.animatorTime.elapsed;
    expect(
      press,
      Animator.onFrame(press),
      reason: "the second stage should begin on a whole frame of the talk",
    );
    expect(
      (press - elapsed).abs(),
      lessThanOrEqualTo(Animator.timeOf(1)),
      reason: "the press should land at most a frame from when it came",
    );
  });

  test("a presentation ticked off the grid plays whole frames", () {
    final presentor = Presentor(signals: Signals(), slides: const [_Chapter()]);
    addTearDown(presentor.dispose);
    final animator = presentor.animationRef.animator;
    presentor.tick(Duration.zero);
    for (var tick = 1; tick <= 100; tick++) {
      presentor.tick((tick * 8333).microseconds);
      final time = animator.animatorTime.elapsed;
      expect(
        time,
        Animator.onFrame(time),
        reason: "tick $tick should show a whole frame of the talk",
      );
    }
    expect(
      animator.animatorTime.elapsed,
      Animator.onFrame(833300.microseconds),
      reason: "a hundred ticks of 8333 us should play the frames they span",
    );
  });
}
