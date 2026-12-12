import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

final _step = Signal.constant(0, debugLabel: "step");

/// Creates a wait it never plays before its two real stages.
Iterable<Performer> _withUnplayedWait(AnimationRef ref) sync* {
  ref
    ..waitForInput()
    ..set(_step, 1);
  yield* ref.waitForInput();
  ref.set(_step, 2);
  yield* ref.waitForInput();
}

/// Plays one wait from a helper script that is created before the first
/// stage but only reached at the second.
Iterable<Performer> _withLateWait(AnimationRef ref) sync* {
  final later = _secondStage(ref);
  ref.set(_step, 1);
  yield* ref.waitForInput();
  yield* later;
}

Iterable<Performer> _secondStage(AnimationRef ref) sync* {
  ref.set(_step, 2);
  yield* ref.waitForInput();
  ref.set(_step, 3);
  yield* ref.waitForInput();
}

void main() {
  test("a wait that is never played does not add a stage", () {
    final harness = AnimationHarness(_withUnplayedWait)..tick();
    expect(
      harness.read(_step),
      1,
      reason: "The first stage should show the first step",
    );

    harness.animator.nextStage(harness.ref);
    expect(
      harness.read(_step),
      2,
      reason:
          "One press of next should reach the second real stage instead "
          "of a stage that belongs to the unplayed wait",
    );
  });

  test("stages count in the order the waits are reached", () {
    final harness = AnimationHarness(_withLateWait)..tick();
    for (final step in [2, 3]) {
      harness.animator.nextStage(harness.ref);
      expect(
        harness.read(_step),
        step,
        reason: "Every press of next should reach the next wait",
      );
    }
  });

  test("going back replays to the same stage", () {
    final harness = AnimationHarness(_withUnplayedWait)..tick();
    harness.animator
      ..nextStage(harness.ref)
      ..previousStage(harness.ref);
    expect(
      harness.read(_step),
      1,
      reason: "Rewinding should count the waits again from the start",
    );
    expect(
      harness.animator.skipToLastStage(harness.ref),
      2,
      reason: "The slide should have two stages, one per played wait",
    );
  });
}
