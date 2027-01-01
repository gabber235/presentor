import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

final _score = Signal.constant(0.0, debugLabel: "score");
final _background = Signal.constant(Colors.white, debugLabel: "background");

void main() {
  testWidgets("SignaledNumber shows the number with its digits", (
    tester,
  ) async {
    final signals = Signals()..set(_score, 41.6);
    await tester.pumpWidget(
      presentationHarness(
        signals,
        Column(
          children: [
            SignaledNumber(_score),
            SignaledNumber(_score, fractionDigits: 1),
            SignaledNumber(_score, format: (value) => "${value.round()} %"),
          ],
        ),
      ),
    );

    expect(
      tester.widgetList<Text>(find.byType(Text)).map((text) => text.data),
      ["42", "41.6", "42 %"],
      reason: "The number should be rounded to the digits or formatted",
    );

    signals.set(_score, 7.0);
    await tester.pump();
    expect(
      find.text("7"),
      findsOneWidget,
      reason: "The text should follow the signal",
    );
  });

  group("RollingNumber", () {
    Future<List<String?>> digitsAt(WidgetTester tester, double value) async {
      await tester.pumpWidget(
        presentationHarness(Signals(), RollingNumber(value)),
      );
      return [
        for (final text in tester.widgetList<Text>(find.byType(Text)))
          text.data,
      ];
    }

    testWidgets("stands still on and near a whole number", (tester) async {
      for (final value in [2009.0, 2009.2, 2008.8]) {
        expect(await digitsAt(tester, value), [
          "2",
          "0",
          "0",
          "9",
        ], reason: "$value should rest on 2009 without half a digit");
      }
    });

    testWidgets("rolls only the digits that change", (tester) async {
      expect(
        await digitsAt(tester, 2009.5),
        containsAllInOrder(["2", "0", "0", "1", "9", "0"]),
        reason: "the ten should turn along with the nine, the rest stand",
      );
      expect(
        find.byType(ClipRect),
        findsNWidgets(2),
        reason: "only the last two digits should be rolling",
      );
    });

    testWidgets("keeps its width while it rolls", (tester) async {
      await digitsAt(tester, 2009);
      final still = tester.getSize(find.byType(RollingNumber));
      await digitsAt(tester, 2009.5);

      expect(
        tester.getSize(find.byType(RollingNumber)),
        equals(still),
        reason: "a rolling year should not push its neighbours",
      );
    });

    testWidgets("grows a digit as it passes ninety nine", (tester) async {
      expect(await digitsAt(tester, 99.9), [
        "1",
        "0",
        "0",
      ], reason: "99.9 is all but a hundred");
    });
  });

  group("RisingText", () {
    Future<Size> sizeAt(WidgetTester tester, double shown) async {
      await tester.pumpWidget(
        presentationHarness(
          Signals(),
          RisingText("Merry Christmas", shown: shown),
        ),
      );
      return tester.getSize(find.byType(RisingText));
    }

    testWidgets("keeps its size on its way in and out", (tester) async {
      final rest = await sizeAt(tester, 1);
      for (final shown in [0.0, 0.5, 1.5, 2.0]) {
        expect(
          await sizeAt(tester, shown),
          equals(rest),
          reason: "the text should not push its neighbours at $shown",
        );
      }
    });

    testWidgets("comes from below and leaves upwards", (tester) async {
      await sizeAt(tester, 1);
      final rest = tester.getTopLeft(find.text("Christmas")).dy;

      await sizeAt(tester, 0.5);
      expect(
        tester.getTopLeft(find.text("Christmas")).dy,
        greaterThan(rest),
        reason: "the last word should still be rising halfway in",
      );

      await sizeAt(tester, 1.8);
      expect(
        tester.getTopLeft(find.text("Merry ")).dy,
        lessThan(rest),
        reason: "the first word should be leaving upwards",
      );
    });

    testWidgets("fades the further a word is from its place", (tester) async {
      Future<double> opacityAt(double shown) async {
        await sizeAt(tester, shown);
        return tester
            .widget<Opacity>(
              find
                  .ancestor(
                    of: find.text("Merry "),
                    matching: find.byType(Opacity),
                  )
                  .first,
            )
            .opacity;
      }

      expect(
        await opacityAt(0),
        equals(0),
        reason: "a word that has yet to rise should not be seen",
      );
      expect(
        await opacityAt(1.5),
        inExclusiveRange(0, 1),
        reason: "a word on its way out should be fading",
      );
      expect(
        await opacityAt(2),
        equals(0),
        reason: "a word that is gone should leave no sliver at its line",
      );
    });

    testWidgets("moves as one line without a stagger", (tester) async {
      Future<(double, double)> tops(double stagger) async {
        await tester.pumpWidget(
          presentationHarness(
            Signals(),
            RisingText("Merry Christmas", shown: 0.5, stagger: stagger),
          ),
        );
        return (
          tester.getTopLeft(find.text("Merry ")).dy,
          tester.getTopLeft(find.text("Christmas")).dy,
        );
      }

      final (first, last) = await tops(0.4);
      expect(
        first,
        lessThan(last),
        reason: "with a stagger the first word should be ahead",
      );
      final (start, end) = await tops(0);
      expect(
        start,
        equals(end),
        reason: "without a stagger both words should be equally high",
      );
    });
  });

  testWidgets("SignaledColor paints the color of its signal", (tester) async {
    final signals = Signals()..set(_background, Colors.green);
    await tester.pumpWidget(
      presentationHarness(signals, SignaledColor(signal: _background)),
    );

    expect(
      tester.widget<ColoredBox>(find.byType(ColoredBox)).color,
      Colors.green,
      reason: "The box should be painted in the color of the signal",
    );
  });
}
