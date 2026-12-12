import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

const _start = Rect.fromLTWH(0, 0, 40, 40);
const _end = Rect.fromLTWH(400, 300, 40, 40);

final _letter = BoxActor(
  "letter",
  const Place.rect(_start),
  (context) => const SizedBox.expand(key: ValueKey("letter")),
);

void main() {
  testWidgets("a move along an arc swings its middle off the straight line, "
      "as a material arc does", (tester) async {
    final signals = Signals()
      ..set(Cast.onStage, Cast([_letter]))
      ..set(_letter.presence, 1.0);
    await tester.pumpWidget(presentationHarness(signals, const World()));

    signals.set(
      _letter.place,
      Place.lerp(
        const Place.rect(_start),
        const Place.rect(_end),
        .5,
        arc: true,
      ),
    );
    await tester.pump();

    final middle = MaterialPointArcTween(
      begin: _start.center,
      end: _end.center,
    ).transform(.5);
    final drawn = tester.getRect(find.byKey(const ValueKey("letter")));
    expect(drawn.center.dx, moreOrLessEquals(middle.dx));
    expect(drawn.center.dy, moreOrLessEquals(middle.dy));
    expect(drawn.size, _start.size);
    expect(
      drawn.center,
      isNot(Rect.lerp(_start, _end, .5)!.center),
      reason: "Half way along the arc is not half way along the line",
    );
  });

  test("a move along an arc ends at the plain place", () {
    final harness = AnimationHarness((ref) sync* {
      yield* ref(_letter.to(const Place.rect(_end), 300.ms, arc: true));
    })..run(1.seconds);

    expect(harness.read(_letter.place), const Place.rect(_end));
  });
}
