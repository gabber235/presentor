import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

void main() {
  group("Signal.set", () {
    test("sets the value on the first tick", () {
      final counter = Signal<int>(() => 0, debugLabel: "counter");
      final harness = AnimationHarness((ref) sync* {
        yield* ref(counter.set(7));
      })..tick();

      expect(
        harness.read(counter),
        equals(7),
        reason: "An instant set should not take any animation time",
      );
    });

    test("works for values that cannot be interpolated", () {
      final label = Signal<String?>(() => null, debugLabel: "label");
      final harness = AnimationHarness((ref) sync* {
        yield* ref.all([label.set("done")]);
      })..tick();

      expect(
        harness.read(label),
        equals("done"),
        reason: "Setting a nullable string should not try to interpolate it",
      );
    });

    test("runs as timed steps inside a stagger", () {
      final digits = [
        for (var i = 0; i < 3; i++) Signal<int?>(() => null, debugLabel: "d$i"),
      ];
      final harness = AnimationHarness((ref) sync* {
        yield* ref.stagger([
          for (final (i, digit) in digits.indexed) digit.set(i + 1),
        ], stagger: 100.ms);
      })..run(150.ms);

      expect(
        [for (final digit in digits) harness.read(digit)],
        equals([1, 2, null]),
        reason: "After 150 ms only the first two steps should have happened",
      );

      harness.run(100.ms);
      expect(
        [for (final digit in digits) harness.read(digit)],
        equals([1, 2, 3]),
        reason: "Every step should have run once its turn has passed",
      );
    });

    test("continues a sequence without losing time", () {
      final first = Signal<int>(() => 0, debugLabel: "first");
      final second = Signal<double>(() => 0, debugLabel: "second");
      final harness = AnimationHarness((ref) sync* {
        yield* ref(first.set(1));
        yield* ref(second(1, 100.ms, curve: Curves.linear));
      })..run(50.ms);

      expect(
        harness.read(second),
        closeTo(0.5, 0.11),
        reason: "The tween after an instant set should start right away",
      );
    });
  });

  group("TransitionProperties.hide and show", () {
    test("change only the opacity", () {
      final transition = TransitionProperties(debugLabel: "card");
      final moved = Matrix4.translationValues(10, 0, 0);
      final harness = AnimationHarness((ref) sync* {
        yield* ref.stage("one", (ref) sync* {
          ref.set(transition.transform, moved);
          yield* ref(transition.hide());
        });
        yield* ref(transition.show());
      })..tick();

      expect(
        harness.read(transition.opacity),
        equals(0.0),
        reason: "hide should make the element invisible at once",
      );
      expect(
        harness.read(transition.transform),
        equals(moved),
        reason: "hide should keep the transform",
      );

      harness.animator.nextStage(harness.ref);
      harness.tick();
      expect(
        harness.read(transition.opacity),
        equals(1.0),
        reason: "show should make the element visible at once",
      );
    });
  });

  group("AnimationRef.reset", () {
    test("puts signals back to their defaults", () {
      final counter = Signal<int>(() => 3, debugLabel: "counter");
      final doubled = Signal<int>.derived(
        (signals) => signals.read(counter) * 2,
        initialValue: 0,
        debugLabel: "doubled",
      );
      final transition = TransitionProperties.hidden(debugLabel: "card");
      final harness = AnimationHarness((ref) sync* {
        ref
          ..set(counter, 10)
          ..set(doubled, 99)
          ..set(transition.opacity, 1.0)
          ..reset([counter, doubled, ...transition.signals]);
      })..tick();

      expect(
        harness.read(counter),
        equals(3),
        reason: "A constant signal should return to its default value",
      );
      expect(
        harness.read(doubled),
        equals(6),
        reason: "A derived signal should follow its dependencies again",
      );
      expect(
        harness.read(transition.opacity),
        equals(0.0),
        reason: "Resetting a hidden transition should hide it again",
      );
    });
  });

  group("Rewinding", () {
    test("replays instant steps, resets and hides", () {
      final digits = [
        for (var i = 0; i < 3; i++) Signal<int?>(() => null, debugLabel: "d$i"),
      ];
      final transition = TransitionProperties.hidden(debugLabel: "card");
      final harness = AnimationHarness((ref) sync* {
        yield* ref.stage("one", (ref) sync* {
          yield* ref.stagger([
            for (final (i, digit) in digits.indexed) digit.set(i + 1),
            transition.show(),
          ], stagger: 100.ms);
        });
        yield* ref.stage("two", (ref) sync* {
          ref.reset(digits);
          yield* ref(transition.hide());
        });
      })..run(1.seconds);

      harness.animator.nextStage(harness.ref);
      harness.run(100.ms);
      expect(
        [for (final digit in digits) harness.read(digit)],
        equals([null, null, null]),
        reason: "The second stage should have reset the digits",
      );

      harness.animator.previousStage(harness.ref);
      expect(
        [for (final digit in digits) harness.read(digit)],
        equals([1, 2, 3]),
        reason: "Going back should replay every timed step of the first stage",
      );
      expect(
        harness.read(transition.opacity),
        equals(1.0),
        reason: "Going back should undo the hide of the second stage",
      );
    });
  });
}
