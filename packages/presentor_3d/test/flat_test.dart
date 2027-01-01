import "dart:async";

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart" hide Switch;
import "package:presentor/presentor.dart";
import "package:presentor_3d/presentor_3d.dart";

import "support.dart";

const _dusk = Color(0xff203050);
const _dawn = Color(0xffe0a080);

void main() {
  testWidgets("a flat space waits for what is around its solids", (
    tester,
  ) async {
    final loaded = Completer<void>();
    final sky = Signal.constant(_dusk, debugLabel: "sky");
    final sign = Signal.constant(_dawn, debugLabel: "sign");
    final space = Space(
      "window",
      loads: () => loaded.future,
      behind: (read) {
        final color = read(sky);
        return (canvas, view) => canvas.drawPaint(Paint()..color = color);
      },
      front: (read) {
        final color = read(sign);
        return (canvas, view) => canvas.drawRect(
          const Rect.fromLTWH(300, 160, 40, 40),
          Paint()..color = color,
        );
      },
    );
    final stage = Stage(tester, [space]);
    await stage.start();
    for (var frame = 0; frame < 10; frame++) {
      await stage.step();
    }
    expect(
      stage.space.isReady,
      isFalse,
      reason: "A still of it now would have no sky",
    );

    loaded.complete();
    await stage.settle();
    expect(stage.at(20, 20), looksLike(_dusk), reason: "The sky is there");
    expect(stage.at(320, 180), looksLike(_dawn), reason: "The sign is there");

    stage.signals
      ..set(sky, _dawn)
      ..set(sign, _dusk);
    await stage.settle();
    expect(stage.at(20, 20), looksLike(_dawn), reason: "It is another sky now");
    expect(stage.at(320, 180), looksLike(_dusk), reason: "The sign changed");
  });

  testWidgets("a flat space with only solids is ready at once", (tester) async {
    final space = Space("page", loads: () => Completer<void>().future);
    final box = Solid(
      "box",
      const Spot(320, 180),
      (_) => const Shape.box(80, 80, 0, surface: Surface(_dusk)),
      space: space,
    );
    final stage = Stage(tester, [space, box]);
    await stage.start();
    expect(
      stage.space.isReady,
      isTrue,
      reason: "Its solids are plain drawings that wait for nothing",
    );
  });

  testWidgets("a page follows the theme and the knobs it reads", (
    tester,
  ) async {
    final space = Space("desk");
    final size = Knob.number("size", 1);
    final sheet = Solid(
      "sheet",
      const Spot(320, 180),
      (_) => const Shape.box(200, 80, 0, surface: Surface(_dusk)),
      space: space,
      page: (context) => ConsumerBuilder(
        builder: (context, ref) =>
            Text("${Theme.of(context).brightness.name} ${ref.watch(size)}"),
      ),
    );
    final stage = Stage(tester, [space, sheet]);
    await stage.start();
    expect(find.text("light 1.0"), findsOne, reason: "It is as it was made");
    stage.signals.set(size, 2.0);
    await tester.pump();
    expect(find.text("light 2.0"), findsOne, reason: "Studio changed the knob");
    stage.brightness = Brightness.dark;
    await stage.start();
    expect(find.text("dark 2.0"), findsOne, reason: "The theme is another one");
  });

  testWidgets("a page stays when its slide is built again for something else", (
    tester,
  ) async {
    final space = Space("desk");
    final word = Signal.constant("one", debugLabel: "word");
    var worked = 0;
    final sheet = Solid(
      "sheet",
      const Spot(320, 180),
      (_) {
        worked++;
        return const Shape.box(200, 80, 0, surface: Surface(_dusk));
      },
      space: space,
      page: (context) =>
          ConsumerBuilder(builder: (context, ref) => Text(ref.watch(word))),
    );
    final stage = Stage(tester, [space, sheet]);
    await stage.start();
    final before = worked;
    await stage.start();
    expect(
      worked,
      before,
      reason: "The shape did not change, so nobody has to work it out again",
    );

    stage.signals.set(word, "two");
    await tester.pump();
    expect(
      find.text("two"),
      findsOne,
      reason: "The page follows what it reads",
    );
  });
}
