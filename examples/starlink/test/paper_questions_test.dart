import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor_test/presentor_test.dart";
import "package:starlink/queue/corner_chart.dart";
import "package:starlink/queue/paper_questions.dart";
import "package:starlink/queue/sky_stage.dart";
import "package:starlink/starlink.dart";

void main() {
  setUpAll(loadAppFonts);

  testWidgets("the small cards stand in one row, clear of the corner chart", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: starlinkDeck.effectiveTheme,
        home: const SkyCanvasBox(
          child: Stack(
            children: [
              QuestionCards(
                queue: (drop: 1, check: 1),
                sharing: (drop: 1, check: 1),
                tcp: (drop: 1, check: 0),
              ),
            ],
          ),
        ),
      ),
    );
    final cards = [
      for (final question in PaperQuestion.values)
        tester.getRect(
          find.byWidgetPredicate(
            (widget) =>
                widget is MiniQuestionCard && widget.question == question,
          ),
        ),
    ];
    expect(
      cards.first.topLeft,
      const Offset(QuestionRow.left, QuestionRow.top),
    );
    for (final card in cards) {
      expect(card.top, QuestionRow.top);
    }
    for (var index = 1; index < cards.length; index++) {
      expect(
        cards[index].left - cards[index - 1].right,
        QuestionRow.cardGap,
        reason: "The gap before card ${index + 1}",
      );
    }
    // The tile mark sticks 14 units out of the last card's right edge.
    expect(cards.last.right + 14, lessThan(cornerChartSlot.left - 24));
  });
}
