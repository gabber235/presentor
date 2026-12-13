import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

void main() {
  group("defaultTween", () {
    test("interpolates ints as whole numbers", () {
      final tween = defaultTween(0, 10);

      expect(
        tween.transform(0.26),
        isA<int>(),
        reason: "An int tween must produce ints instead of crashing on doubles",
      );
      expect(
        tween.transform(0.26),
        equals(3),
        reason: "Int values should be rounded to the nearest whole number",
      );
    });

    test("interpolates nullable ints when both ends are set", () {
      final tween = defaultTween<int?>(2, 4);

      expect(
        tween.transform(0.5),
        equals(3),
        reason: "A nullable int tween with two values should interpolate",
      );
    });

    test("uses the lerp of Flutter value types", () {
      expect(
        defaultTween(Colors.black, Colors.white).transform(0.5),
        equals(Color.lerp(Colors.black, Colors.white, 0.5)),
        reason: "Colors should blend with Color.lerp",
      );
      expect(
        defaultTween(Offset.zero, const Offset(10, 20)).transform(0.5),
        equals(const Offset(5, 10)),
        reason: "Offsets should interpolate per axis",
      );
      expect(
        defaultTween(Alignment.topLeft, Alignment.bottomRight).transform(0.5),
        equals(Alignment.center),
        reason: "Alignments should interpolate with Alignment.lerp",
      );
      expect(
        defaultTween(
          Rect.zero,
          const Rect.fromLTWH(0, 0, 10, 10),
        ).transform(0.5),
        equals(const Rect.fromLTWH(0, 0, 5, 5)),
        reason: "Rects should interpolate with Rect.lerp",
      );
    });

    test("falls back to a plain tween for doubles", () {
      expect(
        defaultTween(0.0, 1.0).transform(0.25),
        equals(0.25),
        reason: "Doubles should interpolate linearly",
      );
    });
  });

  group("Signal tweens without a builder", () {
    test("animate an int signal", () {
      final counter = Signal<int>(() => 0, debugLabel: "counter");
      final harness = AnimationHarness((ref) sync* {
        yield* ref(counter(10, 100.ms, curve: Curves.linear));
      })..run(50.ms);

      expect(
        harness.read(counter),
        equals(5),
        reason: "Halfway through, the int signal should be at 5",
      );

      harness.run(100.ms);
      expect(
        harness.read(counter),
        equals(10),
        reason: "The int signal should end at its target",
      );
    });

    test("chain int tweens with to", () {
      final counter = Signal<int>(() => 0, debugLabel: "counter");
      final harness = AnimationHarness((ref) sync* {
        yield* ref(counter(10, 100.ms, curve: Curves.linear).to(20));
      })..run(150.ms);

      expect(
        harness.read(counter),
        equals(15),
        reason: "The chained int tween should continue from 10 towards 20",
      );
    });

    test("animate a color signal", () {
      final color = Signal<Color>(() => Colors.black, debugLabel: "color");
      final harness = AnimationHarness((ref) sync* {
        yield* ref(color(Colors.white, 100.ms, curve: Curves.linear));
      })..run(50.ms);

      expect(
        harness.read(color),
        equals(Color.lerp(Colors.black, Colors.white, 0.5)),
        reason: "A color signal should blend without a custom builder",
      );
    });

    test("keep an explicit builder", () {
      final counter = Signal<int>(() => 0, debugLabel: "counter");
      final harness = AnimationHarness((ref) sync* {
        yield* ref(
          counter(
            10,
            100.ms,
            curve: Curves.linear,
            builder: (begin, end) => StepTween(begin: begin, end: end),
          ),
        );
      })..run(59.ms);

      expect(
        harness.read(counter),
        equals(5),
        reason: "An explicit builder should replace the default tween",
      );
    });

    test("rewind an int animation to its earlier stage", () {
      final counter = Signal<int>(() => 0, debugLabel: "counter");
      final harness = AnimationHarness((ref) sync* {
        yield* ref.stage("one", (ref) sync* {
          yield* ref(counter(10, 100.ms));
        });
        yield* ref.stage("two", (ref) sync* {
          yield* ref(counter(20, 100.ms));
        });
      })..run(200.ms);

      harness.animator.nextStage(harness.ref);
      harness.run(200.ms);
      expect(
        harness.read(counter),
        equals(20),
        reason: "The second stage should animate the counter to 20",
      );

      harness.animator.previousStage(harness.ref);
      expect(
        harness.read(counter),
        equals(10),
        reason: "Going back a stage should replay the int tween to 10",
      );
    });
  });
}
