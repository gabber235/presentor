import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

/// A box at [rect] that draws nothing itself.
BoxActor _holder(String name, Rect rect) =>
    BoxActor(name, Place.rect(rect), (context) => const SizedBox());

final _network = _holder("network", const Rect.fromLTWH(0, 0, 400, 300));
final _card = _holder("card", const Rect.fromLTWH(600, 0, 400, 300));

/// The spot of the computer, the same in the network and in the card.
const _spot = Place.rect(Rect.fromLTWH(10, 10, 40, 40));

final _computer = BoxActor(
  "computer",
  _spot,
  (context) => const SizedBox.expand(key: ValueKey("computer")),
  parent: _network,
);

final _computerBox = find.byKey(const ValueKey("computer"));

void main() {
  Future<Signals> show(WidgetTester tester, List<Actor> actors) async {
    final signals = Signals();
    final shown = presentationHarness(signals, const World());
    signals.set(Cast.onStage, Cast(actors));
    for (final actor in actors) {
      signals.set(actor.presence, 1.0);
    }
    await tester.pumpWidget(shown);
    return signals;
  }

  testWidgets("a box moves from one parent into another, and stands in the "
      "world on its way", (tester) async {
    final signals = await show(tester, [_network, _card, _computer]);
    expect(tester.getRect(_computerBox), const Rect.fromLTWH(10, 10, 40, 40));

    final there = _spot.inside(_card);
    signals.set(_computer.place, Place.lerp(_spot.inside(_network), there, .5));
    await tester.pump();
    expect(
      tester.getRect(_computerBox),
      const Rect.fromLTWH(310, 10, 40, 40),
      reason: "Half way it is half way between both parents' spots",
    );

    signals.set(_network.presence, 0.0);
    await tester.pump();
    expect(
      tester.getRect(_computerBox).left,
      310,
      reason: "On its way it no longer stands in the network",
    );

    signals.set(_computer.place, there);
    await tester.pump();
    expect(tester.getRect(_computerBox), const Rect.fromLTWH(610, 10, 40, 40));

    signals
      ..set(_card.place, const Place.rect(Rect.fromLTWH(600, 500, 400, 300)))
      ..set(Cast.onStage, Cast([_card, _computer]));
    await tester.pump();
    expect(
      tester.getRect(_computerBox),
      const Rect.fromLTWH(610, 510, 40, 40),
      reason: "In the card it moves with the card, whatever the network does",
    );
  });

  testWidgets("a box whose parent is not on stage is not drawn", (
    tester,
  ) async {
    await show(tester, [_computer]);

    expect(tester.renderObject<RenderBox>(_computerBox).hasSize, isFalse);
  });

  test("a move keeps the parent unless its place names another", () {
    final harness = AnimationHarness((ref) sync* {
      yield* ref(_computer.to(const Place.rect(Rect.zero), Duration.zero));
    })..run(100.ms);
    expect(
      harness.read(_computer.place),
      const Place.rect(Rect.zero).inside(_network),
    );

    final into = AnimationHarness((ref) sync* {
      yield* ref(_computer.to(_spot.inside(_card), Duration.zero));
    })..run(100.ms);
    expect(into.read(_computer.place), _spot.inside(_card));
    expect(Place.parentOf(into.read(_computer.place)), _card);

    final out = AnimationHarness((ref) sync* {
      yield* ref(_computer.to(_spot.inside(null), Duration.zero));
    })..run(100.ms);
    expect(out.read(_computer.place), _spot);
  });

  test("every actor stands in the parent its place names", () {
    final signals = Signals();
    final reader = DerivedSignals(signals: signals);
    final layer = LayerActor("layer", (context) => const SizedBox());
    final inCard = LayerActor(
      "in card",
      (context) => const SizedBox(),
      parent: _card,
    );

    expect(layer.standsIn(reader), isNull);
    expect(inCard.standsIn(reader), _card);
    expect(_computer.standsIn(reader), _network);

    signals.set(_computer.place, _spot.inside(_card));
    expect(
      _computer.standsIn(reader),
      _card,
      reason: "A move into another parent is all it takes to stand in it",
    );
  });
}
