import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

void main() {
  group("Signal identity", () {
    test("a relabeled signal is equal to the original and shares its state", () {
      final signals = Signals();
      final original = Signal.constant(0.0);
      final labeled = original.fillinDebugLabel("labeled");

      signals.set(labeled, 1.0);

      expect(
        labeled,
        equals(original),
        reason: "Relabeling must not create a different signal",
      );
      expect(
        labeled.debugLabel,
        equals("labeled"),
        reason: "The copy should carry the new label",
      );
      expect(
        signals.read(original),
        equals(1.0),
        reason:
            "Writing through the relabeled signal must update the original state slot",
      );
    });

    test("relabeling keeps the signal type", () {
      final transform = Matrix4Signal();

      expect(
        transform.fillinDebugLabel("transform"),
        isA<Matrix4Signal>(),
        reason: "Matrix4Signal helpers should stay available after relabeling",
      );
    });

    test("TransitionProperties animates the signals that were passed in", () {
      final opacity = Signal.constant(0.0);
      final transition = TransitionProperties(
        opacity: opacity,
        debugLabel: "card",
      );
      final harness = AnimationHarness((ref) sync* {
        yield* ref(transition.fadeIn(100.ms, curve: Curves.linear));
      })..run(200.ms);

      expect(
        harness.read(opacity),
        equals(1.0),
        reason:
            "Fading the transition must animate the caller's opacity signal",
      );
    });
  });

  group("Child debug labels", () {
    test("are unique per list item", () {
      final list = ItemList(
        "list",
        Place.fill,
        axis: Axis.vertical,
        List.filled(3, const SizedBox()),
      );

      expect(
        list.items.map((item) => item.room.share.debugLabel),
        equals(["list item 0 room", "list item 1 room", "list item 2 room"]),
        reason: "Every item should get its own label",
      );
    });
  });
}
