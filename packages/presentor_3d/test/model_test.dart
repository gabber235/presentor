import "dart:async";
import "dart:typed_data";

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart" hide Switch;
import "package:presentor/presentor.dart";
import "package:presentor_3d/presentor_3d.dart";
import "package:presentor_3d/src/axes.dart";

import "models.dart";
import "support.dart";

const _blue = Surface(Color(0xff2f6fb0));
const _box = Shape.box(120, 120, 10, surface: _blue);
const _square = Shape.model("models/square.glb", scale: 60);
final _isOrange = predicate<Color>(
  (it) => it.r > .9 && it.b < .1,
  "is the orange of the model",
);

void main() {
  group("a solid that changes from a model into another shape", () {
    late Signal<Shape> shape;
    late Solid solid;
    late Stage stage;

    Future<void> show(WidgetTester tester) async {
      shape = Signal.constant(_square, debugLabel: "shape");
      final room = Space("room");
      solid = Solid(
        "thing",
        const Spot(320, 180),
        (read) => read(shape),
        space: room,
      );
      stage = Stage(tester, [room, solid]);
    }

    testWidgets("forgets what went wrong with the model", (tester) async {
      var isThere = false;
      tester.serve("models/square.glb", () => isThere ? squareModel() : null);
      await show(tester);
      await stage.show();
      expect(tester.takeException(), isNotNull, reason: "The file is missing");
      expect(stage.space.error, isNotNull, reason: "The file is missing");

      stage.signals.set(shape, _box);
      await stage.settle();
      expect(stage.space.error, isNull, reason: "A box needs no file");
      expect(
        stage.at(320, 180),
        looksLike(_blue.color, within: 4),
        reason: "The box is there",
      );
      stage.space.retry();
      await stage.settle();
      expect(
        tester.takeException(),
        isNull,
        reason: "There is nothing left to load again",
      );

      isThere = true;
      stage.signals.set(shape, _square);
      await stage.settle();
      expect(
        stage.at(320, 180),
        _isOrange,
        reason: "The model comes when it is asked for again",
      );
    });

    testWidgets("does not get the model that comes too late", (tester) async {
      final late = Completer<Uint8List>();
      tester.serve("models/square.glb", () => late.future);
      await show(tester);
      await stage.start();
      for (var frame = 0; frame < 20; frame++) {
        await stage.step();
      }
      expect(stage.space.isReady, isFalse, reason: "The model is on its way");

      stage.signals.set(shape, _box);
      await stage.settle();
      late.complete(squareModel());
      for (var frame = 0; frame < 5; frame++) {
        await stage.step();
      }
      await stage.settle();
      expect(
        stage.at(320, 180),
        looksLike(_blue.color, within: 4),
        reason: "The box is not covered by a model nobody asks for now",
      );
    });
  });

  testWidgets("a model in another shape stands where that puts it", (
    tester,
  ) async {
    tester.serve("models/square.glb", squareModel);
    final room = Space("room");
    final solid = Solid(
      "thing",
      const Spot(320, 180),
      (_) => Shape.group([
        _square.at(const Spot(-200, 0)),
        _box,
        _square.at(const Spot(200, 0, scale: .4)).tinted(Colors.black),
      ]),
      space: room,
    );
    final stage = Stage(tester, [room, solid]);
    await stage.show();
    expect(stage.at(120, 180), _isOrange, reason: "One stands on the left");
    expect(
      stage.at(320, 180),
      looksLike(_blue.color, within: 4),
      reason: "The box is in the middle",
    );
    expect(
      stage.at(520, 180),
      looksLike(Colors.black, within: 4),
      reason: "The one on the right is behind a black glass",
    );
    expect(
      stage.at(560, 180),
      looksLike(Colors.white),
      reason: "The one on the right is small",
    );
    final (_, reach) = stage.space.boundsOf(stage.space.stanceOf(solid)!);
    expect(
      reach,
      greaterThan(200 * unitsPerPixel),
      reason: "What the whole reaches counts the models in it",
    );
  });

  testWidgets("a model in another shape says when it is missing", (
    tester,
  ) async {
    tester.serve("models/square.glb", () => null);
    final room = Space("room");
    final solid = Solid(
      "thing",
      const Spot(320, 180),
      (_) => _square.at(const Spot(10, 10)),
      space: room,
    );
    final stage = Stage(tester, [room, solid]);
    await stage.show();
    expect(tester.takeException(), isNotNull, reason: "The file is missing");
    expect(stage.space.error, isNotNull, reason: "The slide should say so");
  });

  testWidgets("a page on nothing but a model says what to do", (tester) async {
    tester.serve("models/square.glb", squareModel);
    final room = Space("room");
    final solid = Solid(
      "sign",
      const Spot(320, 180),
      (_) => _square,
      space: room,
      page: (_) => const Text("Hello"),
    );
    final stage = Stage(tester, [room, solid]);
    await stage.start();
    expect(
      tester.takeException(),
      isA<FlutterError>().having(
        (error) => "$error",
        "message",
        allOf(contains('"sign"'), contains("Shape.sheet")),
      ),
      reason: "The page has nowhere to be printed",
    );
    await stage.settle();
    expect(
      stage.at(320, 180),
      _isOrange,
      reason: "The model itself has nothing wrong with it",
    );
  });
}
