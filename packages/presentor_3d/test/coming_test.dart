import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/presentor_3d.dart";
import "package:presentor_3d/src/render/engine.dart";
import "package:presentor_3d/src/render/space_view.dart";

final _room = Space("room");

Solid _box(String name) => Solid(
  name,
  const Spot(320, 180, z: 20),
  (read) => const Shape.box(200, 120, 40, surface: Surface(Color(0xff2f6fb0))),
  space: _room,
);

/// One slide for each: two boxes around models that are not there.
final _solids = [
  _box("first"),
  for (final name in ["one", "two", "three"])
    Solid(
      name,
      const Spot(320, 180, z: 20),
      (read) => Shape.model("models/no_$name.glb"),
      space: _room,
    ),
  _box("last"),
];

class _Shows extends Slide {
  const _Shows(this.solid);

  final Solid solid;

  @override
  String get id => solid.name;

  @override
  bool get hasFooter => false;

  @override
  Turn turn(AnimationRef ref) => const Turn.cut();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage(
      "shows",
      (ref) => [
        ref.leaveOthers([_room, solid], duration: Duration.zero),
        [_room.fadeIn(duration: 0.ms), solid.fadeIn(duration: 0.ms)].all(),
      ],
    );
  }
}

void main() {
  testWidgets("what was to come goes when the talk jumps past it", (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(640, 360)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(Engine.load);
    await tester.pumpWidget(
      MaterialApp(
        home: Presentation(
          slides: [for (final solid in _solids) _Shows(solid)],
          positionMemory: PositionMemory.none,
        ),
      ),
    );
    final presentor = tester
        .widget<PresentationData>(find.byType(PresentationData).first)
        .presentor;
    RenderSpace? found() =>
        RenderSpace.of(tester.renderObject(find.byType(Presentation)));
    RenderSpace space() => found()!;

    /// Lets the space get ready what shows and, once it rests, what comes next.
    Future<void> rest() async {
      bool isDone() => (found()?.isWarm ?? false) || found()?.error != null;
      while (!isDone()) {
        await tester.runAsync(() => Future<void>.delayed(50.ms));
        await tester.pump(16.ms);
      }
      for (var round = 0; round < 12; round++) {
        await tester.runAsync(() => Future<void>.delayed(60.ms));
        await tester.pump(100.ms);
      }
    }

    final wrong = <String>[];
    final report = FlutterError.onError;
    FlutterError.onError = (details) => wrong.add("${details.exception}");
    addTearDown(() => FlutterError.onError = report);

    await rest();
    expect(space().isWarm, isTrue, reason: "The box should be there");
    expect(
      space().scene!.held,
      2,
      reason: "The box and the model that comes next should be held",
    );
    expect(
      space().error,
      isNull,
      reason: "A model that fails ahead should not spoil the slide before it",
    );

    presentor.jumpTo(const PresentationPosition(4));
    await rest();
    expect(
      space().scene!.held,
      1,
      reason: "Only the last box should be held, nothing that was skipped",
    );
    expect(space().error, isNull, reason: "No model shows here");

    for (final slide in [0, 4]) {
      presentor.jumpTo(PresentationPosition(slide));
      await tester.pump(16.ms);
    }
    presentor.nextStage();
    await tester.runAsync(() => Future<void>.delayed(500.ms));
    await tester.pump(1.seconds);
    expect(
      presentor.currentSlideIndex,
      _solids.length,
      reason: "The talk should be past its last slide",
    );
    expect(
      wrong,
      everyElement(contains("models/no_")),
      reason: "Nothing comes after the end of a talk",
    );

    presentor.jumpTo(const PresentationPosition(2));
    await rest();
    expect(space().error, isNotNull, reason: "Now the model is needed");
    FlutterError.onError = report;
    expect(
      wrong,
      unorderedEquals([
        for (final model in ["one", "two", "three"])
          contains("models/no_$model.glb"),
      ]),
      reason: "Each model that is not there is told of once, and nothing else",
    );
  });
}
