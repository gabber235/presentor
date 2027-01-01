import "package:flutter_test/flutter_test.dart";
import "package:presentor/engine.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

final _progress = Signal.constant(0.0, debugLabel: "progress");

/// A first stage that animates for a minute and a half before it waits,
/// and a short second stage.
Iterable<Script> _longFirstStage(AnimationRef ref) sync* {
  yield ref.stage("one", (ref) sync* {
    yield _progress(1, 90.seconds);
  });
  yield ref.stage("two", (ref) sync* {
    yield _progress(2, 1.seconds);
  });
}

void main() {
  group("A stage that animates longer than a minute", () {
    test("next pressed after a minute plays it on to its wait", () {
      final harness = AnimationHarness(_longFirstStage)
        ..run(70.seconds, frame: 1.seconds);

      harness.animator.nextStage(harness.ref);

      expect(
        harness.read(_progress),
        equals(1),
        reason: "Next must play the running stage on to the moment it waits",
      );
      expect(
        harness.tick(),
        isA<Waiting>(),
        reason: "The stage should rest at its wait for input",
      );
    });

    test("a jump past it lands at the end of the later stage", () {
      final harness = AnimationHarness(_longFirstStage);

      harness.animator.skipTo(harness.ref, 1);

      expect(
        harness.animator.stage,
        equals(1),
        reason: "The jump should reach the second stage",
      );
      expect(
        harness.read(_progress),
        equals(2),
        reason: "The second stage should have played to its wait",
      );
    });

    test("going back to it replays it to its wait", () {
      final harness = AnimationHarness(_longFirstStage)..tick();
      harness.animator
        ..skipTo(harness.ref, 1)
        ..previousStage(harness.ref);

      expect(
        harness.read(_progress),
        equals(1),
        reason: "Going back should show the first stage at rest",
      );
    });
  });

  test("a stage that never waits fails loudly on next", () {
    final harness = AnimationHarness((ref) sync* {
      while (true) {
        yield _progress(1, 1.seconds);
        yield _progress(0, 1.seconds);
      }
    })..tick();

    expect(
      () => harness.animator.nextStage(harness.ref),
      throwsStateError,
      reason: "A stage that never comes to rest cannot be skipped silently",
    );
  });
}
