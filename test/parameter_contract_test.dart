import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

void main() {
  group("SignaledWipe.reverse", () {
    Future<List<int>> tapAt(
      WidgetTester tester, {
      required bool reverse,
      required double dx,
    }) async {
      final signals = Signals();
      final page = Signal.constant(0.25, debugLabel: "page");
      final taps = <int>[];
      await tester.pumpWidget(
        presentationHarness(
          signals,
          Center(
            child: SizedBox(
              width: 400,
              height: 200,
              child: SignaledWipe(
                signal: page,
                reverse: reverse,
                children: [
                  for (var index = 0; index < 2; index++)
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
      final topLeft = tester.getTopLeft(find.byType(SignaledWipe));
      await tester.tapAt(topLeft + Offset(dx, 100));
      return taps;
    }

    testWidgets("reveals the next page from the start by default", (
      tester,
    ) async {
      expect(
        await tapAt(tester, reverse: false, dx: 40),
        equals([1]),
        reason: "At page 0.25 the first quarter should show the next page",
      );
    });

    testWidgets("reveals the next page from the end when reversed", (
      tester,
    ) async {
      expect(
        await tapAt(tester, reverse: true, dx: 40),
        equals([0]),
        reason:
            "When reversed the first quarter should still show the current page",
      );
      expect(
        await tapAt(tester, reverse: true, dx: 360),
        equals([1]),
        reason: "When reversed the next page should be revealed from the end",
      );
    });
  });

  group("Signals type errors", () {
    test("name the requested type", () {
      final signals = Signals();
      final number = Signal.constant(1, debugLabel: "number");
      signals.setSignalData<dynamic>(
        number,
        const ConstantSignalData<String>("text"),
      );

      expect(
        () => signals.read(number),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            "message",
            contains("`int`"),
          ),
        ),
        reason:
            "The error should mention the requested type instead of \"Type\"",
      );
    });
  });
}
