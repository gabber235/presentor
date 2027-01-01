import "dart:typed_data";
import "dart:ui" as ui;

import "package:flutter/rendering.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/presentor_3d.dart";
import "package:presentor_3d/src/render/space_view.dart";
import "package:presentor_test/presentor_test.dart" hide Shape;

import "room.dart";
import "support.dart";

class _Nearer extends Slide {
  static final _room = Space("room", loads: _reads);

  static Future<void>? _reading;
  static Future<void> _reads() => _reading ??= Future.delayed(1.ms);

  static final _box = Solid(
    "box",
    const Spot(960, 540),
    (read) =>
        const Shape.box(500, 500, 60, surface: Surface(Color(0xff2f6fb0))),
    space: _room,
    page: (context) => const Center(child: Text("A page")),
  );

  @override
  String get id => "nearer";

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("far", (ref) => [_room.fadeIn(), _box.fadeIn()]);
    yield ref.stage(
      "near",
      (ref) => [_room.look(const Shot.at(960, 540, height: 300), 1.seconds)],
    );
    yield ref.stage(
      "halfway",
      (ref) => [_room.look(const Shot.at(960, 540, height: 450), 1.seconds)],
    );
  }
}

class _Lost extends Slide {
  static final _room = Space(
    "room",
    loads: () async => throw StateError("The map is gone."),
  );

  static final _box = Solid(
    "box",
    const Spot(960, 540),
    (read) =>
        const Shape.box(500, 500, 60, surface: Surface(Color(0xff2f6fb0))),
    space: _room,
  );

  @override
  String get id => "lost";

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("lost", (ref) => [_room.fadeIn(), _box.fadeIn()]);
  }
}

void main() {
  final deck = Deck(title: "Talk", slides: [_Nearer()]);
  final key = GlobalKey();

  Future<RenderObject> show(WidgetTester tester, int stage) async {
    tester.view
      ..physicalSize = deck.canvasSize * .5
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: deck.still(
          0,
          stage: stage,
          brightness: Brightness.light,
          fit: true,
        ),
      ),
    );
    await tester.pump(5.seconds);
    return key.currentContext!.findRenderObject()!;
  }

  testWidgets("the page of the next still does not wait for all light", (
    tester,
  ) async {
    final settling = Stopwatch()..start();
    await tester.waitUntilReady(await show(tester, 1));
    settling.stop();
    final space = RenderSpace.of(await show(tester, 0))!;
    expect(
      space.scene!.isReady,
      isFalse,
      reason: "Seen from further away the page is drawn anew",
    );
    final waiting = Stopwatch()..start();
    while (!space.scene!.isReady && waiting.elapsed < settling.elapsed * 2) {
      await tester.runAsync(() => Future<void>.delayed(1.ms));
      await tester.pump();
    }
    expect(
      waiting.elapsed,
      lessThan(settling.elapsed * .5),
      reason:
          "Light that settles should not queue up before a page: "
          "it took ${settling.elapsed} to settle",
    );
  }, timeout: roomTime);

  testWidgets("the next test in a file gets the engine too", (tester) async {
    await tester.waitUntilReady(await show(tester, 0));
  }, timeout: roomTime);

  testWidgets("a still is the same whatever was drawn before it", (
    tester,
  ) async {
    Light sun(double turn) => Light(turn: turn, tilt: 40, sun: 2);
    List<Actor> cast(Light light) {
      final space = Space("space", light: light);
      return [
        space,
        for (final (name, x, color) in [
          ("red", 240.0, const Color(0xffc02010)),
          ("white", 400.0, const Color(0xffe0e0e0)),
        ])
          Solid(
            name,
            Spot(x, 180),
            (read) => Shape.box(80, 160, 100, surface: Surface(color)),
            space: space,
          ),
      ];
    }

    final alone = Stage(tester, cast(sun(30)));
    await alone.show();
    final after = Stage(tester, cast(sun(120)));
    await after.start();
    await after.warm();
    for (var frame = 0; frame < 5; frame++) {
      await after.step();
    }
    final space = after.signals.read(Cast.onStage).actors.first as Space;
    after.signals.set(space.light, sun(30));
    await after.settle();
    final (:most, :count) = after.dots.gapTo(alone.dots);
    expect(
      most,
      0,
      reason: "$count dots still show the light of the pictures before",
    );
  }, timeout: roomTime);

  testWidgets("a still stays as it is once it is ready", (tester) async {
    final shown = await show(tester, 0);
    await tester.waitUntilReady(shown);
    final space = RenderSpace.of(shown)!;
    var more = 0;
    space.onDrawn = () => more++;
    for (var frame = 0; frame < 5; frame++) {
      space.markNeedsPaint();
      await tester.runAsync(() async {
        await tester.pump();
        await Future<void>.delayed(50.ms);
      });
    }
    expect(
      more,
      0,
      reason: "Each picture more would take the light a little further",
    );
    expect(
      tester.binding.hasScheduledFrame,
      isFalse,
      reason: "A still that is ready should ask for no more frames",
    );
  }, timeout: roomTime);

  testWidgets("a page is as fine in a still whatever was drawn before it", (
    tester,
  ) async {
    Future<Uint8List> dotsOf(int stage) async {
      await tester.waitUntilReady(await show(tester, stage));
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final dots = await tester.runAsync(() async {
        final image = await boundary.toImage();
        final dots = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        image.dispose();
        return dots;
      });
      return dots!.buffer.asUint8List();
    }

    final alone = await dotsOf(2);
    await tester.pumpWidget(const SizedBox());
    await dotsOf(1);
    final (:most, :count) = (await dotsOf(2)).gapTo(alone);
    expect(
      most,
      0,
      reason: "$count dots still show the finer page of the close up",
    );
  }, timeout: roomTime);

  testWidgets("a still says what a space could not load", (tester) async {
    await tester.pumpWidget(
      Deck(
        title: "Talk",
        slides: [_Lost()],
      ).still(0, brightness: Brightness.light, fit: true),
    );
    await expectLater(
      tester.waitUntilReady(
        tester.renderObject(find.byType(World)),
        limit: 20.seconds,
      ),
      throwsA(
        isA<NotReady>().having((it) => "$it", "text", contains("map is gone")),
      ),
      reason: "Nobody should wait for what does not come",
    );
  });
}

extension on List<int> {
  /// How far the most different of two pictures is apart, and how many differ.
  ({int most, int count}) gapTo(List<int> other) {
    var most = 0;
    var count = 0;
    for (final (at, value) in indexed) {
      final gap = (value - other[at]).abs();
      if (gap > 0) count++;
      if (gap > most) most = gap;
    }
    return (most: most, count: count);
  }
}
