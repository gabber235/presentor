import "package:flutter/painting.dart";

import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/presentor_3d.dart";
import "package:scene3d/scene.dart" show UnlitMaterial, UnskinnedGeometry;
import "package:scene3d/src/render/draw_order.dart";
import "package:scene3d/src/render/render_scene.dart";

import "support.dart";

const _across = 6;
const _down = 3;

/// Pairs of blocks of which the tops lie in one plane and share a part of it.
List<Actor> _pairs(String name) {
  final space = Space(name, light: const Light(sun: 0));
  return [
    space,
    for (var pair = 0; pair < _across * _down; pair++)
      for (final side in [0, 1])
        Solid(
          "$name $pair $side",
          Spot(
            70 + pair % _across * 95 + side * 24,
            70 + pair ~/ _across * 110,
          ),
          (read) => Shape.box(
            48,
            60,
            20,
            surface: Surface(
              HSVColor.fromAHSV(1, pair * 10 + side * 180, .8, .9).toColor(),
            ),
          ),
          space: space,
        ),
  ];
}

void main() {
  testWidgets("parts that share a plane lie the same way every time", (
    tester,
  ) async {
    final first = Stage(tester, _pairs("first"));
    await first.show();
    final again = Stage(tester, _pairs("again"));
    await again.show();

    Color shared(Stage stage, int pair) =>
        stage.at(82 + pair % _across * 95, 70 + pair ~/ _across * 110);
    expect(
      [
        for (var pair = 0; pair < _across * _down; pair++)
          if (shared(first, pair) != shared(again, pair)) pair,
      ],
      isEmpty,
      reason: "Chance should not decide which of two blocks is on top",
    );
    expect(
      again.dots,
      first.dots,
      reason: "The same scene should give the same picture",
    );
  });

  test("two groups keep their order when the first of a group has left", () {
    final [leaves, stays, joins] = [
      for (var item = 0; item < 3; item++)
        RenderItem(geometry: UnskinnedGeometry(), material: UnlitMaterial()),
    ];
    final (wood, steel) = (Object(), Object());
    final places = SharedPlaces()
      ..add(steel, stays)
      ..add(wood, joins)
      ..add(wood, leaves)
      ..settle();
    expect(
      places[wood],
      lessThan(places[steel]),
      reason: "The first part of the scene is of wood",
    );

    places
      ..add(steel, stays)
      ..add(wood, joins)
      ..settle();
    expect(
      places[wood],
      lessThan(places[steel]),
      reason: "Parts that touch would change places in the middle of a move",
    );

    places
      ..clear()
      ..add(steel, stays)
      ..add(wood, joins)
      ..settle();
    expect(
      places[steel],
      lessThan(places[wood]),
      reason: "A picture by itself knows nothing of what was there before",
    );
  });
}
