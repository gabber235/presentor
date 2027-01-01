import "package:flutter/animation.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

final _phase = Signal.constant(0.0, debugLabel: "phase");

/// Waits a stage, then keeps a loop of 100 ms rounds playing next to the
/// script for the two stages after it.
class _BackgroundLoop {
  int rounds = 0;

  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {});
    yield ref.stage("two", (ref) sync* {
      yield fork(
        ref.loop("phase", (_) sync* {
          rounds++;
          yield _phase(1, 100.ms, from: 0, curve: Curves.linear);
        }),
      );
    });
    yield ref.stage("three", (ref) sync* {});
  }
}

/// Rounds the loop starts during one second of 10 ms frames.
int _roundsInOneSecond(_BackgroundLoop loop, AnimationHarness harness) {
  final before = loop.rounds;
  harness.run(1.seconds);
  return loop.rounds - before;
}

void main() {
  test("a background loop plays at real speed after going back a stage", () {
    final loop = _BackgroundLoop();
    final harness = AnimationHarness(loop.script)..tick();
    harness.animator.nextStage(harness.ref);
    harness.run(1.seconds);
    harness.animator.nextStage(harness.ref);
    harness.animator.previousStage(harness.ref);

    expect(
      _roundsInOneSecond(loop, harness),
      inInclusiveRange(9, 11),
      reason:
          "After the replay the loop should start about ten 100 ms rounds a "
          "second, not race to catch up with the time the replay skipped",
    );
  });

  test("a background loop plays at real speed after skipping to a stage", () {
    final loop = _BackgroundLoop();
    final harness = AnimationHarness(loop.script);
    harness.animator.skipTo(harness.ref, 1);

    expect(
      _roundsInOneSecond(loop, harness),
      inInclusiveRange(9, 11),
      reason:
          "After skipping, the loop should start about ten 100 ms rounds a "
          "second, not race to catch up with the time the skip took",
    );
  });

  test("a background loop keeps its rhythm across frames of any size", () {
    final loop = _BackgroundLoop();
    final harness = AnimationHarness(loop.script)..tick();
    harness.animator.nextStage(harness.ref);
    final before = loop.rounds;
    harness.run(1.seconds, frame: 250.ms);

    expect(
      loop.rounds - before,
      inInclusiveRange(10, 11),
      reason:
          "Smooth ticks should still play every round that ends within a "
          "long frame, so slow frames do not slow the loop down",
    );
  });
}
