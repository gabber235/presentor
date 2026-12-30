import "dart:io";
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
  Stage(this.tester, List<Actor> actors) {
    signals.set(Cast.onStage, Cast(actors));
    for (final actor in actors) {
      signals.set(actor.presence, 1.0);
    }
  }

  static const size = Size(640, 360);

  final WidgetTester tester;
  final signals = Signals();
  final _key = GlobalKey();
  late ui.Image _image;
  late ByteData _dots;

  Future<void> show() => showAll(tester, [this]);

  /// Shows [stages] below each other.
  static Future<void> showAll(WidgetTester tester, List<Stage> stages) async {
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
    for (final stage in stages) {
      await stage.settle();
    }
  }

  Widget get _view => SizedBox.fromSize(
    size: size,
    child: RepaintBoundary(
      key: _key,
      child: ColoredBox(
        color: const Color(0xffffffff),
        child: PresentationData(
          presentor: Presentor(signals: signals, slides: [_Bare()]),
          signals: signals,
          child: const LiveMode(enabled: false, child: World()),
        ),
      ),
    ),
  );

  /// Waits until the solids can come without a stop.
  Future<void> warm() => tester.runAsync(() async {
    while (!space.isWarm) {
      await tester.pump(const Duration(milliseconds: 16));
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
  });

  /// Goes on by one frame.
  Future<void> step() => tester.runAsync(() async {
    await tester.pump(const Duration(milliseconds: 16));
    await _look();
  });

  /// Lets pages, pictures and light come to rest.
  Future<void> settle() => tester.runAsync(() async {
    do {
      await tester.pump(const Duration(milliseconds: 16));
      await Future<void>.delayed(const Duration(milliseconds: 1));
    } while (!space.isReady);
    await _look();
  });

  Future<void> _look() async {
    final boundary =
        _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    _image = await boundary.toImage();
    _dots = (await _image.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    ))!;
  }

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

  Future<void> keep(String name) async {
    final bytes = await tester.runAsync(
      () => _image.toByteData(format: ui.ImageByteFormat.png),
    );
    File("/src/out/$name.png")
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(bytes!.buffer.asUint8List());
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
