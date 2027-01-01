import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/presentor_3d.dart";

import "room.dart";
import "support.dart";

void main() {
  testWidgets("a roof is seen from below", (tester) async {
    final stage = Stage(tester, room("roof", const Light(sun: 0)));
    await stage.show();
    expect(
      stage.at(320, 25).light,
      lessThan(.9),
      reason: "The underside of the roof should hide the white slide",
    );
  }, timeout: roomTime);

  testWidgets("a mirror in a room shows what stands around it", (tester) async {
    Future<Color> mirrored(Color wall) async {
      final stage = Stage(
        tester,
        room(
          "mirror",
          const Light(sun: 0, power: 2),
          things: [
            Shape.box(
              6,
              300,
              180,
              surface: Surface(wall, rough: 1),
            ).at(const Spot(-185, 0)),
            ball,
          ],
        ),
      );
      await stage.show();
      expect(
        stage.at(320, 180).light,
        greaterThan(.3),
        reason: "The open side should mirror as the sky, not as a hole",
      );
      return stage.at(281, 168);
    }

    final red = await mirrored(brick);
    final pale = await mirrored(chalk.color);
    expect(
      red.r / red.g,
      greaterThan(pale.r / pale.g * 1.3),
      reason: "The red wall should show in the ball",
    );
  }, timeout: roomTime);

  testWidgets("a still shows nothing of what the mirrors showed before", (
    tester,
  ) async {
    List<Actor> cast(Light light) =>
        room("again", light, things: [ball.at(const Spot(0, 40))]);
    const day = Light(turn: 30, tilt: 30, sun: 2);
    final alone = Stage(tester, cast(day));
    await alone.show();
    final after = Stage(tester, cast(const Light(sun: 0, power: .5)));
    await after.start();
    await after.warm();
    for (var frame = 0; frame < 4; frame++) {
      await after.step();
    }
    final space = after.signals.read(Cast.onStage).actors.first as Space;
    after.signals.set(space.light, day);
    await after.settle();
    expect(
      after.dots,
      orderedEquals(alone.dots),
      reason: "The room should mirror itself anew for every still",
    );
  }, timeout: roomTime);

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
        (read) => const Shape.box(80, 80, 60, surface: chalk),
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
  }, timeout: roomTime);
}
