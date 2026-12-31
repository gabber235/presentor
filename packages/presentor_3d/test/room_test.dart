import "dart:math";

import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/presentor_3d.dart";

import "support.dart";

const _pale = Surface(Color(0xffd8d4cc), rough: 1);
const _red = Color(0xffc02010);
const _clear = Color(0x00ffffff);

/// A room with a floor, a back wall and a roof, seen from its open side.
List<Actor> _room(
  String name,
  Light light, {
  List<Shape> things = const [],
  Shot? camera,
}) {
  final space = Space(
    name,
    light: light,
    camera:
        camera ?? Shot.from(const (320, 700, 100), to: const (320, 180, 90)),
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

/// A ball that mirrors all around it.
final _ball = Shape.turned([
  for (var turn = -90; turn <= 90; turn += 6)
    (45 * cos(turn * pi / 180), 45 * sin(turn * pi / 180)),
], surface: const Surface(Color(0xffffffff), rough: .1, metal: 1));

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

  testWidgets("a mirror in a room shows what stands around it", (tester) async {
    Future<Color> mirrored(Color wall) async {
      final stage = Stage(
        tester,
        _room(
          "mirror",
          const Light(sun: 0, power: 2),
          things: [
            Shape.box(
              6,
              300,
              180,
              surface: Surface(wall, rough: 1),
            ).at(const Spot(-185, 0)),
            _ball,
          ],
        ),
      );
      await stage.show();
      await stage.keep("mirror");
      expect(
        _light(stage.at(320, 180)),
        greaterThan(.3),
        reason: "The open side should mirror as the sky, not as a hole",
      );
      return stage.at(281, 168);
    }

    final red = await mirrored(_red);
    final pale = await mirrored(_pale.color);
    expect(
      red.r / red.g,
      greaterThan(pale.r / pale.g * 1.3),
      reason: "The red wall should show in the ball",
    );
  });

  testWidgets("a mirror shows a wall as dark as the roof makes it", (
    tester,
  ) async {
    const dim = Light(sun: 0, power: .5);
    final shut = Stage(tester, _room("shut", dim, things: [_ball]));
    await shut.show();
    final open = Stage(tester, [
      for (final actor in _room("open", dim, things: [_ball]))
        if (actor.name != "open 2") actor,
    ]);
    await open.show();
    expect(
      _light(shut.at(355, 172)),
      lessThan(_light(open.at(355, 172)) * .9),
      reason: "The wall in the ball should get less of the sky too",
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

  testWidgets("a solid and the light follow the signals they are given", (
    tester,
  ) async {
    final seconds = Signal.constant(0.0, debugLabel: "seconds");
    final space = Space(
      "sky",
      camera: const Shot.at(320, 180, height: 360, tilt: 1),
      shines: Signal.derived(
        (signals) => Light(power: 1 - .9 * signals.read(seconds)),
        initialValue: const Light(),
      ),
    );
    final stage = Stage(tester, [
      space,
      Solid("ground", const Spot(320, 180), (read) {
        return const Shape.box(640, 360, 4, surface: _pale);
      }, space: space),
      Solid(
        "kite",
        const Spot(100, 180),
        (read) => const Shape.box(80, 80, 10, surface: Surface(_red)),
        space: space,
        follows: Signal.derived(
          (signals) => Spot(100 + 400 * signals.read(seconds), 180, z: 60),
          initialValue: const Spot(100, 180, z: 60),
        ),
      ),
    ]);
    await stage.show();
    final day = _light(stage.at(320, 60));
    expect(
      stage.at(80, 180).g,
      lessThan(stage.at(320, 180).g * .6),
      reason: "The kite should start on the left",
    );
    stage.signals.set(seconds, 1.0);
    await stage.settle();
    expect(
      stage.at(540, 180).g,
      lessThan(stage.at(320, 180).g * .6),
      reason: "The kite should have followed its signal to the right",
    );
    expect(
      _light(stage.at(320, 60)),
      lessThan(day * .4),
      reason: "The light should have followed its signal into the evening",
    );
  });

  testWidgets("a page on glass lets through what it leaves open", (
    tester,
  ) async {
    final space = Space(
      "window",
      camera: const Shot.at(320, 180, height: 360, tilt: 1),
      light: const Light(),
    );
    final stage = Stage(tester, [
      space,
      Solid(
        "wall",
        const Spot(320, 180),
        (read) => const Shape.box(640, 360, 4, surface: _pale),
        space: space,
      ),
      Solid(
        "pane",
        const Spot(320, 180, z: 40),
        (read) => const Shape.box(300, 200, 1, surface: Surface(_clear)),
        page: (context) => const Align(
          alignment: Alignment.centerLeft,
          child: SizedBox(
            width: 150,
            height: 200,
            child: ColoredBox(color: _red),
          ),
        ),
        space: space,
      ),
    ]);
    await stage.show();
    expect(
      stage.at(250, 180).g,
      lessThan(stage.at(60, 180).g * .6),
      reason: "What is printed on the pane should show",
    );
    expect(
      stage.at(390, 180).g,
      greaterThan(stage.at(60, 180).g * .7),
      reason: "The wall should show where nothing is printed",
    );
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

  testWidgets("what is drawn in front covers the solids", (tester) async {
    final space = Space(
      "map",
      camera: const Shot.at(320, 180, height: 360, tilt: 1),
      light: const Light(),
      front: (read) => (canvas, view) {
        final at = view.project(200, 180, 4)!;
        canvas.drawRect(
          Rect.fromCenter(center: at, width: 60, height: 60),
          Paint()..color = _red,
        );
      },
    );
    final stage = Stage(tester, [
      space,
      Solid(
        "table",
        const Spot(320, 180),
        (read) => const Shape.box(640, 360, 4, surface: _pale),
        space: space,
      ),
    ]);
    await stage.show();
    expect(
      stage.at(200, 180).g,
      lessThan(stage.at(440, 180).g * .6),
      reason: "The mark should lie on the table",
    );
  });

  testWidgets("a shadow falls on ground far below what the camera looks at", (
    tester,
  ) async {
    final space = Space(
      "street",
      camera: Shot.from(const (320, 180, 700), to: const (320, 181, 300)),
      light: const Light(turn: -90, tilt: 45, sun: .8),
    );
    final stage = Stage(tester, [
      space,
      Solid(
        "ground",
        const Spot(320, 180),
        (read) => const Shape.box(1400, 900, 4, surface: _pale),
        space: space,
      ),
      Solid(
        "sign",
        const Spot(320, 180, z: 80),
        (read) => const Shape.box(80, 80, 6, surface: _pale),
        space: space,
      ),
    ]);
    await stage.show();
    await stage.keep("street");
    expect(
      _light(stage.at(245, 180)),
      lessThan(_light(stage.at(440, 180)) * .7),
      reason: "The shadow of the sign should lie beside it",
    );
  });

  testWidgets("light gets below a thing that hangs in a room", (tester) async {
    final stage = Stage(
      tester,
      _room(
        "hangs",
        const Light(sun: 0),
        camera: Shot.from(const (317, 420, 70), to: const (317, 183, 10)),
        things: [
          const Shape.box(
            56,
            56,
            12,
            surface: _pale,
          ).at(const Spot(-3, 3, z: -62)),
        ],
      ),
    );
    await stage.show();
    expect(
      _light(stage.at(320, 185)),
      greaterThan(.01),
      reason: "What light is around the thing should get below it",
    );
  });

  testWidgets("the floor of a room is in the shade from close by too", (
    tester,
  ) async {
    Future<double> floor({required bool hasRoof}) async {
      final all = _room(
        "close",
        const Light(turn: -60, tilt: 30, sun: .9),
        camera: Shot.from(const (320, 180, 185), to: const (320, 181, 155)),
        things: const [Shape.box(10, 10, 4, surface: _pale)],
      );
      final stage = Stage(tester, [
        for (final actor in all)
          if (hasRoof || actor.name != "close 2") actor,
      ]);
      await stage.show();
      return _light(stage.at(120, 180));
    }

    expect(
      await floor(hasRoof: true),
      lessThan(await floor(hasRoof: false) * .4),
      reason: "The roof should keep the sun off the floor",
    );
  });
}
