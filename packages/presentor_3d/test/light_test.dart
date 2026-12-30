import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart" hide Switch;
import "package:presentor_3d/presentor_3d.dart";

import "support.dart";

void main() {
  testWidgets("a red wall colours the white floor beside it", (tester) async {
    final room = Space(
      "room",
      camera: const Shot.at(320, 180, height: 380, tilt: 35),
      light: const Light(turn: -90, tilt: 50, sun: .8),
    );
    final floor = Solid(
      "floor",
      const Spot(320, 180),
      (read) =>
          const Shape.sheet(620, 340, surface: Surface(Color(0xffe8e8e8))),
      space: room,
    );
    final wall = Solid(
      "wall",
      const Spot(420, 180),
      (read) =>
          const Shape.box(20, 240, 160, surface: Surface(Color(0xffd02020))),
      space: room,
    );
    final stage = Stage(tester, [room, floor, wall]);
    await stage.show();
    await stage.settle();
    await stage.settle();
    await stage.keep("bounce");
    final near = stage.at(385, 200);
    final far = stage.at(120, 200);
    expect(
      near.r / near.g,
      greaterThan(far.r / far.g * 1.05),
      reason: "Light from the wall should redden the floor next to it",
    );
  });

  testWidgets("a sheet beside a box is lit as well as one alone", (
    tester,
  ) async {
    final room = Space("room", light: const Light(sun: .4));
    const color = Color(0xffd8d4cc);
    final sheet = Solid(
      "sheet",
      const Spot(320, 180),
      (read) => const Shape.sheet(600, 340, surface: Surface(color, rough: 1)),
      space: room,
    );
    final box = Solid(
      "box",
      const Spot(320, 90),
      (read) =>
          const Shape.box(120, 60, 30, surface: Surface(Color(0xff3f7f8c))),
      space: room,
    );
    final stage = Stage(tester, [room, box, sheet]);
    await stage.show();
    for (var x = 40.0; x < 620; x += 40) {
      expect(
        stage.at(x, 300),
        looksLike(color, within: 10),
        reason: "At $x the light should reach the sheet",
      );
    }
  });

  for (final bend in [0.0, 30.0]) {
    testWidgets("an open sheet bent $bend degrees keeps its brightness", (
      tester,
    ) async {
      final room = Space("room", light: const Light(sun: .4));
      const color = Color(0xffd8d4cc);
      final sheet = Solid(
        "sheet",
        const Spot(320, 180),
        (read) => Shape.sheet(
          600,
          340,
          bend: bend,
          surface: const Surface(color, rough: 1),
        ),
        space: room,
      );
      final stage = Stage(tester, [room, sheet]);
      await stage.show();
      await stage.keep("open_${bend.round()}");
      for (final x in [60.0, 180.0, 320.0, 460.0, 580.0]) {
        expect(
          stage.at(x, 180),
          looksLike(color, within: bend == 0 ? 8 : 24),
          reason: "The sheet at $x should be about as bright as its drawing",
        );
      }
    });
  }
}
