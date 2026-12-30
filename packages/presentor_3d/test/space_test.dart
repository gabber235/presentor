import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart" hide Switch;
import "package:presentor/presentor.dart";
import "package:presentor_3d/presentor_3d.dart";
import "package:vector_math/vector_math.dart" show Vector3;

import "support.dart";

const blue = Surface(Color(0xff2f6fb0));

void main() {
  testWidgets(
    "a flat solid is its drawing, and looks the same with depth under page light",
    (tester) async {
      final room = Space("room");
      final box = Solid(
        "box",
        const Spot(320, 180, depth: 0),
        (read) => const Shape.box(200, 120, 40, corner: 12, surface: blue),
        space: room,
      );
      final stage = Stage(tester, [room, box]);
      await stage.show();
      expect(stage.space.isFlat, isTrue, reason: "Nothing has left the page");
      expect(
        stage.at(320, 180),
        looksLike(blue.color),
        reason: "The drawing has the colour of the surface",
      );
      expect(
        stage.at(210, 180),
        looksLike(Colors.white),
        reason: "Beside it the slide shows",
      );
      await stage.keep("flat");

      stage.signals.set(box.place, const Spot(320, 180, depth: .01));
      await stage.settle();
      await stage.keep("just_up");
      expect(stage.space.isFlat, isFalse, reason: "It has left the page");
      expect(
        stage.at(320, 180),
        looksLike(blue.color),
        reason: "Its colour must not jump when it gets depth",
      );
      expect(
        stage.at(210, 180),
        looksLike(Colors.white),
        reason: "Beside it the slide still shows",
      );
      expect(
        stage.at(228, 180),
        looksLike(blue.color),
        reason: "Its edge must not jump",
      );
    },
  );

  testWidgets("a solid that says the same shape again keeps the one it had", (
    tester,
  ) async {
    final wide = Signal.constant(200.0, debugLabel: "how wide");
    final room = Space("room");
    var asked = 0;
    final box = Solid("box", const Spot(320, 180), (read) {
      asked++;
      return Shape.box(read(wide), 120, 40, surface: blue);
    }, space: room);
    final stage = Stage(tester, [room, box]);
    await stage.show();
    final first = stage.space.stanceOf(box)!.shape;
    asked = 0;

    stage.signals.set(box.place, const Spot(340, 180));
    await stage.settle();
    expect(
      identical(stage.space.stanceOf(box)!.shape, first),
      isTrue,
      reason: "What was worked out from the shape should serve again",
    );
    expect(
      asked,
      0,
      reason: "Nothing it reads has changed, so it should not be made anew",
    );

    stage.signals.set(wide, 240.0);
    await stage.settle();
    expect(
      stage.space.stanceOf(box)!.shape,
      const Shape.box(240, 120, 40, surface: blue),
      reason: "A shape that says something else should come",
    );
  });

  testWidgets(
    "a click finds the solid and the button on its page while it is turned",
    (tester) async {
      final room = Space(
        "room",
        camera: const Shot.at(320, 180, height: 420, tilt: 50, turn: 15),
        light: const Light(),
      );
      final taps = Signal.constant(0);
      final presses = Signal.constant(0);
      final port = Solid(
        "port",
        const Spot(60, 30, z: 40),
        (read) =>
            const Shape.box(40, 30, 12, surface: Surface(Color(0xffe0a030))),
        onTap: (ref) => ref.updateSignal(taps, (taps) => taps + 1),
      );
      final box = Solid(
        "box",
        const Spot(320, 180, turn: 20),
        (read) =>
            const Shape.box(240, 140, 40, corner: 12, edge: 3, surface: blue),
        space: room,
        parts: [port],
        page: (context) => Material(
          color: const Color(0xfff4ead2),
          child: Align(
            alignment: Alignment.topLeft,
            child: ConsumerBuilder(
              builder: (context, ref) => GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () =>
                    ref.updateSignal(presses, (presses) => presses + 1),
                child: const SizedBox(
                  width: 60,
                  height: 50,
                  child: ColoredBox(color: Color(0xffc03030)),
                ),
              ),
            ),
          ),
        ),
      );
      final label = BoxActor(
        "label",
        box.point(-100, -50, 40, pivot: Alignment.bottomCenter),
        (context) => const ColoredBox(
          color: Color(0xff20a040),
          child: SizedBox(width: 14, height: 14),
        ),
        order: 1,
      );
      final stage = Stage(tester, [room, box, port, label]);
      await stage.show();
      await stage.settle();
      await stage.keep("turned");

      Offset on(Solid solid, double x, double y, double z) =>
          stage.space.project(solid, Vector3(x, y, z))!.at;
      expect(
        stage.at(on(box, -80, -40, 40).dx + 16, on(box, -80, -40, 40).dy + 8).r,
        greaterThan(.5),
        reason: "The page should be on the top of the box",
      );
      await tester.tapAt(on(port, 0, 0, 12));
      await tester.pump();
      expect(
        stage.signals.read(taps),
        1,
        reason: "A click on the turned port should reach it",
      );
      expect(
        stage.signals.read(presses),
        0,
        reason: "The port is not the page",
      );
      await tester.tapAt(on(box, -75, -35, 40));
      await tester.pump();
      expect(
        stage.signals.read(presses),
        1,
        reason: "A click on the turned page should reach its button",
      );
      expect(
        tester.getTopLeft(
          find.byWidgetPredicate(
            (it) => it is ColoredBox && it.color == const Color(0xff20a040),
          ),
        ),
        offsetMoreOrLessEquals(
          on(box, -100, -50, 40) - const Offset(7, 14),
          epsilon: .01,
        ),
        reason: "The label should stand at its point",
      );
    },
  );
}
