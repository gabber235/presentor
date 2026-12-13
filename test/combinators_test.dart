import "package:flutter/animation.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

void main() {
  group("SequenceChoreographer", () {
    test("runs every time it is generated", () {
      final value = Signal.constant(0.0, debugLabel: "value");
      final sequence = [
        value(1, 100.ms, curve: Curves.linear),
        value(2, 100.ms, curve: Curves.linear),
      ].sequence();

      final harness = AnimationHarness((ref) sync* {
        yield* ref(sequence);
        ref.set(value, 0.0);
        yield* ref(sequence);
      })..run(1.seconds);

      expect(
        harness.read(value),
        equals(2.0),
        reason:
            "The second run of the same sequence must animate again instead of doing nothing",
      );
    });

    test("does not modify a const choreographer list", () {
      const sequence = SequenceChoreographer(
        choreographers: [
          WaitForChoreographer(duration: Duration(milliseconds: 50)),
        ],
      );
      final harness = AnimationHarness((ref) sync* {
        yield* ref(sequence);
      });

      expect(
        () => harness.run(200.ms),
        returnsNormally,
        reason:
            "Running a sequence must not try to remove items from its (const) list",
      );
      expect(
        sequence.choreographers,
        hasLength(1),
        reason: "The sequence should keep its choreographers after running",
      );
    });

    test("is regenerated for each loop iteration", () {
      final counting = CountingChoreographer();
      AnimationHarness((ref) sync* {
        yield* ref([counting].sequence().loop("count", times: 3));
      }).run(100.ms);

      expect(
        counting.generated,
        equals(3),
        reason: "Each loop iteration should run the whole sequence again",
      );
    });

    test("generates each step only when the previous one finished", () {
      final value = Signal.constant(0.0, debugLabel: "value");
      final captured = <double>[];
      AnimationHarness((ref) sync* {
        yield* ref(
          [
            value(1, 100.ms),
            _ReadingChoreographer(() => captured.add(ref.read(value))),
          ].sequence(),
        );
      }).run(300.ms);

      expect(
        captured,
        equals([1.0]),
        reason: "The second step should be generated after the first finished",
      );
    });
  });

  group("Zero-duration tweens", () {
    test("write their end value", () {
      final value = Signal.constant(0.0, debugLabel: "value");
      final harness = AnimationHarness((ref) sync* {
        yield* ref(value(1, Duration.zero));
      })..tick();

      expect(
        harness.read(value),
        equals(1.0),
        reason:
            "A zero-duration tween should jump to its end value instead of doing nothing",
      );
    });

    test("work as the first step of an empty multi tween", () {
      final value = Signal.constant(0.0, debugLabel: "value");
      final harness = AnimationHarness((ref) sync* {
        yield* ref(
          SignalMultiTweenChoreographer<double>(
            signal: value,
            choreographers: const [],
          ).to(5),
        );
      })..tick();

      expect(
        harness.read(value),
        equals(5.0),
        reason:
            "Without a previous step the duration falls back to zero, which must still set the value",
      );
    });
  });

  group("LoopChoreographer", () {
    test("repeats its body the requested number of times", () {
      final counting = CountingChoreographer();
      AnimationHarness((ref) sync* {
        yield* ref(counting.loop("count", times: 4));
      }).run(100.ms);

      expect(
        counting.generated,
        equals(4),
        reason: "loop(4) should generate the body four times",
      );
    });

    test("survives an empty body that loops indefinitely", () {
      final harness = AnimationHarness((ref) sync* {
        yield* ref.stage("one", (ref) sync* {
          yield ref.loop("empty", () => const _EmptyChoreographer());
        });
      });

      expect(
        () => harness.run(100.ms),
        returnsNormally,
        reason: "An empty loop body must not recurse until the stack overflows",
      );
    });

    test("chains iterations without losing time", () {
      final value = Signal.constant(0.0, debugLabel: "value");
      final harness = AnimationHarness((ref) sync* {
        yield* ref(
          value(
            1,
            100.ms,
            from: 0,
            curve: Curves.linear,
          ).loop("rise", times: 3),
        );
      })..run(250.ms);

      expect(
        harness.read(value),
        closeTo(0.5, 0.001),
        reason: "The third iteration should be halfway at 250ms",
      );
    });
  });
  group("ref.loop", () {
    test("builds the choreographer again for every round", () {
      var built = 0;
      final counting = CountingChoreographer();
      AnimationHarness((ref) sync* {
        yield* ref.loop("count", () {
          built++;
          return counting;
        }, times: 3);
      }).run(100.ms);

      expect(
        built,
        equals(3),
        reason: "Every round should ask for a new choreographer",
      );
      expect(
        counting.generated,
        equals(3),
        reason: "Every round should play the choreographer it built",
      );
    });

    test("plays a script again for every round", () {
      final value = Signal.constant(0, debugLabel: "value");
      final harness = AnimationHarness((ref) sync* {
        yield* ref.loopScript("count", (ref) sync* {
          ref.update(value, (old) => old + 1);
          yield* ref.waitFor(10.ms);
        }, times: 4);
      })..run(100.ms);

      expect(
        harness.read(value),
        equals(4),
        reason: "loopScript should run the script once per round",
      );
    });
  });

  group("ref.sequence", () {
    test("plays choreographers one after another", () {
      final value = Signal.constant(0.0, debugLabel: "value");
      final harness = AnimationHarness((ref) sync* {
        yield* ref.sequence([
          value(1, 100.ms, from: 0, curve: Curves.linear),
          Choreographer.wait(100.ms),
          value(0, 100.ms, curve: Curves.linear),
        ]);
      })..run(150.ms);

      expect(
        harness.read(value),
        closeTo(1, 0.001),
        reason:
            "Halfway through the wait the first tween should be done and "
            "the last one not started",
      );
    });
  });

  group("Start values", () {
    test("a delayed tween starts from the value at the end of the delay", () {
      final value = Signal.constant(0.0, debugLabel: "value");
      final harness = AnimationHarness((ref) sync* {
        yield* ref.all([
          value(10, 500.ms, curve: Curves.linear),
          value(20, 500.ms, curve: Curves.linear).delayed(1.seconds),
        ]);
      })..run(1010.ms);

      expect(
        harness.read(value),
        closeTo(10.2, 0.01),
        reason:
            "Before #17 the delayed tween captured 0 when generated and jumped back to 0",
      );
    });

    test("a staggered tween starts from the value when its turn comes", () {
      final value = Signal.constant(0.0, debugLabel: "value");
      final harness = AnimationHarness((ref) sync* {
        yield* ref.stagger([
          value(10, 300.ms, curve: Curves.linear),
          value(20, 300.ms, curve: Curves.linear),
        ], stagger: 400.ms);
      })..run(450.ms);

      expect(
        harness.read(value),
        allOf(greaterThanOrEqualTo(10), lessThan(12)),
        reason: "Before #17 the second tween started from the stale value 0",
      );
    });

    test("a delayed choreographer is generated when the delay ends", () {
      final value = Signal.constant(0.0, debugLabel: "value");
      final captured = <double>[];
      AnimationHarness((ref) sync* {
        yield* ref.all([
          value(1, 100.ms),
          _ReadingChoreographer(
            () => captured.add(ref.read(value)),
          ).delayed(200.ms),
        ]);
      }).run(300.ms);

      expect(
        captured,
        equals([1.0]),
        reason:
            "Before #17 the choreographer read the value 0 at generation time",
      );
    });
  });
  group("StaggeredChoreographer", () {
    test("starts each child exactly one stagger after the previous", () {
      final first = Signal.constant(0.0, debugLabel: "first");
      final second = Signal.constant(0.0, debugLabel: "second");
      final harness = AnimationHarness((ref) sync* {
        yield* ref(
          [
            first(1, 100.ms, curve: Curves.linear),
            second(1, 100.ms, curve: Curves.linear),
          ].stagger(stagger: 200.ms),
        );
      })..run(250.ms);

      expect(
        harness.read(first),
        equals(1.0),
        reason: "The first child starts at 0ms and is done by 100ms",
      );
      expect(
        harness.read(second),
        closeTo(0.5, 0.001),
        reason: "The second child starts at exactly 200ms",
      );
    });

    test("keeps the main thread running until the last child finished", () {
      final value = Signal.constant(0.0, debugLabel: "value");
      final harness = AnimationHarness((ref) sync* {
        yield* ref.stage("one", (ref) sync* {
          yield* ref.stagger([
            value(1, 100.ms),
            value(2, 100.ms),
            value(3, 100.ms),
          ], stagger: 100.ms);
        });
      });

      expect(
        harness.run(250.ms),
        isA<Running>(),
        reason: "The third child is still animating at 250ms",
      );
      expect(
        harness.run(200.ms),
        isA<Waiting>(),
        reason:
            "After all children finished the script reaches the end of its stage",
      );
      expect(
        harness.read(value),
        equals(3.0),
        reason: "The last child determines the final value",
      );
    });
  });

  group("DelayedChoreographer", () {
    test("does nothing until the delay has passed", () {
      final value = Signal.constant(0.0, debugLabel: "value");
      final harness = AnimationHarness((ref) sync* {
        yield* ref(value(1, 100.ms, curve: Curves.linear).delayed(300.ms));
      })..run(290.ms);

      expect(
        harness.read(value),
        equals(0.0),
        reason: "The tween must not start before the delay ends",
      );

      harness.run(60.ms);
      expect(
        harness.read(value),
        closeTo(0.5, 0.001),
        reason: "The tween starts exactly when the delay ends",
      );
    });

    test("can be sequenced after other steps", () {
      final value = Signal.constant(0.0, debugLabel: "value");
      final harness = AnimationHarness((ref) sync* {
        yield* ref(
          [
            value(1, 100.ms, curve: Curves.linear),
            value(2, 100.ms, curve: Curves.linear).delayed(100.ms),
          ].sequence(),
        );
      })..run(250.ms);

      expect(
        harness.read(value),
        closeTo(1.5, 0.001),
        reason:
            "100ms tween + 100ms delay puts the second tween halfway at 250ms",
      );
    });
  });
}

class _EmptyChoreographer extends Choreographer {
  const _EmptyChoreographer();

  @override
  Performer generate(AnimationRef ref) => const SequencePerformerFactory();
}

class _ReadingChoreographer extends Choreographer {
  const _ReadingChoreographer(this.onGenerate);

  final void Function() onGenerate;

  @override
  Performer generate(AnimationRef ref) {
    onGenerate();
    return const EmptyPerformer();
  }
}
