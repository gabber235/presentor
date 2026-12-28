import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";
import "package:you_didnt_hide_that/you_didnt_hide_that.dart";

void main() {
  setUpAll(loadAppFonts);
  testWidgets("The vote, puzzle, answer and checklist survive a round trip", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      DeckApp(deck: hidingDeck, themeMemory: ThemeModeMemory.none),
    );
    final player = tester
        .widget<PresentationData>(find.byType(PresentationData).first)
        .presentor;
    const steps = [1, 3, 3, 2, 1, 2, 3];
    final stops = [
      for (final (i, n) in steps.indexed)
        for (var j = 0; j < n; j++) PresentationPosition(i, j),
    ];
    for (final (path, key) in [
      (stops, LogicalKeyboardKey.arrowRight),
      (stops.reversed.skip(1), LogicalKeyboardKey.arrowLeft),
      (stops.skip(1), LogicalKeyboardKey.arrowRight),
    ]) {
      for (final stop in path) {
        if (player.position.value != stop) {
          await tester.sendKeyEvent(key);
        }
        for (var frame = 0; frame < 24; frame++) {
          await tester.pump(100.ms);
        }
        expect(
          player.position.value,
          stop,
          reason: "The keyboard should land on stop $stop",
        );
        expect(
          tester.takeException(),
          isNull,
          reason: "Stop $stop should render cleanly",
        );
        if (stop == const PresentationPosition(2, 1)) {
          expect(
            find.text("?"),
            findsNWidgets(2),
            reason: "Reviewing the question must hide both answers again",
          );
        }
        if (stop == const PresentationPosition(2, 2)) {
          expect(
            find.text("?"),
            findsNothing,
            reason: "The two matching digits should replace the question marks",
          );
        }
      }
    }
  });
}
