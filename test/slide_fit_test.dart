import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// Text in the square test font: every letter is as wide as the font is
/// tall, so sizes can be worked out by hand.
const _style = TextStyle(fontFamily: "FlutterTest", fontSize: 20, height: 1);

extension on WidgetTester {
  /// Shows [child] in a [SlideFit] in a room of [room].
  Future<void> pumpFit(
    Widget child, {
    Size room = const Size(400, 200),
    double largest = 2,
    double stretch = 1,
    Alignment alignment = Alignment.topLeft,
  }) => pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox.fromSize(
          size: room,
          child: SlideFit(
            largest: largest,
            stretch: stretch,
            alignment: alignment,
            child: child,
          ),
        ),
      ),
    ),
  );

  /// How much larger than its own size the child of the [SlideFit] is drawn.
  double get scale => renderObject<RenderSlideFit>(find.byType(SlideFit)).scale;

  /// How many lines the one text on screen takes.
  int get lines =>
      (getSize(find.byType(Text)).height / _style.fontSize!).round();
}

void main() {
  testWidgets("a few words grow to the largest size allowed", (tester) async {
    await tester.pumpFit(const Text("Hi", style: _style), largest: 3);

    expect(
      tester.scale,
      equals(3),
      reason: "Two letters fit the room at three times their size",
    );
    expect(
      tester.getSize(find.byType(Text)) * tester.scale,
      equals(const Size(120, 60)),
      reason: "The words should be drawn three times as large",
    );
  });

  testWidgets("in a room it does not have to fill, a fit is as large as "
      "what it shows", (tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 400,
            height: 200,
            child: Center(
              child: SlideFit(largest: 3, child: Text("Hi", style: _style)),
            ),
          ),
        ),
      ),
    );

    expect(
      tester.getSize(find.byType(SlideFit)),
      equals(const Size(120, 60)),
      reason: "A card around the fit should hug the enlarged words",
    );
  });

  testWidgets("many words are drawn smaller until they fit", (tester) async {
    await tester.pumpFit(
      const Text(
        "one two three four five six seven eight nine ten eleven twelve "
        "thirteen fourteen fifteen sixteen seventeen eighteen nineteen twenty "
        "and then a good deal more words to fill the room with text",
        style: _style,
      ),
    );
    final drawn = tester.getSize(find.byType(Text)) * tester.scale;

    expect(
      tester.scale,
      lessThan(1),
      reason: "Text that does not fit at its own size should shrink",
    );
    expect(
      (drawn.width <= 400.5, drawn.height <= 200.5),
      equals((true, true)),
      reason: "The shrunk text should fit its room both ways",
    );
    expect(
      drawn.height,
      greaterThan(200 * RenderSlideFit.step * RenderSlideFit.step),
      reason: "The text should not shrink further than it has to",
    );
  });

  testWidgets("a long word is never broken to make the text larger", (
    tester,
  ) async {
    await tester.pumpFit(const Text("Internationalization", style: _style));

    expect(
      tester.lines,
      equals(1),
      reason: "A single word should stay on one line",
    );
    expect(
      tester.scale,
      moreOrLessEquals(1, epsilon: 0.01),
      reason: "A 400 wide word fills a 400 wide room at its own size",
    );
  });

  testWidgets("the words stand where the alignment says", (tester) async {
    await tester.pumpFit(
      const Text("Hi", style: _style),
      largest: 1,
      alignment: Alignment.bottomRight,
    );
    final text = tester.renderObject<RenderBox>(find.byType(Text));

    expect(
      text.localToGlobal(Offset.zero),
      equals(const Offset(360, 180)),
      reason: "The words should stand in the bottom right corner of the room",
    );
  });

  testWidgets("a column that spreads opens up over spare room", (tester) async {
    await tester.pumpFit(
      const Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text("Hi", style: _style),
          Text("Ho", style: _style),
        ],
      ),
      largest: 1,
      stretch: 1.5,
    );

    expect(
      tester.getTopLeft(find.text("Ho")).dy,
      equals(40),
      reason:
          "Two 20 high lines need 40 and may take 60 of the 200 high room, "
          "so the second line should stand at the bottom of those 60",
    );
  });

  testWidgets("a column that fills its room is not stretched", (tester) async {
    await tester.pumpFit(
      const Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text("Hi", style: _style),
          Text("Ho", style: _style),
        ],
      ),
      largest: 5,
      stretch: 1.5,
    );

    expect(
      tester.scale,
      equals(5),
      reason: "Two lines of two letters fill the 200 high room at 5 times",
    );
    expect(
      tester.getSize(find.byType(Column)).height,
      equals(40),
      reason: "A column that already fills the room has nothing to spread",
    );
  });

  testWidgets("a tap lands on the enlarged child", (tester) async {
    var taps = 0;
    await tester.pumpFit(
      GestureDetector(
        onTap: () => taps++,
        child: const Text("Hi", style: _style),
      ),
      largest: 3,
    );

    await tester.tapAt(const Offset(110, 50));
    expect(
      taps,
      equals(1),
      reason:
          "A tap inside the drawn words, outside their own small box, "
          "should reach them",
    );
  });

  testWidgets("without a bounded room the child keeps its own size", (
    tester,
  ) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Row(
          children: [SlideFit(child: Text("Hi", style: _style))],
        ),
      ),
    );

    expect(
      tester.scale,
      equals(1),
      reason: "There is no room to fill, so nothing should be scaled",
    );
  });

  test("a style fits every text of a group at one size", () {
    const room = Size(200, 40);
    final fitted = _style.fitting(["Sea", "A much longer text"], room);
    final single = _style.fitting(["Sea"], room);

    expect(
      single.fontSize,
      equals(40),
      reason: "One short word should grow to the largest size allowed",
    );
    expect(
      fitted.fontSize,
      lessThan(single.fontSize!),
      reason: "The longest text should decide the size of all of them",
    );
    final painter = TextPainter(
      text: TextSpan(text: "A much longer text", style: fitted),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: room.width);
    addTearDown(painter.dispose);
    expect(
      painter.height,
      lessThanOrEqualTo(room.height),
      reason: "At the fitted size the longest text should fit the room",
    );
  });

  test("a fitted style never breaks a word", () {
    final fitted = _style.fitting(["Square"], const Size(100, 400));

    expect(
      fitted.fontSize! * "Square".length,
      lessThanOrEqualTo(100.5),
      reason: "The word should fit the width whole, however high the room",
    );
  });
}
