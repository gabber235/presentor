import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

void main() {
  late Signals signals;
  late Signal<double> page;
  late List<int> taps;

  setUp(() {
    signals = Signals();
    page = Signal.constant(0.0, debugLabel: "page");
    taps = [];
  });

  Future<void> pumpPages(
    WidgetTester tester, {
    Axis scrollDirection = Axis.horizontal,
    double spacing = 0,
  }) async {
    await tester.pumpWidget(
      presentationHarness(
        signals,
        Center(
          child: SizedBox(
            width: 400,
            height: 400,
            child: SignaledWipe(
              signal: page,
              scrollDirection: scrollDirection,
              spacing: spacing,
              children: [
                for (var index = 0; index < 3; index++)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => taps.add(index),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<List<int>> tapAt(WidgetTester tester, Offset local) async {
    taps.clear();
    final topLeft = tester.getTopLeft(find.byType(SignaledWipe));
    await tester.tapAt(topLeft + local);
    return List.of(taps);
  }

  testWidgets("shows only the current page on whole page numbers", (
    tester,
  ) async {
    signals.set(page, 1.0);
    await pumpPages(tester);

    for (final point in const [Offset(10, 10), Offset(390, 390)]) {
      expect(
        await tapAt(tester, point),
        equals([1]),
        reason: "Page 1 should cover the whole view at $point",
      );
    }
  });

  testWidgets("follows the page signal", (tester) async {
    await pumpPages(tester);
    signals.set(page, 2.0);
    await tester.pump();

    expect(
      await tapAt(tester, const Offset(200, 200)),
      equals([2]),
      reason: "Changing the signal should switch the visible page",
    );
  });

  testWidgets("wipes vertically when scrolling vertically", (tester) async {
    signals.set(page, 0.5);
    await pumpPages(tester, scrollDirection: Axis.vertical);

    expect(
      await tapAt(tester, const Offset(200, 100)),
      equals([1]),
      reason: "The top half should already show the next page",
    );
    expect(
      await tapAt(tester, const Offset(200, 300)),
      equals([0]),
      reason: "The bottom half should still show the current page",
    );
  });

  testWidgets("leaves a gap of the given spacing between pages", (
    tester,
  ) async {
    signals.set(page, 0.5);
    await pumpPages(tester, spacing: 40);

    expect(
      await tapAt(tester, const Offset(200, 200)),
      isEmpty,
      reason:
          "The spacing between the two pages should not belong to either page",
    );
    expect(
      await tapAt(tester, const Offset(150, 200)),
      equals([1]),
      reason: "Left of the gap is the next page",
    );
  });
}
