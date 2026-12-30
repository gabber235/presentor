import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/presentor_3d.dart";

import "support.dart";

const _pale = Surface(Color(0xffd8d4cc), rough: 1);

/// A room with a floor, a back wall and a roof, seen from its open side.
List<Actor> _room(String name, Light light, {List<Shape> things = const []}) {
  final space = Space(
    name,
    light: light,
    camera: Shot.from(const (320, 700, 100), to: const (320, 180, 90)),
    within: const ((120, 40, 0), (520, 340, 200)),
  );
  return [
    space,
    for (final (index, (spot, shape)) in [
      (const Spot(320, 180), const Shape.box(440, 320, 6, surface: _pale)),
      (const Spot(320, 30), const Shape.box(440, 20, 220, surface: _pale)),
      (
        const Spot(320, 180, z: 200),
        const Shape.box(440, 320, 20, surface: _pale),
      ),
      (const Spot(110, 180), const Shape.box(20, 320, 220, surface: _pale)),
      (const Spot(530, 180), const Shape.box(20, 320, 220, surface: _pale)),
      for (final thing in things) (const Spot(320, 180, z: 90), thing),
    ].indexed)
      Solid("$name $index", spot, (read) => shape, space: space),
  ];
}

double _light(Color color) => color.computeLuminance();

void main() {
  testWidgets("a roof is seen from below", (tester) async {
    final stage = Stage(tester, _room("roof", const Light(sun: 0)));
    await stage.show();
    expect(
      _light(stage.at(320, 25)),
      lessThan(.9),
      reason: "The underside of the roof should hide the white slide",
    );
  });

  testWidgets("the light of the sky stays out of a room", (tester) async {
    const sky = Light(sun: 0);
    final shut = Stage(tester, _room("room", sky));
    await shut.show();
    await shut.keep("room");
    final open = Stage(tester, [
      for (final actor in _room("field", sky))
        if (actor.name != "field 2") actor,
    ]);
    await open.show();
    await open.keep("field");
    // The back wall, close under where the roof is.
    expect(
      _light(shut.at(320, 130)),
      lessThan(_light(open.at(320, 130)) * .75),
      reason: "Under a roof the back wall should get less of the sky",
    );
  });

  testWidgets("a lamp lights what is near it and not what is behind a wall", (
    tester,
  ) async {
    const night = Light(power: .02, sun: 0);
    final dark = Stage(tester, _room("dark", night));
    await dark.show();
    final lit = Stage(
      tester,
      _room(
        "lit",
        night,
        things: const [Shape.lamp(strength: 1.5, radius: 3, reach: 600)],
      ),
    );
    await lit.show();
    await lit.keep("lamp");
    expect(
      _light(lit.at(320, 180)),
      greaterThan(_light(dark.at(320, 180)) * 3),
      reason: "The lamp should light the back wall",
    );
    for (var x = 140.0; x < 500; x++) {
      expect(
        (lit.at(x, 150).g - lit.at(x + 1, 150).g).abs(),
        lessThan(4 / 255),
        reason: "The wall should not throw a shadow on itself, at $x",
      );
    }
  });

  testWidgets("what is behind the solids waits for what it loads", (
    tester,
  ) async {
    var isRead = false;
    var painted = 0;
    final space = Space(
      "window",
      camera: const Shot.at(320, 180, height: 700, tilt: 20),
      loads: () async => isRead = true,
      behind: (read) => (canvas, view) {
        expect(isRead, isTrue, reason: "It should be loaded before it is used");
        painted++;
        canvas.drawPaint(Paint()..color = const Color(0xff203050));
      },
    );
    final stage = Stage(tester, [
      space,
      Solid(
        "box",
        const Spot(320, 180),
        (read) => const Shape.box(80, 80, 60, surface: _pale),
        space: space,
      ),
    ]);
    await stage.show();
    expect(painted, greaterThan(0), reason: "It should be drawn");
    expect(
      stage.at(20, 20),
      looksLike(const Color(0xff203050), within: 3),
      reason: "Beside the solids it should show as it was drawn",
    );
  });
}
