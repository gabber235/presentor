import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/presentor_3d.dart";
import "package:presentor_3d/src/render/engine.dart";
import "package:presentor_3d/src/render/space_view.dart";

const _blue = Surface(Color(0xff2f6fb0));

class _Shows extends Slide {
  _Shows({double depth = 0})
    : _box = Solid(
        "box",
        const Spot(960, 540),
        (read) => Shape.box(600, 400, depth, surface: _blue),
        space: _room,
      );

  static final _room = Space("room");
  final Solid _box;

  @override
  String get id => "shows";

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("shows", (ref) => [_room.fadeIn(), _box.fadeIn()]);
  }
}

void main() {
  /// Shows [slide] as a list of talks does, and gives its space.
  Future<RenderSpace> glanceAt(
    WidgetTester tester,
    Slide slide, {
    DrawnFor use = DrawnFor.glance,
  }) async {
    final deck = Deck(title: "Talk", slides: [slide]);
    await tester.pumpWidget(
      MaterialApp(
        home: DrawingFor(
          use,
          child: Builder(builder: (context) => deck.buildSlide(context, 0)),
        ),
      ),
    );
    for (var frame = 0; frame < 5; frame++) {
      await tester.runAsync(() => Future<void>.delayed(50.ms));
      await tester.pump(1.seconds);
    }
    return RenderSpace.of(tester.renderObject(find.byType(DrawingFor)))!;
  }

  testWidgets("a list of talks does not start the engine for solids", (
    tester,
  ) async {
    final space = await glanceAt(tester, _Shows(depth: 80));
    expect(space.isReady, isTrue, reason: "A list should not wait for it");
    expect(space.error, isNotNull, reason: "Its picture lacks the box");
    expect(space.scene, isNull, reason: "Nothing should go to the card");
    expect(Engine.loaded, isNull, reason: "Nobody opened the talk");

    await glanceAt(tester, _Shows(depth: 80), use: DrawnFor.still);
    expect(
      Engine.loaded ?? tester.takeException(),
      isNotNull,
      reason: "An open talk should start the engine, or say it cannot",
    );
  });

  testWidgets("a list of talks shows solids that lie flat on the slide", (
    tester,
  ) async {
    final space = await glanceAt(tester, _Shows());
    expect(space.isReady, isTrue, reason: "They are ordinary drawings");
    expect(space.error, isNull, reason: "Nothing is missing");
    expect(space.scene, isNull, reason: "Drawings need no card");
  });
}
