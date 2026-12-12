import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

extension on AnimationHarness {
  List<double> opacities(List<TransitionProperties> transitions) => [
    for (final transition in transitions) read(transition.opacity),
  ];

  List<double> washes(List<TransitionProperties> transitions) => [
    for (final transition in transitions) read(transition.wash),
  ];
}

void main() {
  group("spotlight", () {
    test("dims the visible transitions that are not in focus", () {
      final cards = TransitionProperties.list(3, label: "card");
      final harness = AnimationHarness((ref) sync* {
        yield* ref(cards.spotlight([1], 1.seconds, focusScale: 1.2));
      })..run(2.seconds);

      expect(
        [harness.opacities(cards), harness.washes(cards)],
        [
          [1, 1, 1],
          [dimmedWash, 0, dimmedWash],
        ],
        reason:
            "Cards out of focus should stay whole under a wash of the page, "
            "so they still cover what lies behind them",
      );
      expect(
        harness.read(cards[1].transform).getMaxScaleOnAxis(),
        closeTo(1.2, 0.001),
        reason: "The card in focus should grow to the focus scale",
      );
    });

    test("brings everything back without focus", () {
      final cards = TransitionProperties.list(2, label: "card");
      final harness = AnimationHarness((ref) sync* {
        yield* ref(cards.spotlight([0], 1.seconds));
        yield* ref(cards.spotlight([], 1.seconds));
      })..run(3.seconds);

      expect(
        [harness.opacities(cards), harness.washes(cards)],
        [
          [1, 1],
          [0, 0],
        ],
        reason: "An empty focus should undo the spotlight",
      );
    });
  });
}
