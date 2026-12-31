import "dart:math" hide Rectangle;

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart" hide Switch;
import "package:presentor/presentor.dart";
import "package:presentor_3d/presentor_3d.dart";
import "package:scene3d/src/render/irradiance_field.dart";

import "support.dart";

const blue = Surface(Color(0xff2f6fb0));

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
    final near = stage.at(385, 200);
    final far = stage.at(120, 200);
    expect(
      near.r / near.g,
      greaterThan(far.r / far.g * 1.05),
      reason: "Light from the wall should redden the floor next to it",
    );
  });

  testWidgets("light that has come to rest follows a wall that moves", (
    tester,
  ) async {
    final usual = LightTuning.restsAfter;
    addTearDown(() => LightTuning.restsAfter = usual);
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
    LightTuning.restsAfter = 24;
    double redAt(double x) => stage.at(x, 200).r / stage.at(x, 200).g;
    await stage.settle();
    expect(
      redAt(385),
      greaterThan(redAt(120) * 1.05),
      reason: "The floor should be red beside the wall",
    );
    stage.signals.set(wall.place, const Spot(220, 180));
    await stage.settle();
    expect(
      redAt(185),
      greaterThan(redAt(520) * 1.05),
      reason: "The red should have gone along with the wall",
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

  testWidgets("film keeps what is hardly lit apart from black", (tester) async {
    Future<double> shown(Light light) async {
      final room = Space("room", light: light);
      final sheet = Solid(
        "sheet",
        const Spot(320, 180),
        (read) => const Shape.sheet(
          600,
          340,
          surface: Surface(Color(0xff262626), rough: 1),
        ),
        space: room,
      );
      final stage = Stage(tester, [room, sheet]);
      await stage.show();
      return stage.at(320, 180).computeLuminance();
    }

    expect(
      await shown(const Light(film: 1)),
      greaterThan(await shown(const Light()) * 1.5),
      reason: "A dark sheet should not sink into black on film",
    );
  });

  testWidgets("a wide sun gives a shadow a wide edge", (tester) async {
    Future<int> edge(double soft) async {
      final room = Space(
        "room",
        light: Light(turn: -90, tilt: 45, sun: .9, soft: soft),
      );
      final floor = Solid(
        "floor",
        const Spot(320, 180),
        (read) =>
            const Shape.sheet(620, 340, surface: Surface(Color(0xffe8e8e8))),
        space: room,
      );
      final roof = Solid(
        "roof",
        const Spot(200, 180, z: 100),
        (read) => const Shape.box(80, 200, 10, surface: blue),
        space: room,
      );
      final stage = Stage(tester, [room, floor, roof]);
      await stage.show();
      final row = [
        for (var x = 250.0; x < 460; x++) stage.at(x, 180).computeLuminance(),
      ];
      final shade = row.reduce(min);
      final lit = row.reduce(max);
      expect(
        shade,
        lessThan(lit * .7),
        reason: "The roof should throw a shadow",
      );
      return row
          .where(
            (it) =>
                it > shade + .2 * (lit - shade) &&
                it < shade + .8 * (lit - shade),
          )
          .length;
    }

    expect(
      await edge(12),
      greaterThan(await edge(.5) + 6),
      reason: "The edge should get wide with the sun",
    );
  });

  testWidgets("grain makes a flat surface uneven", (tester) async {
    Future<double> spread(Grain? grain) async {
      final room = Space("room", light: const Light(sun: .9));
      final sheet = Solid(
        "sheet",
        const Spot(320, 180),
        (read) => Shape.sheet(
          600,
          340,
          surface: Surface(const Color(0xff808080), grain: grain),
        ),
        space: room,
      );
      final stage = Stage(tester, [room, sheet]);
      await stage.show();
      final row = [
        for (var x = 200.0; x < 440; x++) stage.at(x, 180).computeLuminance(),
      ];
      return row.reduce(max) - row.reduce(min);
    }

    expect(
      await spread(const Grain(size: 6, depth: .5)),
      greaterThan(await spread(null) + .03),
      reason: "The bumps should catch the light",
    );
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
      for (final x in [60.0, 180.0, 320.0, 460.0, 580.0]) {
        expect(
          stage.at(x, 180),
          looksLike(color, within: bend == 0 ? 8 : 24),
          reason: "The sheet at $x should be about as bright as its drawing",
        );
      }
    });
  }

  testWidgets("the first light on a drawing does not change its brightness", (
    tester,
  ) async {
    final room = Space("room");
    const paper = Color(0xffb0a890);
    final sheet = Solid(
      "sheet",
      const Spot(320, 180),
      (read) => const Shape.sheet(640, 360, surface: Surface(paper)),
      space: room,
    );
    final stage = Stage(tester, [room, sheet]);
    await stage.show();
    await stage.warm();
    for (final light in [.001, .002, .004]) {
      stage.signals.set(
        room.light,
        Light.lerp(Light.page, const Light(), light),
      );
      await stage.step();
      expect(stage.space.isFlat, isFalse, reason: "The light has come");
      for (final x in [40.0, 320.0, 600.0]) {
        expect(
          stage.at(x, 180),
          looksLike(paper, within: 3),
          reason: "Hardly any light has come yet at $x",
        );
      }
    }
  });

  testWidgets("a thing that comes in elsewhere leaves a shadow as it is", (
    tester,
  ) async {
    final room = Space(
      "room",
      camera: const Shot.at(320, 180, height: 360, tilt: 20),
      light: const Light(turn: -90, tilt: 50, sun: .8),
    );
    final floor = Solid(
      "floor",
      const Spot(320, 180),
      (read) =>
          const Shape.sheet(640, 360, surface: Surface(Color(0xffd0d0d0))),
      space: room,
    );
    final box = Solid(
      "box",
      const Spot(320, 180, z: 30),
      (read) => const Shape.box(120, 80, 30, surface: blue),
      space: room,
    );
    final desk = Solid(
      "desk",
      const Spot(320, 180, z: -60),
      (read) => const Shape.box(6000, 6000, 40, surface: blue),
      space: room,
    );
    final stage = Stage(tester, [room, floor, box, desk]);
    stage.signals.set(desk.presence, 0.0);
    await stage.show();
    final before = [for (var x = 340.0; x < 600; x += 2) stage.at(x, 180)];
    expect(
      before.map((it) => it.g).reduce(min),
      lessThan(.6),
      reason: "The box throws a shadow there",
    );
    stage.signals.set(desk.presence, 1.0);
    await stage.settle();
    for (final (index, color) in before.indexed) {
      expect(
        stage.at(340.0 + index * 2, 180),
        looksLike(color, within: 5),
        reason: "The desk lies under it all, out of the light at $index",
      );
    }
  });

  testWidgets("a sky that changes evenly lights evenly", (tester) async {
    Light dawn(double t) {
      final color = Color.lerp(Colors.black, const Color(0xffa0a0a0), t)!;
      return Light(
        sun: 0,
        sky: Sky(zenith: color, horizon: color, ground: color),
      );
    }

    final room = Space(
      "room",
      camera: const Shot.at(320, 180, height: 380, tilt: 35),
      light: dawn(0),
    );
    final stage = Stage(tester, [
      room,
      Solid(
        "floor",
        const Spot(320, 180),
        (read) => const Shape.box(640, 360, 4, surface: Surface(Colors.white)),
        space: room,
      ),
    ], use: DrawnFor.film);
    await stage.show();
    double floor() {
      var sum = 0.0;
      for (var x = 20.0; x < 640; x += 10) {
        for (var y = 260.0; y < 350; y += 10) {
          sum += stage.at(x, y).r;
        }
      }
      return sum;
    }

    final steps = <double>[];
    var before = floor();
    for (var frame = 1; frame <= 48; frame++) {
      stage.signals.set(room.light, dawn(frame / 48));
      await stage.step();
      final now = floor();
      if (frame > 16) steps.add(now - before);
      before = now;
    }
    final usual = ([...steps]..sort())[steps.length ~/ 2];
    expect(usual, greaterThan(0), reason: "The sky lights the floor");
    expect(
      steps.reduce(max),
      lessThan(usual * 2),
      reason: "No picture should bring the light of all others: $steps",
    );
  });

  testWidgets("the last solid that throws light takes it along", (
    tester,
  ) async {
    final room = Space(
      "room",
      camera: const Shot.at(320, 180, height: 360, tilt: 20),
      light: const Light(sun: 0, power: .3),
    );
    const pane = Color(0x60606060);
    List<Actor> cast({required bool hasBox}) => [
      room,
      Solid(
        "pane",
        const Spot(320, 180),
        (read) => const Shape.box(640, 360, 4, surface: Surface(pane)),
        space: room,
      ),
      if (hasBox)
        Solid(
          "box",
          const Spot(320, 180, z: 60),
          (read) => const Shape.box(
            300,
            200,
            60,
            surface: Surface(Color(0xffff2000), glow: 6),
          ),
          space: room,
        ),
    ];
    final alone = Stage(tester, cast(hasBox: false));
    await alone.show();
    final left = Stage(tester, cast(hasBox: true));
    await left.show();
    final box = left.signals.read(Cast.onStage).actors.last;
    final lit = left.at(100, 180);
    left.signals.set(box.presence, 0.0);
    await left.settle();
    for (var frame = 0; frame < 48; frame++) {
      await left.step();
    }
    expect(
      lit,
      isNot(looksLike(alone.at(100, 180), within: 6)),
      reason: "The glowing box should light the pane beside it",
    );
    for (final x in [100.0, 320.0, 540.0]) {
      expect(
        left.at(x, 180),
        looksLike(alone.at(x, 180), within: 2),
        reason: "Once the box has left, the pane should be as if alone, at $x",
      );
    }
  });

  testWidgets("light passes what can be seen through", (tester) async {
    Future<double> litUnder(Color pane) async {
      final room = Space(
        "room",
        camera: const Shot.at(320, 180, height: 380, tilt: 35),
        light: const Light(sun: 0),
      );
      final floor = Solid(
        "floor",
        const Spot(320, 180),
        (read) =>
            const Shape.sheet(620, 340, surface: Surface(Color(0xffb0b0b0))),
        space: room,
      );
      final cover = Solid(
        "cover",
        const Spot(320, 120, z: 40),
        (read) => Shape.box(500, 160, 4, surface: Surface(pane)),
        space: room,
      );
      final stage = Stage(tester, [room, floor, cover]);
      await stage.show();
      await stage.settle();
      return stage.at(320, 215).computeLuminance();
    }

    final behindWood = await litUnder(const Color(0xff202020));
    final behindGlass = await litUnder(const Color(0x08202020));
    expect(
      behindGlass,
      greaterThan(behindWood * 1.05),
      reason:
          "A dark board should keep light from the floor beside it, and "
          "clear glass should not",
    );
  });

  testWidgets("a box is lit the same wherever it came from", (tester) async {
    const there = Spot(320, 180, z: 10);
    Future<List<Color>> seen({required Spot from}) async {
      final room = Space(
        "room",
        camera: const Shot.at(320, 180, height: 300, tilt: 50),
        light: const Light(turn: -90, tilt: 50, sun: .6),
      );
      final floor = Solid(
        "floor",
        const Spot(320, 180),
        (read) =>
            const Shape.sheet(640, 360, surface: Surface(Color(0xffe8d8c0))),
        space: room,
      );
      final box = Solid(
        "box",
        from,
        (read) => const Shape.box(220, 80, 50, surface: blue),
        space: room,
      );
      final stage = Stage(tester, [room, floor, box]);
      await stage.show();
      await stage.settle();
      stage.signals.set(box.place, there);
      await stage.settle();
      return [
        for (var y = 10.0; y < 360; y += 10)
          for (var x = 10.0; x < 640; x += 10) stage.at(x, y),
      ];
    }

    final opened = await seen(from: there);
    final arrived = await seen(from: const Spot(520, 60, z: 160));
    for (final (index, color) in opened.indexed) {
      expect(
        arrived[index],
        looksLike(color, within: 4),
        reason: "Only where the box is now should count, at dot $index",
      );
    }
  });
}
