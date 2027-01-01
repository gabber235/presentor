import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor_3d/presentor_3d.dart";

import "room.dart";
import "support.dart";

void main() {
  testWidgets("the light of the sky stays out of a room", (tester) async {
    const sky = Light(sun: 0);
    final shut = Stage(tester, room("room", sky));
    await shut.show();
    final open = Stage(tester, [
      for (final actor in room("field", sky))
        if (actor.name != "field 2") actor,
    ]);
    await open.show();
    // The back wall, close under where the roof is.
    expect(
      shut.at(320, 130).light,
      lessThan(open.at(320, 130).light * .75),
      reason: "Under a roof the back wall should get less of the sky",
    );
  }, timeout: roomTime);

  testWidgets("a mirror shows a wall as dark as the roof makes it", (
    tester,
  ) async {
    const dim = Light(sun: 0, power: .5);
    final shut = Stage(tester, room("shut", dim, things: [ball]));
    await shut.show();
    final open = Stage(tester, [
      for (final actor in room("open", dim, things: [ball]))
        if (actor.name != "open 2") actor,
    ]);
    await open.show();
    expect(
      shut.at(355, 172).light,
      lessThan(open.at(355, 172).light * .9),
      reason: "The wall in the ball should get less of the sky too",
    );
  }, timeout: roomTime);

  testWidgets("what is drawn in front covers the solids", (tester) async {
    final space = Space(
      "map",
      camera: const Shot.at(320, 180, height: 360, tilt: 1),
      light: const Light(),
      front: (read) => (canvas, view) {
        final at = view.project(200, 180, 4)!;
        canvas.drawRect(
          Rect.fromCenter(center: at, width: 60, height: 60),
          Paint()..color = brick,
        );
      },
    );
    final stage = Stage(tester, [
      space,
      Solid(
        "table",
        const Spot(320, 180),
        (read) => const Shape.box(640, 360, 4, surface: chalk),
        space: space,
      ),
    ]);
    await stage.show();
    expect(
      stage.at(200, 180).g,
      lessThan(stage.at(440, 180).g * .6),
      reason: "The mark should lie on the table",
    );
  }, timeout: roomTime);
}
