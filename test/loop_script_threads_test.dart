import "package:flutter/animation.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

final _progress = Signal.constant(1.0, debugLabel: "progress");
final _rounds = Signal.constant(0, debugLabel: "rounds");

/// A loop whose rounds start a one second animation in the background, as
/// a main script would, then wait half a second.
Script _sender(AnimationRef ref) => ref.loopScript("send", (ref) sync* {
  ref
    ..set(_rounds, ref.read(_rounds) + 1)
    ..set(_progress, 0.0);
  yield fork(_progress(1, 1.seconds, curve: Curves.linear));
  yield wait(500.ms);
});

void main() {
  test("a loop's round plays on while what it started in the background "
      "plays", () {
    final harness =
        AnimationHarness((ref) sync* {
            yield ref.stage("one", (ref) sync* {
              yield fork(_sender(ref));
            });
          })
          ..tick()
          ..run(1100.ms);

    expect(
      harness.ref.read(_rounds),
      3,
      reason:
          "Rounds are half a second apart; the background animation does not "
          "hold the loop up, as it would not hold up a main script",
    );
  });

  test("what a cancelled loop started in the background still finishes", () {
    late Script loop;
    final harness =
        AnimationHarness((ref) sync* {
            yield ref.stage("one", (ref) sync* {
              loop = _sender(ref);
              yield fork(loop);
            });
            yield ref.stage("two", (ref) sync* {
              ref.cancel(loop);
            });
          })
          ..tick()
          ..run(300.ms);
    harness.animator.nextStage(harness.ref);
    harness.run(2.seconds);

    expect(
      harness.ref.read(_progress),
      1,
      reason: "Cancelling a loop stops its rounds, not what they started",
    );
  });
}
