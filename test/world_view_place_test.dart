import "dart:ui" as ui;

import "package:flutter/rendering.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

const _red = Color(0xffff0000);
const _blue = Color(0xff0000ff);

/// A picture with one point that moves without any signal, and a red curtain
/// that hangs before the point from [curtain] to the right.
class _Picture extends LeafRenderObjectWidget {
  const _Picture();

  @override
  _RenderPicture createRenderObject(BuildContext context) => _RenderPicture();
}

class _RenderPicture extends RenderProxyBox {
  Offset? point = const Offset(50, 40);
  double curtain = 1000;

  @override
  void performLayout() => size = constraints.biggest;

  @override
  void paint(PaintingContext context, Offset offset) {}
}

@immutable
class _PointPlace extends ViewPlace {
  const _PointPlace();

  static _RenderPicture _in(RenderObject view) {
    if (view is _RenderPicture) return view;
    late _RenderPicture found;
    view.visitChildren((child) => found = _in(child));
    return found;
  }

  @override
  Offset? cornerIn(RenderBox view, Size own) => _in(view).point;

  @override
  void paintBefore(Canvas canvas, RenderBox view, Rect box) => canvas.drawRect(
    Rect.fromLTRB(_in(view).curtain, 0, 1000, 1000),
    Paint()..color = _red,
  );
}

void main() {
  late LayerActor picture;
  late BoxActor tag;
  late Signals signals;

  setUp(() {
    picture = LayerActor("picture", (context) => const _Picture());
    tag = BoxActor(
      "tag",
      const _PointPlace().inside(picture),
      (context) => const SizedBox(
        key: ValueKey("tag"),
        width: 20,
        height: 20,
        child: ColoredBox(color: _blue),
      ),
      order: 1,
    );
    signals = Signals()
      ..set(Cast.onStage, Cast([picture, tag]))
      ..set(picture.presence, 1.0)
      ..set(tag.presence, 1.0);
  });

  final key = GlobalKey();
  Future<_RenderPicture> show(WidgetTester tester) async {
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: presentationHarness(signals, const World()),
      ),
    );
    return tester.renderObject(find.byType(_Picture));
  }

  Rect tagRect(WidgetTester tester) =>
      tester.getRect(find.byKey(const ValueKey("tag")));

  Future<Color> dotAt(WidgetTester tester, Offset at) async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final bytes = await tester.runAsync(() async {
      final image = await boundary.toImage();
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      final start = (at.dy.toInt() * image.width + at.dx.toInt()) * 4;
      image.dispose();
      return data!.buffer.asUint8List(start, 4);
    });
    final [red, green, blue, alpha] = bytes!;
    return Color.fromARGB(alpha, red, green, blue);
  }

  testWidgets("an actor at a point of a picture is where the view has the "
      "point, without a signal that says so", (tester) async {
    final view = await show(tester);
    expect(
      tagRect(tester),
      const Rect.fromLTWH(50, 40, 20, 20),
      reason: "The tag should stand at the point",
    );

    view.point = const Offset(90, 10);

    expect(
      tagRect(tester).topLeft,
      const Offset(90, 10),
      reason: "The tag should follow the point",
    );
  });

  testWidgets("a point that is not in the picture leaves its actor out", (
    tester,
  ) async {
    final view = await show(tester);
    view
      ..point = null
      ..markNeedsPaint();
    await tester.pump();

    expect(
      (await dotAt(tester, const Offset(60, 50))).a,
      0,
      reason: "Nothing should be drawn where the tag was",
    );
  });

  testWidgets("what stands before the point covers its part of the actor and "
      "nothing beside it", (tester) async {
    final view = await show(tester);
    view
      ..curtain = 60
      ..markNeedsPaint();
    await tester.pump();

    expect(
      await dotAt(tester, const Offset(55, 50)),
      _blue,
      reason: "The part before the curtain should show",
    );
    expect(
      await dotAt(tester, const Offset(65, 50)),
      _red,
      reason: "The part behind the curtain should be covered",
    );
    expect(
      (await dotAt(tester, const Offset(75, 50))).a,
      0,
      reason: "The curtain should not be drawn outside the actor",
    );
  });

  testWidgets("half way from a flat place to a point an actor is half way "
      "there and half covered", (tester) async {
    signals.set(
      tag.place,
      Place.lerp(
        const Place.at(Offset(10, 0)),
        const _PointPlace().inside(picture),
        .5,
      ),
    );
    final view = await show(tester);
    view
      ..curtain = 0
      ..markNeedsPaint();
    await tester.pump();

    expect(
      tagRect(tester).topLeft,
      const Offset(30, 20),
      reason: "The tag should be half way to the point",
    );
    final dot = await dotAt(tester, const Offset(40, 30));
    expect(
      dot.r,
      closeTo(.5, .02),
      reason: "The curtain should show for half: $dot",
    );
  });
}
