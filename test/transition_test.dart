import "package:flutter/animation.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

extension on AnimationHarness {
  /// Where [transition] is moved to.
  Offset offsetOf(TransitionProperties transition) {
    final translation = read(transition.transform).getTranslation();
    return Offset(translation.x, translation.y);
  }
}

void main() {
  test("each edge lies the distance away on its side", () {
    expect(
      [for (final edge in Edge.values) edge.offset(10)],
      const [Offset(0, -10), Offset(0, 10), Offset(-10, 0), Offset(10, 0)],
      reason:
          "top, bottom, left and right should point up, down, left and "
          "right",
    );
  });

  test("slideIn starts at the edge it comes from and ends in place", () {
    final card = TransitionProperties(debugLabel: "card");
    final harness = AnimationHarness((ref) sync* {
      yield* ref(
        card.slideIn(
          100.ms,
          from: Edge.top,
          distance: 40,
          curve: Curves.linear,
        ),
      );
    })..tick();

    expect(
      harness.offsetOf(card),
      const Offset(0, -40),
      reason: "A slide in from the top should start 40 above its place",
    );

    harness.run(200.ms);
    expect(
      harness.offsetOf(card),
      Offset.zero,
      reason: "A slide in should end where the element belongs",
    );
  });

  test("slideOut moves to the given offset", () {
    final card = TransitionProperties(debugLabel: "card");
    final harness = AnimationHarness((ref) sync* {
      yield* ref(card.slideOut(100.ms, offset: const Offset(30, -20)));
    })..run(200.ms);

    expect(
      harness.offsetOf(card),
      const Offset(30, -20),
      reason: "A slide out with an offset should end at that offset",
    );
    expect(
      harness.read(card.opacity),
      0,
      reason: "A slide out should fade the element out",
    );
  });
}
