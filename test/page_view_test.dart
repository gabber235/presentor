import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

void main() {
  final page = Signal.constant(0.5, debugLabel: "page");
  final names = ["one", "two", "three"];

  Widget view(
    Signals signals, {
    Axis axis = Axis.horizontal,
    bool reverse = false,
    TextDirection direction = TextDirection.ltr,
    Size size = const Size(400, 200),
  }) => presentationHarness(
    signals,
    Directionality(
      textDirection: direction,
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox.fromSize(
          size: size,
          child: SignaledPageView(
            signal: page,
            scrollDirection: axis,
            reverse: reverse,
            children: [
              for (final name in names)
                SizedBox.expand(key: ValueKey(name), child: Text(name)),
            ],
          ),
        ),
      ),
    ),
  );

  Offset? placeOf(WidgetTester tester, String name) {
    final found = find.byKey(ValueKey(name));
    return found.evaluate().isEmpty ? null : tester.getTopLeft(found);
  }

  testWidgets("the first frame shows two pages halfway", (tester) async {
    await tester.pumpWidget(view(Signals()));
    expect(
      [for (final name in names) placeOf(tester, name)],
      [const Offset(-200, 0), const Offset(200, 0), null],
      reason: "at 0.5 each of the first two pages fills half",
    );
    await tester.pumpAndSettle();
    expect(
      placeOf(tester, "one"),
      const Offset(-200, 0),
      reason: "and it stays there",
    );
  });

  testWidgets("the pages follow the signal and the size of the view", (
    tester,
  ) async {
    final signals = Signals();
    await tester.pumpWidget(view(signals));
    signals.set(page, 1.25);
    await tester.pump();
    expect(
      [for (final name in names) placeOf(tester, name)],
      [null, const Offset(-100, 0), const Offset(300, 0)],
      reason: "a quarter of the way from the second to the third",
    );
    await tester.pumpWidget(view(signals, size: const Size(200, 200)));
    expect(
      placeOf(tester, "three"),
      const Offset(150, 0),
      reason: "a smaller view keeps the page",
    );
    signals.set(page, 2.0);
    await tester.pump();
    expect(
      [for (final name in names) placeOf(tester, name)],
      [null, null, Offset.zero],
      reason: "a whole page is alone",
    );
  });

  testWidgets("the pages run the way they are asked to", (tester) async {
    for (final (name, widget, second) in [
      ("down", view(Signals(), axis: Axis.vertical), const Offset(0, 100)),
      (
        "up",
        view(Signals(), axis: Axis.vertical, reverse: true),
        const Offset(0, -100),
      ),
      ("reversed", view(Signals(), reverse: true), const Offset(-200, 0)),
      (
        "right to left",
        view(Signals(), direction: TextDirection.rtl),
        const Offset(-200, 0),
      ),
    ]) {
      await tester.pumpWidget(widget);
      expect(placeOf(tester, "two"), second, reason: name);
    }
  });
}
