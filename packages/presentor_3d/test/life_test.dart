import "dart:math";
import "dart:ui" as ui;

import "package:flutter/foundation.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart" hide Switch;
import "package:presentor/presentor.dart";
import "package:presentor_3d/presentor_3d.dart";

import "models.dart";
import "support.dart";

const blue = Surface(Color(0xff2f6fb0));

class _Empty extends Slide {
  const _Empty();

  @override
  String get id => "empty";

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("empty", (ref) sync* {});
  }
}

/// A show during which the graphics card fails while it gets ready, for as
/// long as it [isBroken].
class _Show extends Presentor {
  _Show({required this.isBroken})
    : super(signals: Signals(), slides: const [_Empty()]);

  bool isBroken;

  @override
  ValueListenable<bool> get awake =>
      isBroken ? throw StateError("The card is lost.") : super.awake;
}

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

  testWidgets("a card that fails to get ready says so, and may try again", (
    tester,
  ) async {
    final room = Space("room");
    final box = Solid(
      "box",
      const Spot(320, 120, z: 20),
      (read) => const Shape.box(200, 100, 40, surface: blue),
      space: room,
    );
    final show = _Show(isBroken: true);
    addTearDown(show.dispose);
    final stage = Stage(tester, [room, box], use: DrawnFor.audience);
    await stage.start();
    stage.space.presentor = show;
    await stage.settle();
    expect(
      tester.takeException(),
      isStateError,
      reason: "The console says what went wrong",
    );
    expect(stage.space.error, isStateError, reason: "Nobody should wait on");
    expect(stage.space.isWarm, isFalse, reason: "The card is not ready");

    show.isBroken = false;
    await tester.tapAt(const Offset(320, 280));
    await stage.settle();
    expect(stage.space.error, isNull, reason: "The card is back");
    expect(
      stage.at(320, 120),
      looksLike(blue.color, within: 6),
      reason: "The box shows after all",
    );
  });

  testWidgets("a space that goes away while the card gets ready says nothing", (
    tester,
  ) async {
    final room = Space("room", light: const Light());
    final box = Solid(
      "box",
      const Spot(320, 120, z: 20),
      (read) => const Shape.box(200, 100, 40, surface: blue),
      space: room,
    );
    final show = _Show(isBroken: false);
    addTearDown(show.dispose);
    final stage = Stage(tester, [room, box], use: DrawnFor.audience);
    await stage.start();
    final space = stage.space..presentor = show;
    await tester.runAsync(() async {
      while (space.scene == null) {
        await Future<void>.delayed(1.ms);
      }
      await tester.pump(16.ms);
    });
    expect(space.isWarm, isFalse, reason: "It has to be on its way still");
    await tester.runAsync(() async {
      await tester.pumpWidget(const SizedBox());
      await Future<void>.delayed(500.ms);
    });
    await tester.pump();
    expect(tester.takeException(), isNull, reason: "Nobody misses it");
    expect(space.holdsNothing, isTrue, reason: "It left with its slide");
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

  testWidgets("old pictures are let go while the solids move and after", (
    tester,
  ) async {
    var held = 0;
    var most = 0;
    var made = 0;
    ui.Image.onCreate = (_) {
      made++;
      most = max(most, ++held);
    };
    ui.Image.onDispose = (_) => held--;
    addTearDown(() => ui.Image.onCreate = ui.Image.onDispose = null);

    final room = Space("room");
    final box = Solid(
      "box",
      const Spot(320, 180, z: 20),
      (read) => const Shape.box(200, 120, 40, surface: blue),
      space: room,
    );
    final label = BoxActor(
      "label",
      box.point(0, 0, 40),
      (context) => const ColoredBox(
        color: Colors.white,
        child: SizedBox(width: 20, height: 20),
      ),
      order: 1,
    );
    final stage = Stage(tester, [room, box, label]);
    await stage.show();
    Future<void> move(int frames) async {
      for (var frame = 1; frame <= frames; frame++) {
        stage.signals.set(box.place, Spot(320 + frame * .5, 180, z: 20));
        await stage.step();
      }
    }

    await move(12);
    tester.view
      ..devicePixelRatio = 2
      ..physicalSize = Stage.size * 2;
    await move(12);
    expect(made, greaterThan(40), reason: "Every frame has a new picture");
    expect(
      most,
      lessThan(12),
      reason: "Only what Flutter may still draw should be kept",
    );
    await tester.pumpWidget(const SizedBox());
    expect(held, 0, reason: "Nothing should be left once the space has gone");
  });

  testWidgets("the light lets go of its textures with the space", (
    tester,
  ) async {
    final room = Space("room", light: const Light());
    final box = Solid(
      "box",
      const Spot(320, 180, z: 20),
      (read) => const Shape.box(200, 120, 40, surface: blue),
      space: room,
    );
    final stage = Stage(tester, [room, box]);
    await stage.start();
    await stage.warm();
    await stage.step();
    final scene = stage.space.scene!;
    final first = scene.lightTextures;
    expect(first, greaterThan(0), reason: "The light is traced in textures");
    for (var frame = 1; frame <= 6; frame++) {
      stage.signals.set(box.place, Spot(320 + frame * 2, 180, z: 20));
      await stage.step();
    }
    expect(
      scene.lightTextures,
      lessThanOrEqualTo(first + 3),
      reason: "What moves takes turns in three textures",
    );
    await tester.pumpWidget(const SizedBox());
    expect(scene.lightTextures, 0, reason: "They should go with the space");
  });
}
