import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:fold_in_half/fold_in_half.dart";
import "package:presentor/presentor.dart";

extension on WidgetTester {
  Presentor get show =>
      widget<PresentationData>(find.byType(PresentationData).first).presentor;
  Future<void> start({bool reduced = false}) async {
    view.devicePixelRatio = 1;
    view.physicalSize = const Size(390, 844);
    addTearDown(view.reset);
    if (reduced) {
      platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(platformDispatcher.clearAccessibilityFeaturesTestValue);
    }
    await pumpWidget(DeckApp(deck: foldInHalfDeck));
    await pump(16.ms);
    await pump(2.seconds);
  }

  Future<void> go(int slide, [int stage = 0]) async {
    show.jumpTo(PresentationPosition(slide, stage), time: 6.seconds);
    await pump();
    await pump();
  }

  Future<void> touch(String label) async {
    await tap(find.bySemanticsLabel(RegExp(label)).first);
    for (var i = 0; i < 12; i++) {
      await pump(180.ms);
    }
  }
}

void main() {
  testWidgets("The camera stays bounded across the dive and replay", (
    tester,
  ) async {
    await tester.start();
    for (var turn = 0; turn < 2; turn++) {
      await tester.go(6);
      tester.show.nextStage();
      for (var frame = 0; frame < 100; frame++) {
        await tester.pump(33.ms);
      }
      final cameras = tester.show.signals.debugValues.keys.where(
        (s) => s.debugLabel == "camera",
      );
      expect(
        cameras.length,
        2,
        reason:
            "Each paper world must reuse its camera across frames and visits",
      );
    }
  });

  testWidgets("Bringing the free edge to the zoomed top finishes the fold", (
    tester,
  ) async {
    await tester.start();
    await tester.go(2);
    await tester.timedDragFrom(
      const Offset(195, 754),
      const Offset(0, -431),
      480.ms,
    );
    await tester.pump();
    expect(
      find.bySemanticsLabel("Unfold A1"),
      findsOneWidget,
      reason: "The fold lands when the finger reaches the visible top edge",
    );
  });

  testWidgets("The length demonstration separates and reunites the edges", (
    tester,
  ) async {
    await tester.start();
    tester.show.jumpTo(const PresentationPosition(5), time: 2030.ms);
    await tester.pump();
    await tester.pump();
    expect(
      find.bySemanticsLabel(RegExp("Ratio 1.630")),
      findsOneWidget,
      reason: "The mismatch must be visible even without a drag",
    );
    await tester.go(5);
    expect(
      find.bySemanticsLabel(RegExp("Ratio 1.414")),
      findsOneWidget,
      reason: "The two edges should meet again before the next fold",
    );
  });

  testWidgets("A sheet can be raised from its colour and put back", (
    tester,
  ) async {
    await tester.start();
    await tester.go(6);
    await tester.touch("Lift A4");
    expect(
      find.bySemanticsLabel("Return A4"),
      findsOneWidget,
      reason: "The green swatch should lift the fourth sheet",
    );
    await tester.touch("Return A4");
    expect(
      find.bySemanticsLabel("Lift A4"),
      findsOneWidget,
      reason: "A second tap should put the sheet back",
    );
  });
  testWidgets("Every stage plays in order and reviews back to the poster", (
    tester,
  ) async {
    await tester.start();
    final positions = [
      for (final (slide, count) in [2, 3, 2, 2, 2, 3, 1, 3, 2, 2].indexed)
        for (var step = 0; step < count; step++)
          PresentationPosition(slide, step),
    ];
    for (final position in positions.skip(1)) {
      tester.show.nextStage();
      await tester.pump();
      await tester.pump(6.seconds);
      expect(
        tester.show.position.value,
        position,
        reason: "Next must reach $position including the automatic pairings",
      );
    }
    for (final position in positions.reversed.skip(1)) {
      tester.show.previousStage();
      await tester.pump();
      expect(
        tester.show.position.value,
        position,
        reason: "Back must reach $position without skipping any print",
      );
    }
    expect(
      tester.takeException(),
      isNull,
      reason: "All the pages should paint on a portrait phone",
    );
  });

  testWidgets("The fold, compass and ratio accept touch and keyboard input", (
    tester,
  ) async {
    await tester.start();
    await tester.touch("Straighten");
    expect(
      tester.show.position.value,
      const PresentationPosition(0, 1),
      reason: "Tapping the flower should straighten the poster",
    );
    await tester.go(2);
    await tester.dragFrom(const Offset(194, 755), const Offset(0, -195));
    await tester.pump();
    await tester.pump(350.ms);
    await tester.touch("Fold A0");
    expect(
      tester.show.position.value,
      const PresentationPosition(2, 1),
      reason: "The paused flap can be tapped home",
    );
    await tester.go(4);
    await tester.touch("Swing the diagonal");
    expect(
      tester.show.position.value,
      const PresentationPosition(4, 1),
      reason: "A tap must finish the compass swing",
    );
    await tester.go(5);
    await tester.timedDragFrom(
      const Offset(200, 383),
      const Offset(0, 50),
      350.ms,
    );
    await tester.pump();
    await tester.pump(400.ms);
    expect(
      find.bySemanticsLabel(RegExp("Ratio 1.414")),
      findsNothing,
      reason: "Dragging away from the diagonal should separate the outlines",
    );
    await tester.touch("Snap to square");
    expect(
      find.bySemanticsLabel(RegExp("Ratio 1.414")),
      findsOneWidget,
      reason: "The mark must restore the exact diagonal",
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump(500.ms);
    expect(
      find.bySemanticsLabel(RegExp("Ratio 1.454")),
      findsOneWidget,
      reason: "The focused ratio should move without a pointer",
    );
  });

  testWidgets("Rapid taps each double the block under the first flower", (
    tester,
  ) async {
    await tester.start();
    await tester.go(8);
    final first = tester.getCenter(
      find.bySemanticsLabel("Double the first ticket"),
    );
    for (var tap = 0; tap < 5; tap++) {
      await tester.tapAt(first);
      await tester.pump(120.ms);
    }
    await tester.pump(600.ms);
    expect(
      find.bySemanticsLabel("Double 32 tickets"),
      findsOneWidget,
      reason: "A tap during a pairing should finish it and start the next",
    );
  });

  testWidgets("The selected ticket follows the hand, review and restart", (
    tester,
  ) async {
    await tester.start();
    await tester.go(8);
    await tester.touch("Double the first ticket");
    expect(
      find.bySemanticsLabel("Double 2 tickets"),
      findsOneWidget,
      reason: "One touch should add one pair",
    );
    await tester.longPress(find.bySemanticsLabel("Double 2 tickets"));
    await tester.pump();
    await tester.pump(6.seconds);
    final grid = find.bySemanticsLabel(RegExp("256 Bloom"));
    expect(
      grid,
      findsOneWidget,
      reason: "Holding should finish all the remaining pairs",
    );
    await tester.tapAt(tester.getRect(grid).bottomRight - const Offset(6, 6));
    await tester.pump();
    await tester.pump(400.ms);
    expect(
      find.bySemanticsLabel("Take ticket 256"),
      findsOneWidget,
      reason: "The last row and column should identify ticket 256",
    );
    tester.show.nextStage();
    await tester.pump();
    await tester.pump(2.seconds);
    expect(
      find.bySemanticsLabel("Take Bloom ticket 256"),
      findsOneWidget,
      reason: "The chosen ticket must reach the hand",
    );
    tester.show.previousStage();
    await tester.pump();
    expect(
      find.bySemanticsLabel(RegExp("Lift ticket 256")),
      findsOneWidget,
      reason: "Review should preserve the visitor's choice",
    );
    tester.show.nextStage();
    await tester.pump();
    await tester.touch("Take Bloom");
    await tester.touch("Compare the poster");
    expect(
      find.bySemanticsLabel("Compare the ticket"),
      findsOneWidget,
      reason: "The poster should come to the front",
    );
    await tester.touch("Begin again");
    expect(
      tester.show.position.value,
      PresentationPosition.start,
      reason: "The arrow should return to the opening print",
    );
  });

  testWidgets("Reduced motion lands without waiting for the camera", (
    tester,
  ) async {
    await tester.start(reduced: true);
    await tester.go(6);
    tester.show.nextStage();
    await tester.pump(16.ms);
    await tester.pump(16.ms);
    expect(
      find.bySemanticsLabel("A8. Measure the ticket"),
      findsOneWidget,
      reason: "The ticket must be ready on arrival",
    );
    await tester.touch("A8. Measure");
    expect(
      tester.show.position.value,
      const PresentationPosition(7, 1),
      reason: "A tap should show the dimensions without hurrying a move",
    );
  });
}
