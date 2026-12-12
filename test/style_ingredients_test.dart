import "dart:math" as math;
import "dart:ui" show PictureRecorder;

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/style.dart";

class _Lines extends Fake implements Canvas {
  final lines = <(Offset, Offset)>[];

  @override
  void drawLine(Offset p1, Offset p2, Paint paint) => lines.add((p1, p2));
}

extension on WidgetTester {
  Future<BuildContext> pumpContext(Brightness brightness, Widget child) async {
    late BuildContext captured;
    await pumpWidget(
      MaterialApp(
        theme: buildTheme(brightness),
        home: Builder(
          builder: (context) {
            captured = context;
            return child;
          },
        ),
      ),
    );
    return captured;
  }
}

const _planet = TilePlanet(center: Offset(800, 900), radius: 400);

void main() {
  for (final brightness in Brightness.values) {
    testWidgets("a ${brightness.name} sky fades to the page's surface", (
      tester,
    ) async {
      final context = await tester.pumpContext(brightness, const SizedBox());
      final look = SkyLook.of(context);
      final theme = Theme.of(context);

      expect(
        look.skyBottom,
        equals(theme.colorScheme.surface),
        reason: "The sky should meet the page without a seam",
      );
      expect(
        look.shapes,
        equals([for (var i = 0; i < 5; i++) context.slide.shape(i)]),
        reason: "The sky's accents should be the slide theme's shapes",
      );
      expect(
        look.dark,
        equals(brightness == Brightness.dark),
        reason: "The look should know whether it is for a dark page",
      );
      expect(
        look,
        equals(SkyLook.of(context)),
        reason:
            "Two looks of the same theme should be equal, so painters "
            "do not repaint for nothing",
      );
    });
  }

  testWidgets("the sky background paints the theme's look over its room", (
    tester,
  ) async {
    final context = await tester.pumpContext(
      Brightness.light,
      const SkyBackground(),
    );
    final paint = tester.widget<CustomPaint>(
      find.descendant(
        of: find.byType(SkyBackground),
        matching: find.byType(CustomPaint),
      ),
    );

    expect(
      (paint.painter! as SkyPainter).look,
      equals(SkyLook.of(context)),
      reason: "Without a look of its own the sky should take the theme's",
    );
    expect(
      tester.getSize(find.byType(SkyBackground)),
      equals(tester.view.physicalSize / tester.view.devicePixelRatio),
      reason: "The sky should fill all the room it is given",
    );
  });

  test("a beam's dashes flow along it and stop at its growth", () {
    final early = _Lines()
      ..drawBeam(Offset.zero, const Offset(100, 0), 0, Colors.white);
    final later = _Lines()
      ..drawBeam(Offset.zero, const Offset(100, 0), 0.1, Colors.white);
    final half = _Lines()
      ..drawBeam(
        Offset.zero,
        const Offset(100, 0),
        0,
        Colors.white,
        growth: 0.5,
      );

    expect(
      early.lines.map((line) => line.$1.dx),
      equals([0, 18, 36, 54, 72, 90]),
      reason: "A dash should start every 18 units at time 0",
    );
    expect(
      later.lines.first.$1.dx,
      closeTo(4.8, 1e-9),
      reason: "The dashes should travel 48 units a second",
    );
    expect(
      half.lines.every((line) => line.$2.dx <= 50),
      isTrue,
      reason: "A half grown beam should not reach past its middle",
    );
  });

  test("only solid shapes can be drawn as one tile", () {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);

    expect(
      () =>
          canvas.drawTile(Offset.zero, 10, Colors.white, shape: TileShape.ring),
      throwsArgumentError,
      reason: "A ring tile has no solid fill to draw",
    );
    recorder.endRecording().dispose();
  });

  test("the planet's land drifts right as it turns", () {
    const cell = Offset(700, 600);
    final land = [
      for (var x = 0; x < 40; x++) _planet.isLand(cell + Offset(x * 17, 0), 0),
    ];
    final turned = [
      for (var x = 0; x < 40; x++)
        _planet.isLand(cell + Offset(x * 17 + _planet.spinAt(3), 0), 3),
    ];

    expect(land, contains(true), reason: "Setup: the row crosses land");
    expect(land, contains(false), reason: "Setup: the row crosses sea");
    expect(
      turned,
      equals(land),
      reason:
          "After three seconds the land should have moved right by the "
          "planet's spin and kept its shape",
    );
  });

  test("a point on the planet's surface is its radius from the centre", () {
    for (final turn in [-1.0, 0.0, 0.5, 2.0]) {
      expect(
        (_planet.onSurface(turn, inset: 20) - _planet.center).distance,
        closeTo(380, 1e-9),
        reason: "A point $turn radians round should lie 20 below the surface",
      );
    }
    expect(
      _planet.onSurface(0).dy,
      closeTo(_planet.center.dy - _planet.radius, 1e-9),
      reason: "Turn 0 should be the top of the planet",
    );
  });

  test("waves stay between 0 and 1 and roll on with time", () {
    const cell = Offset(300, 200);
    final heights = [for (var t = 0; t < 100; t++) tileWaveAt(cell, t / 10)];

    expect(
      heights.every((h) => h >= 0 && h <= 1),
      isTrue,
      reason: "A wave's height should stay within 0 and 1",
    );
    expect(
      heights.toSet().length,
      greaterThan(50),
      reason: "The sea should shimmer rather than stand still",
    );
  });

  test("stars scatter the same way from the same seed and keep clear", () {
    bool avoid(Offset point) => point.dx < 200;
    TileStars field() => TileStars.scatter(
      center: const Offset(500, 500),
      area: const Rect.fromLTWH(0, 0, 400, 300),
      count: 30,
      avoid: avoid,
    );
    final one = field();
    final two = field();

    expect(one.stars, hasLength(30), reason: "The field should hold 30 stars");
    expect(
      [for (final star in one.stars) (star.angle, star.distance, star.phase)],
      equals([
        for (final star in two.stars) (star.angle, star.distance, star.phase),
      ]),
      reason:
          "The same seed should scatter the stars the same way, so "
          "every seek and golden image shows the same sky",
    );
    expect(
      one.stars.every(
        (star) => star.size >= 8 && star.size <= 19 && star.shape < 3,
      ),
      isTrue,
      reason: "Every star should be a solid tile of the default sizes",
    );
    expect(
      one.stars.map((star) => one.positionOf(star, 0)).any(avoid),
      isFalse,
      reason: "No star should be placed where the field must keep clear",
    );
  });

  test("a star steps aside for what passes close, and only then", () {
    final field = TileStars(
      center: Offset.zero,
      stars: const [
        TileStar(
          angle: 0,
          distance: 300,
          size: 10,
          color: 0,
          shape: 0,
          phase: 0,
        ),
      ],
    );
    final star = field.stars.single;
    final still = field.positionOf(star, 0);
    final pushed = field.positionOf(
      star,
      0,
      passing: [still - const Offset(50, 0)],
    );
    final far = field.positionOf(
      star,
      0,
      passing: [still - const Offset(200, 0)],
    );

    expect(
      pushed.dx,
      greaterThan(still.dx),
      reason: "A star should step away from something passing close by",
    );
    expect(
      far,
      equals(still),
      reason: "Something out of reach should leave the star where it is",
    );
    expect(
      field.positionOf(star, 100).direction,
      closeTo(0.4, 1e-9),
      reason: "The field should turn 0.004 radians a second",
    );
    expect(
      [
        for (var t = 0; t < 70; t++) field.twinkleOf(star, t / 10),
      ].reduce(math.max),
      lessThanOrEqualTo(0.8),
      reason: "A star should never shine brighter than 0.8",
    );
  });
}
