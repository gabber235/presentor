import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

void main() {
  late Signals signals;
  late Signal<String> title;

  setUp(() {
    signals = Signals();
    title = Signal.constant("", debugLabel: "title");
  });

  Text renderedText(WidgetTester tester) => tester.widget<Text>(
    find.descendant(of: find.byType(SignaledText), matching: find.byType(Text)),
  );

  testWidgets("shows the signal value and follows changes", (tester) async {
    signals.set(title, "Hello");
    await tester.pumpWidget(presentationHarness(signals, SignaledText(title)));

    expect(
      find.text("Hello"),
      findsOneWidget,
      reason: "The current value should be shown",
    );

    signals.set(title, "World");
    await tester.pump();
    expect(
      find.text("World"),
      findsOneWidget,
      reason: "The text should rebuild when the signal changes",
    );
  });

  testWidgets("keeps its line with a placeholder when empty", (tester) async {
    await tester.pumpWidget(presentationHarness(signals, SignaledText(title)));

    expect(
      renderedText(tester).data,
      equals(" "),
      reason:
          "An empty value should render the default single-space placeholder",
    );
    expect(
      tester.getSize(find.byType(SignaledText)).height,
      greaterThan(0),
      reason: "The placeholder keeps the line height",
    );
  });

  testWidgets("can collapse or use a custom placeholder", (tester) async {
    await tester.pumpWidget(
      presentationHarness(signals, SignaledText(title, placeholder: "...")),
    );

    expect(
      renderedText(tester).data,
      equals("..."),
      reason: "A custom placeholder should be shown for empty values",
    );
  });

  testWidgets("forwards text styling", (tester) async {
    signals.set(title, "Styled");
    await tester.pumpWidget(
      presentationHarness(
        signals,
        SignaledText(
          title,
          style: const TextStyle(fontSize: 42),
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          softWrap: false,
        ),
      ),
    );
    final text = renderedText(tester);

    expect(
      text.style?.fontSize,
      equals(42),
      reason: "The style should be passed to Text",
    );
    expect(
      [text.textAlign, text.maxLines, text.overflow, text.softWrap],
      equals([TextAlign.center, 1, TextOverflow.ellipsis, false]),
      reason: "Layout options should be passed to Text",
    );
  });
}
