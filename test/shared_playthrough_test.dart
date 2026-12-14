import "dart:async";

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";

import "_test_helpers.dart";

/// A first chapter that counts how often its script is played.
class _CountedSlide extends Slide {
  _CountedSlide();

  @override
  String get id => "_CountedSlide";

  int plays = 0;

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {
      plays++;
    });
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

    await tester.take(
      deck,
      1,
      overrides: Overrides({StudioSetting.knob.on("gap"): 4}),
    );
    await tester.take(
      deck,
      1,
      overrides: Overrides({StudioSetting.knob.on("gap"): 4}),
    );
    await tester.take(
      deck,
      1,
      overrides: Overrides({StudioSetting.knob.on("gap"): 8}),
    );

    expect(
      first.plays,
      equals(2),
      reason: "Each set of knob values has a play of its own",
    );
  });

  test("presentors opened on the same slides share their play", () {
    final first = _CountedSlide();
    final slides = <Slide>[first, MockSlide()];

    for (var copy = 0; copy < 3; copy++) {
      Presentor(
        signals: Signals(),
        slides: slides,
        start: const PresentationPosition(1),
      ).dispose();
    }

    expect(
      first.plays,
      equals(1),
      reason:
          "Presentors opened late on the same slides should start from one "
          "play of the chapters before them",
    );
  });

  test("a presentor whose signals hold a world plays the deck from it", () {
    final first = _CountedSlide();
    final slides = <Slide>[first, MockSlide()];
    final start = Signal.constant(0, debugLabel: "start");

    Presentor(
      signals: Signals(),
      slides: slides,
      start: const PresentationPosition(1),
    ).dispose();
    Presentor(
      signals: Signals()..set(start, 1),
      slides: slides,
      start: const PresentationPosition(1),
    ).dispose();

    expect(
      first.plays,
      equals(2),
      reason:
          "A deck that starts from another world is played on its own, "
          "not taken from the play that starts from nothing",
    );
  });

  testWidgets("after a hot reload of a presentation, its slides are played "
      "again", (tester) async {
    final first = _CountedSlide();
    final slides = <Slide>[first, MockSlide()];
    await tester.pumpWidget(
      MaterialApp(
        home: Presentation(
          slides: slides,
          initialSlide: 1,
          positionMemory: PositionMemory.none,
        ),
      ),
    );

    // The reload finishes with the frame it schedules.
    unawaited(tester.binding.reassembleApplication());
    await tester.pump();
    final beforeOpening = first.plays;
    Presentor(
      signals: Signals(),
      slides: slides,
      start: const PresentationPosition(1),
    ).dispose();

    expect(
      first.plays,
      equals(beforeOpening + 1),
      reason:
          "After a hot reload the slides may have changed in place, so a "
          "presentor opened on them should not reuse the play the "
          "presentation shared before it",
    );
  });
}
