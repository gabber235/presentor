import "dart:ui" as ui;

import "package:a_light_on_the_water/src/small_circles.dart";
import "package:flutter/rendering.dart";
import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";

const _side = 800.0;
const _middle = Offset(_side / 2, _side / 2);
const _color = Color(0xff468c54);

/// How far the most different dot of two pictures is apart, of 255.
Future<int> _mostApart(ui.Image one, ui.Image other) async {
  final a = (await one.toByteData())!;
  final b = (await other.toByteData())!;
  var most = 0;
  for (var i = 0; i < a.lengthInBytes; i++) {
    final apart = (a.getUint8(i) - b.getUint8(i)).abs();
    if (apart > most) most = apart;
  }
  return most;
}

Future<ui.Image> _drawn(void Function(Canvas canvas) draw) {
  final recorder = ui.PictureRecorder();
  draw(Canvas(recorder)..drawColor(const Color(0xffffffff), BlendMode.src));
  return recorder.endRecording().toImage(_side.toInt(), _side.toInt());
}

/// Software draws large circles right, so the way around them can be held
/// against the plain one here.
void main() {
  testWidgets("a large ring looks like the one Flutter draws", (tester) async {
    await tester.runAsync(() async {
      final large = await _drawn(
        (canvas) => canvas.drawLargeRing(_middle, 300, _color, 20),
      );
      final plain = await _drawn(
        (canvas) => canvas.drawCircle(
          _middle,
          300,
          Paint()
            ..color = _color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 20,
        ),
      );
      expect(
        await _mostApart(large, plain),
        lessThan(24),
        reason: "Only the softness of its edge may differ",
      );
    });
  });

  testWidgets("a glow drawn enlarged fills the same place", (tester) async {
    tester.view
      ..physicalSize = const Size.square(_side)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const glow = DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          radius: 1,
          colors: [Color(0xffffffff), Color(0xff000000)],
        ),
      ),
      child: SizedBox.expand(),
    );
    Future<ui.Image> shown(Widget child) async {
      final key = GlobalKey();
      await tester.pumpWidget(RepaintBoundary(key: key, child: child));
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      return (await tester.runAsync(boundary.toImage))!;
    }

    final enlarged = await shown(const Enlarged(child: glow));
    final plain = await shown(glow);
    expect(
      await tester.runAsync(() => _mostApart(enlarged, plain)),
      lessThanOrEqualTo(2),
      reason: "Nobody should see that it was drawn small",
    );
  });
}
