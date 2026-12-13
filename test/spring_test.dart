import "package:flutter/animation.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

/// The curve sampled at [count] even steps, ends included.
List<double> _samples(Curve curve, {int count = 2000}) => [
  for (var i = 0; i <= count; i++) curve.transform(i / count),
];

extension on List<double> {
  double get highest => reduce((a, b) => a > b ? a : b);
}

void main() {
  const overshoots = [0.0, 0.02, 0.08, 0.15, 0.3];

  group("Spring", () {
    test("starts exactly at 0 and ends exactly at 1", () {
      for (final overshoot in overshoots) {
        final spring = Spring(overshoot: overshoot);
        expect(spring.transform(0), 0.0, reason: "$spring");
        expect(spring.transform(1), 1.0, reason: "$spring");
      }
    });

    test("leaves at rest", () {
      for (final overshoot in overshoots) {
        final spring = Spring(overshoot: overshoot);
        // Near rest, the share moved grows with the square of the time, so
        // a hundredth of the time moves well under a hundredth of the way.
        expect(spring.transform(0.001), lessThan(0.001), reason: "$spring");
      }
    });

    test("swings past the end by its overshoot", () {
      for (final overshoot in overshoots.where((o) => o > 0)) {
        final highest = _samples(Spring(overshoot: overshoot)).highest;
        expect(highest - 1, closeTo(overshoot, 0.002), reason: "$overshoot");
      }
    });

    test("without overshoot, glides in without passing the end", () {
      final samples = _samples(const Spring());
      for (var i = 1; i < samples.length; i++) {
        expect(samples[i], greaterThanOrEqualTo(samples[i - 1]));
      }
      expect(samples.highest, 1.0);
    });

    test("looks at rest over the last tenth of the move", () {
      for (final overshoot in overshoots) {
        final spring = Spring(overshoot: overshoot);
        for (final t in [0.9, 0.95, 0.99]) {
          expect(
            spring.transform(t),
            closeTo(1, 0.012),
            reason: "$spring at $t",
          );
        }
      }
    });
  });

  group("A move on a spring", () {
    final x = Signal.constant(0.0, debugLabel: "x");
    const spring = Spring(overshoot: 0.12);
    const duration = Duration(milliseconds: 800);

    Iterable<Performer> script(AnimationRef ref) sync* {
      yield* ref.stage("one", (ref) sync* {
        yield* ref(x(100, duration, curve: spring));
      });
    }

    test("shows the same value at the same moment at any frame rate", () {
      const moment = Duration(milliseconds: 240);
      final expected = 100 * spring.transform(240 / 800);
      for (final frame in const [
        Duration(milliseconds: 1),
        Duration(milliseconds: 16),
        Duration(milliseconds: 40),
        Duration(milliseconds: 240),
      ]) {
        final harness = AnimationHarness(script)..run(moment, frame: frame);
        expect(harness.read(x), closeTo(expected, 1e-9), reason: "$frame");
      }
    });

    test("goes past where it rests, then rests there", () {
      // An overshoot of 0.12 swings furthest at about a third of the move.
      final harness = AnimationHarness(script)
        ..run(const Duration(milliseconds: 280));
      expect(harness.read(x), greaterThan(100));
      harness.run(duration);
      expect(harness.read(x), 100);
    });
  });
}
