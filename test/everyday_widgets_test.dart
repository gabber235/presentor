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
