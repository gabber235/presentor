import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

BoxActor _square(String name, Place place) => BoxActor(
  name,
  place,
  (context) => SizedBox(key: ValueKey(name), width: 20, height: 20),
);

Future<void> _show(WidgetTester tester, List<Actor> cast) async {
  final signals = Signals()..set(Cast.onStage, Cast(cast));
  for (final actor in cast) {
    signals.set(actor.presence, 1.0);
  }
  await tester.pumpWidget(presentationHarness(signals, const World()));
}

void main() {
  testWidgets("an actor beside another stands by it, also when it entered "
      "the stage before its anchor", (tester) async {
    final anchor = _square("anchor", const Place.at(Offset(100, 100)));
    final tag = _square(
      "tag",
      Place.beside(anchor, side: Alignment.centerRight, gap: 5),
    );

    await _show(tester, [tag, anchor]);

    expect(
      tester.getRect(find.byKey(const ValueKey("tag"))),
      const Rect.fromLTWH(125, 100, 20, 20),
    );
  });

  testWidgets("actors beside each other in a circle throw at layout", (
    tester,
  ) async {
    final a = _square("a", const Place.at(Offset.zero));
    final b = _square("b", Place.beside(a));
    final signals = Signals()
      ..set(Cast.onStage, Cast([a, b]))
      ..set(a.presence, 1.0)
      ..set(b.presence, 1.0)
      ..set(a.place, Place.beside(b));

    await tester.pumpWidget(presentationHarness(signals, const World()));

    expect(tester.takeException(), isA<FlutterError>());
  });
}
