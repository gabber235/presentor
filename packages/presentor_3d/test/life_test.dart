import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart" hide Switch;
import "package:presentor_3d/presentor_3d.dart";

import "models.dart";
import "support.dart";

const blue = Surface(Color(0xff2f6fb0));

void main() {
  testWidgets("a model that does not load says so, and comes at a click", (
    tester,
  ) async {
    var isThere = false;
    tester.serve("models/square.glb", () => isThere ? squareModel() : null);
    final room = Space("room", light: const Light());
    final model = Solid(
      "model",
      const Spot(320, 120),
      (read) => const Shape.model("models/square.glb"),
      space: room,
    );
    final stage = Stage(tester, [room, model]);
    await stage.show();
    expect(
      tester.takeException(),
      isNotNull,
      reason: "The console says which file is missing",
    );
    expect(stage.space.error, isNotNull, reason: "It could not be loaded");
    expect(
      stage.at(14, 280).r,
      lessThan(.5),
      reason: "The slide says that something is missing",
    );

    isThere = true;
    await tester.tapAt(const Offset(320, 280));
    await stage.settle();
    expect(stage.space.error, isNull, reason: "The file is there now");
    final color = stage.at(320, 120);
    expect(color.r, greaterThan(.6), reason: "The model is orange");
    expect(color.b, lessThan(.3), reason: "The model is orange");
    expect(
      stage.at(14, 280),
      looksLike(Colors.white),
      reason: "The message is gone",
    );
  });

  testWidgets("a model fades with its presence and keeps its colour flat", (
    tester,
  ) async {
    tester.serve("models/square.glb", squareModel);
    final room = Space("room");
    final model = Solid(
      "model",
      const Spot(320, 180),
      (read) => const Shape.model("models/square.glb"),
      space: room,
    );
    final stage = Stage(tester, [room, model]);
    await stage.show();
    final whole = stage.at(320, 180);
    expect(
      whole.r,
      greaterThan(.95),
      reason: "Page light shows its own colour",
    );
    expect(whole.b, lessThan(.05), reason: "Page light shows its own colour");

    stage.signals.set(model.presence, .5);
    await stage.settle();
    expect(
      stage.at(320, 180).b,
      inInclusiveRange(.3, .75),
      reason: "Half there, it lets the slide through",
    );
  });

  testWidgets("two views of the same space do not disturb each other", (
    tester,
  ) async {
    final room = Space("room");
    final box = Solid(
      "box",
      const Spot(160, 180, z: 20),
      (read) => const Shape.box(100, 100, 30, surface: blue),
      space: room,
    );
    final views = [
      Stage(tester, [room, box]),
      Stage(tester, [room, box]),
    ];
    views[1].signals.set(box.place, const Spot(480, 180, z: 20));
    await Stage.showAll(tester, views);
    for (final (index, view) in views.indexed) {
      final (there, empty) = index == 0 ? (160.0, 480.0) : (480.0, 160.0);
      expect(
        view.at(there, 180),
        looksLike(blue.color, within: 4),
        reason: "View $index has the box where its own signals say",
      );
      expect(
        view.at(empty, 180),
        looksLike(Colors.white),
        reason: "View $index does not show that of the other",
      );
    }

    views[0].signals.set(box.place, const Spot(320, 180, z: 20));
    await views[0].settle();
    await views[1].settle();
    expect(
      views[1].at(480, 180),
      looksLike(blue.color, within: 4),
      reason: "A move in one view leaves the other as it was",
    );
  });

  testWidgets("a space that leaves lets go of what it held", (tester) async {
    final room = Space("room", light: const Light());
    final box = Solid(
      "box",
      const Spot(320, 180),
      (read) => const Shape.box(200, 120, 40, surface: blue),
      space: room,
      page: (context) => const ColoredBox(color: Colors.white),
    );
    final stage = Stage(tester, [room, box]);
    await stage.show();
    final space = stage.space;
    await tester.pumpWidget(const SizedBox());
    expect(space.attached, isFalse, reason: "The view is gone");
    expect(space.holdsNothing, isTrue, reason: "Its pictures went with it");
  });
}
