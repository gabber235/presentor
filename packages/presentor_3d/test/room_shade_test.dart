import "package:flutter_test/flutter_test.dart";
import "package:presentor_3d/presentor_3d.dart";

import "room.dart";
import "support.dart";

void main() {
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
        (read) => const Shape.box(1400, 900, 4, surface: chalk),
        space: space,
      ),
      Solid(
        "sign",
        const Spot(320, 180, z: 80),
        (read) => const Shape.box(80, 80, 6, surface: chalk),
        space: space,
      ),
    ]);
    await stage.show();
    expect(
      stage.at(245, 180).light,
      lessThan(stage.at(440, 180).light * .7),
      reason: "The shadow of the sign should lie beside it",
    );
  }, timeout: roomTime);

  testWidgets("light gets below a thing that hangs in a room", (tester) async {
    final stage = Stage(
      tester,
      room(
        "hangs",
        const Light(sun: 0),
        camera: Shot.from(const (317, 420, 70), to: const (317, 183, 10)),
        things: [
          const Shape.box(
            56,
            56,
            12,
            surface: chalk,
          ).at(const Spot(-3, 3, z: -62)),
        ],
      ),
    );
    await stage.show();
    expect(
      stage.at(320, 185).light,
      greaterThan(.01),
      reason: "What light is around the thing should get below it",
    );
  }, timeout: roomTime);

  testWidgets("the floor of a room is in the shade from close by too", (
    tester,
  ) async {
    Future<double> floor({required bool hasRoof}) async {
      final all = room(
        "close",
        const Light(turn: -60, tilt: 30, sun: .9),
        camera: Shot.from(const (320, 180, 185), to: const (320, 181, 155)),
        things: const [Shape.box(10, 10, 4, surface: chalk)],
      );
      final stage = Stage(tester, [
        for (final actor in all)
          if (hasRoof || actor.name != "close 2") actor,
      ]);
      await stage.show();
      return stage.at(120, 180).light;
    }

    expect(
      await floor(hasRoof: true),
      lessThan(await floor(hasRoof: false) * .4),
      reason: "The roof should keep the sun off the floor",
    );
  }, timeout: roomTime);
}
