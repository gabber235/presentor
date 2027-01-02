import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

void main() {
  testWidgets("one inside another draws in full, as sharp as the outer one", (
    tester,
  ) async {
    final passing = ValueNotifier(true);
    addTearDown(passing.dispose);
    (DrawnFor, double?, bool?)? found;
    final inner = Builder(
      builder: (context) => DrawingFor(
        DrawnFor.of(context),
        child: Builder(
          builder: (context) {
            found = (
              DrawnFor.of(context),
              DrawingFor.scaleOf(context),
              DrawingFor.passingOf(context)?.value,
            );
            return const SizedBox();
          },
        ),
      ),
    );
    for (final scale in [2.0, 3.0, null]) {
      await tester.pumpWidget(
        DrawingFor(
          DrawnFor.film,
          scale: scale,
          isPassing: passing,
          child: inner,
        ),
      );
      expect(found, (
        DrawnFor.film,
        scale,
        null,
      ), reason: "Only what is passed should be left behind, at scale $scale");
    }
  });
}
