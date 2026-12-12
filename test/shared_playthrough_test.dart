import "dart:async";

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";

import "_test_helpers.dart";

/// A first chapter that counts how often its script is played.
class _CountedSlide extends Slide {
  _CountedSlide();

  int plays = 0;

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    plays++;
    yield* ref.waitForInput();
  }
}

void main() {
  testWidgets("slides shown at a stage share the play of their deck", (
    tester,
  ) async {
    final first = _CountedSlide();
    final slides = <Slide>[first, MockSlide()];

    await tester.pumpWidget(
      MaterialApp(
        home: Row(
          children: [
            for (var copy = 0; copy < 3; copy++)
              Expanded(child: SlideAtStage(slides: slides, index: 1)),
          ],
        ),
      ),
    );

    expect(
      first.plays,
      equals(1),
      reason:
          "Three slides of the same deck should start from one play of "
          "the chapters before them",
    );
  });

  testWidgets("a hot reload plays the deck again, once", (tester) async {
    final first = _CountedSlide();
    final slides = <Slide>[first, MockSlide()];
    await tester.pumpWidget(
      MaterialApp(
        home: Row(
          children: [
            for (var copy = 0; copy < 3; copy++)
              Expanded(child: SlideAtStage(slides: slides, index: 1)),
          ],
        ),
      ),
    );

    // The reload finishes with the frame it schedules.
    unawaited(tester.binding.reassembleApplication());
    await tester.pump();

    expect(
      first.plays,
      equals(2),
      reason:
          "After a hot reload the slides may have changed, so the three "
          "slides start from one new play",
    );
  });

  testWidgets("takes of a deck share its play", (tester) async {
    final first = _CountedSlide();
    final deck = Deck(title: "shared", slides: [first, MockSlide()]);

    await tester.take(deck, 1);
    await tester.take(deck, 1, brightness: Brightness.dark);

    expect(
      first.plays,
      equals(1),
      reason: "Two takes of the same deck should play its chapters once",
    );
  });

  testWidgets("other knobs play the deck again", (tester) async {
    final first = _CountedSlide();
    final deck = Deck(title: "knobs", slides: [first, MockSlide()]);

    await tester.take(deck, 1, knobs: const {"gap": 4});
    await tester.take(deck, 1, knobs: const {"gap": 4});
    await tester.take(deck, 1, knobs: const {"gap": 8});

    expect(
      first.plays,
      equals(2),
      reason: "Each set of knob values has a play of its own",
    );
  });
}
