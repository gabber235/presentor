import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/presentor_3d.dart";

import "room.dart";
import "support.dart";

void main() {
  testWidgets("a lamp lights what is near it and not what is behind a wall", (
    tester,
  ) async {
    const night = Light(power: .02, sun: 0);
    final dark = Stage(tester, room("dark", night));
    await dark.show();
    final lit = Stage(
      tester,
      room(
        "lit",
        night,
        things: const [Shape.lamp(strength: 1.5, radius: 3, reach: 600)],
      ),
    );
    await lit.show();
    expect(
      lit.at(320, 180).light,
      greaterThan(dark.at(320, 180).light * 3),
      reason: "The lamp should light the back wall",
    );
    for (var x = 140.0; x < 500; x++) {
      expect(
        (lit.at(x, 150).g - lit.at(x + 1, 150).g).abs(),
        lessThan(4 / 255),
        reason: "The wall should not throw a shadow on itself, at $x",
      );
    }
  }, timeout: roomTime);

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
        return const Shape.box(640, 360, 4, surface: chalk);
      }, space: space),
      Solid(
        "kite",
        const Spot(100, 180),
        (read) => const Shape.box(80, 80, 10, surface: Surface(brick)),
        space: space,
        follows: Signal.derived(
          (signals) => Spot(100 + 400 * signals.read(seconds), 180, z: 60),
          initialValue: const Spot(100, 180, z: 60),
        ),
      ),
    ]);
    await stage.show();
    final day = stage.at(320, 60).light;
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
      stage.at(320, 60).light,
      lessThan(day * .4),
      reason: "The light should have followed its signal into the evening",
    );
  }, timeout: roomTime);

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
        (read) => const Shape.box(640, 360, 4, surface: chalk),
        space: space,
      ),
      Solid(
        "pane",
        const Spot(320, 180, z: 40),
        (read) => const Shape.box(300, 200, 1, surface: Surface(clear)),
        page: (context) => const Align(
          alignment: Alignment.centerLeft,
          child: SizedBox(
            width: 150,
            height: 200,
            child: ColoredBox(color: brick),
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
  }, timeout: roomTime);
}
