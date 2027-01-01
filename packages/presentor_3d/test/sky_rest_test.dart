import "dart:math";

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/presentor_3d.dart";
import "package:scene3d/src/render/irradiance_field.dart" show LightTuning;

import "room.dart";
import "support.dart";

/// How many pictures the light goes on for here, which is enough to settle.
const _settles = 32;

void main() {
  const places = [220.0, 320.0, 385.0];

  List<double> lightOf(Stage stage) => [
    for (final x in places) stage.at(x, 200).light,
  ];

  Light under(double bright) {
    final color = Color.from(
      alpha: 1,
      red: bright,
      green: bright,
      blue: bright,
    );
    return Light(
      sun: 0,
      sky: Sky(zenith: color, horizon: color, ground: color),
    );
  }

  /// A white wall on a white floor, each lit by the sky and by the other.
  (Space, Stage) place(WidgetTester tester, String name, Light light) {
    final space = Space(
      name,
      camera: const Shot.at(320, 180, height: 380, tilt: 35),
      light: light,
    );
    return (
      space,
      Stage(tester, [
        space,
        for (final (part, spot, shape) in const [
          ("floor", Spot(320, 180), Shape.box(640, 360, 4, surface: chalk)),
          ("wall", Spot(420, 180), Shape.box(20, 240, 160, surface: chalk)),
        ])
          Solid("$name $part", spot, (read) => shape, space: space),
      ], use: DrawnFor.film),
    );
  }

  for (final (how, steps) in [("at once", 1), ("bit by bit", 20)]) {
    testWidgets("light at rest follows a sky that gets dark $how", (
      tester,
    ) async {
      final (_, dark) = place(tester, "dark", under(0));
      await dark.show();
      final restsAfter = LightTuning.restsAfter;
      addTearDown(() => LightTuning.restsAfter = restsAfter);
      LightTuning.restsAfter = _settles;
      final wanted = lightOf(dark);

      final (space, stage) = place(tester, "sky", under(.9));
      await stage.show();
      Future<void> run(int pictures) async {
        for (var picture = 0; picture < pictures; picture++) {
          stage.space.markNeedsPaint();
          await stage.step();
        }
      }

      await run(_settles + 2);
      expect(
        lightOf(stage).reduce(min),
        greaterThan(wanted.reduce(max) + .2),
        reason: "The sky lights the floor first",
      );
      expect(
        stage.space.scene!.isLightAtRest,
        isTrue,
        reason: "Setup: the sky changes only once the light has come to rest",
      );
      for (var step = 1; step <= steps; step++) {
        stage.signals.set(space.light, under(.9 * (1 - step / steps)));
        await run(1);
      }
      await run(_settles + 2);
      expect(lightOf(stage), [
        for (final light in wanted) closeTo(light, .01),
      ], reason: "No light of a sky that is gone should stay");
    }, timeout: roomTime);
  }
}
