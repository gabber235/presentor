import "package:flutter/rendering.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

void main() {
  /// Lays [text] out in a room of [width], in the test font, whose letters
  /// are all 10 wide and high.
  Future<RenderParagraph> layOut(
    WidgetTester tester,
    String text,
    double width,
  ) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width,
            child: BalancedLines(
              child: Text(text, style: const TextStyle(fontSize: 10)),
            ),
          ),
        ),
      ),
    );
    return tester.renderObject<RenderParagraph>(find.text(text));
  }

  testWidgets("a last word alone is joined by the word before it", (
    tester,
  ) async {
    final paragraph = await layOut(tester, "aaaa aaaa aaaa aa", 150);

    expect(
      paragraph.size.height,
      20,
      reason: "The text should keep its two lines",
    );
    expect(
      paragraph.size.width,
      closeTo(90, 2),
      reason:
          "The lines should break after the second word, so they are 9 and "
          "7 letters long and not 14 and 2",
    );
  });

  testWidgets("one line is left as it is", (tester) async {
    final paragraph = await layOut(tester, "aaaa aaaa", 150);

    expect(
      paragraph.size,
      const Size(90, 10),
      reason: "A text that fits on one line should not be broken",
    );
  });

  testWidgets("a room without an end leaves the text on one line", (
    tester,
  ) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: UnconstrainedBox(
          child: BalancedLines(
            child: Text("aaaa aaaa aaaa", style: TextStyle(fontSize: 10)),
          ),
        ),
      ),
    );

    expect(
      tester.getSize(find.byType(BalancedLines)),
      const Size(140, 10),
      reason: "Without a width to break at, the text keeps its one line",
    );
  });
}
