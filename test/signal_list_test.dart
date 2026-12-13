import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

void main() {
  group("labeledList", () {
    test("labels every value after the base label and its index", () {
      final labels = labeledList(3, (_, label) => label, label: "card");

      expect(
        labels,
        equals(["card_0", "card_1", "card_2"]),
        reason: "Each value should get a unique, indexed label",
      );
    });

    test("leaves values unlabeled without a base label", () {
      final labels = labeledList(2, (_, label) => label);

      expect(
        labels,
        equals([null, null]),
        reason: "Without a label no values should get a made up label",
      );
    });
  });

  group("list constructors", () {
    test("Signal.list gives each signal its own default", () {
      final digits = Signal.list(3, (index) => index * 10, label: "digit");
      final signals = Signals();

      expect(
        [for (final digit in digits) signals.read(digit)],
        equals([0, 10, 20]),
        reason: "The value function should receive the index of each signal",
      );
      expect(
        digits.toSet(),
        hasLength(3),
        reason: "Every signal in the list should have its own identity",
      );
      expect(
        [for (final digit in digits) digit.debugLabel],
        equals(["digit_0", "digit_1", "digit_2"]),
        reason: "Signals should be labelled by index",
      );
    });

    test("TransitionProperties.hiddenList starts hidden", () {
      final cards = TransitionProperties.hiddenList(2, label: "card");
      final signals = Signals();

      expect(
        [for (final card in cards) signals.read(card.opacity)],
        equals([0.0, 0.0]),
        reason: "Hidden transitions should start invisible",
      );
      expect(
        [for (final card in cards) card.opacity.debugLabel],
        equals(["card_0_opacity", "card_1_opacity"]),
        reason: "Child signals should carry the indexed label",
      );
    });

    test("TransitionProperties.list starts visible", () {
      final cards = TransitionProperties.list(2, label: "card");
      final signals = Signals();

      expect(
        [for (final card in cards) signals.read(card.opacity)],
        equals([1.0, 1.0]),
        reason: "Visible transitions should start fully opaque",
      );
    });

    test("other signal kinds keep their type and labels", () {
      final transforms = Matrix4Signal.list(2, label: "transform");
      final edges = EdgeProperties.list(2, label: "edge");
      final signals = Signals();

      expect(
        signals.read(transforms[1]),
        equals(Matrix4.identity()),
        reason: "Transforms should start at the identity",
      );
      expect(
        edges[1].headProgress.debugLabel,
        equals("edge_1_end"),
        reason: "Edge progress signals should carry the indexed label",
      );
    });
  });

  group("Rewinding", () {
    test("restores list members to their earlier stage", () {
      final cards = TransitionProperties.hiddenList(3, label: "card");
      final harness = AnimationHarness((ref) sync* {
        yield* ref.stage("one", (ref) sync* {
          yield* ref.stagger([for (final card in cards) card.fadeIn(100.ms)]);
        });
        yield* ref.stage("two", (ref) sync* {
          yield* ref.all([for (final card in cards) card.hide()]);
        });
      })..run(1.seconds);

      harness.animator.nextStage(harness.ref);
      harness.run(100.ms);
      harness.animator.previousStage(harness.ref);

      expect(
        [for (final card in cards) harness.read(card.opacity)],
        equals([1.0, 1.0, 1.0]),
        reason: "Going back should show every card again",
      );
    });
  });
}
