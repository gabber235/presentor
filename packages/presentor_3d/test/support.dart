import "dart:ui" as ui;

import "package:flutter/foundation.dart";
import "package:flutter/rendering.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/src/render/engine.dart";
import "package:presentor_3d/src/render/space_view.dart";

/// A slide of 640 by 360 on which actors stand, for looking at pixels.
class Stage {
  Stage(this.tester, List<Actor> actors, {this.use = DrawnFor.still}) {
    signals.set(Cast.onStage, Cast(actors));
    for (final actor in actors) {
      signals.set(actor.presence, 1.0);
    }
  }

  static const size = Size(640, 360);

  final WidgetTester tester;

  /// What its pictures are for.
  final DrawnFor use;
  final signals = Signals();

  /// Whether the app it is in is light or dark the next time it starts.
  Brightness brightness = Brightness.light;
  final _key = GlobalKey();
  late ByteData _dots;

  Future<void> show() => showAll(tester, [this]);

  /// Shows its first frame, without waiting for what comes later.
  Future<void> start() => _start(tester, [this]);

  /// Shows [stages] below each other.
  static Future<void> showAll(WidgetTester tester, List<Stage> stages) async {
    await _start(tester, stages);
    for (final stage in stages) {
      await stage.settle();
    }
  }

  static Future<void> _start(WidgetTester tester, List<Stage> stages) async {
    tester.view
      ..physicalSize = Size(size.width, size.height * stages.length)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      await Engine.load();
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          home: Column(children: [for (final stage in stages) stage._view]),
        ),
      );
    });
  }

  Widget get _view => SizedBox.fromSize(
    size: size,
    child: Theme(
      data: ThemeData(brightness: brightness),
      child: RepaintBoundary(
        key: _key,
        child: ColoredBox(
          color: const Color(0xffffffff),
          child: PresentationData(
            presentor: Presentor(signals: signals, slides: [_Bare()]),
            signals: signals,
            child: LiveMode(
              enabled: false,
              child: DrawingFor(use, child: const World()),
            ),
          ),
        ),
      ),
    ),
  );

  /// Waits until the solids can come without a stop.
  Future<void> warm() => tester.runAsync(() async {
    while (!space.isWarm) {
      await tester.pump(const Duration(milliseconds: 16));
      await Future<void>.delayed(1.ms);
    }
  });

  /// Goes on by one frame.
  Future<void> step() => tester.runAsync(() async {
    while (space.isDrawing) {
      await Future<void>.delayed(1.ms);
    }
    space.isWatched = true;
    await tester.pump(const Duration(milliseconds: 16));
    await _look();
    space.isWatched = false;
  });

  /// Lets pages, pictures and light come to rest.
  Future<void> settle() => tester.runAsync(() async {
    do {
      await tester.pump(const Duration(milliseconds: 16));
      await Future<void>.delayed(1.ms);
    } while (!space.isReady);
    await _look();
  });

  Future<void> _look() async {
    final boundary =
        _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage();
    _dots = (await image.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    ))!;
    image.dispose();
  }

  /// Every dot of the last picture.
  Uint8List get dots => _dots.buffer.asUint8List();

  Color at(double x, double y) {
    final i = (y.round() * size.width.toInt() + x.round()) * 4;
    final dots = _dots;
    return Color.fromARGB(
      dots.getUint8(i + 3),
      dots.getUint8(i),
      dots.getUint8(i + 1),
      dots.getUint8(i + 2),
    );
  }

  RenderSpace get space =>
      RenderSpace.of(_key.currentContext!.findRenderObject()!)!;
}

/// How far two colours are apart in their most different part, of 255.
Matcher looksLike(Color color, {int within = 2}) => predicate<Color>(
  (it) => [
    it.r - color.r,
    it.g - color.g,
    it.b - color.b,
  ].every((gap) => (gap * 255).abs() <= within),
  "looks like $color within $within",
);

class _Bare extends Slide {
  @override
  String get id => "bare";

  @override
  Iterable<Script> script(AnimationRef ref) sync* {}
}
