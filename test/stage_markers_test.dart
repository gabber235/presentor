import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

final _step = Signal.constant(0, debugLabel: "step");

/// Two stages, each showing its step.
Iterable<Performer> _twoStages(AnimationRef ref) sync* {
  yield* ref.stage("first", (ref) sync* {
    ref.set(_step, 1);
  });
  yield* ref.stage("second", (ref) sync* {
    ref.set(_step, 2);
  });
}

/// Plays the stages of a helper script that is created before the first
/// stage but only reached after it.
Iterable<Performer> _withLateStages(AnimationRef ref) sync* {
  final later = _laterStages(ref);
  yield* ref.stage("first", (ref) sync* {
    ref.set(_step, 1);
  });
  yield* later;
}

Iterable<Performer> _laterStages(AnimationRef ref) sync* {
  yield* ref.stage("second", (ref) sync* {
    ref.set(_step, 2);
  });
  yield* ref.stage("third", (ref) sync* {
    ref.set(_step, 3);
  });
}

void main() {
  test("stages count in the order the script reaches them", () {
    final harness = AnimationHarness(_withLateStages)..tick();
    for (final step in [2, 3]) {
      harness.animator.nextStage(harness.ref);
      expect(
        harness.read(_step),
        step,
        reason: "Every press of next should reach the next stage block",
      );
    }
  });

  test("going back replays to the same stage", () {
    final harness = AnimationHarness(_twoStages)..tick();
    harness.animator
      ..nextStage(harness.ref)
      ..previousStage(harness.ref);
    expect(
      harness.read(_step),
      1,
      reason: "Rewinding should count the stages again from the start",
    );
    expect(
      harness.animator.skipToLastStage(harness.ref),
      2,
      reason: "The slide should have two stages, one per stage block",
    );
  });
}
