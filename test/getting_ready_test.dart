import "dart:typed_data";
import "dart:ui" as ui;

import "package:flutter/scheduler.dart";
import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart" show Colors;
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";

/// A picture that is red for its first frames and then green.
class _Slow extends LeafRenderObjectWidget {
  const _Slow();

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderSlow();
}

class _RenderSlow extends RenderBox implements GettingReady {
  int _left = 12;

  @override
  bool get isReady => _left == 0;

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  void paint(PaintingContext context, Offset offset) {
    context.canvas.drawRect(
      offset & size,
      Paint()..color = isReady ? Colors.green : Colors.red,
    );
    if (isReady) return;
    SchedulerBinding.instance.scheduleFrameCallback((_) {
      _left--;
      if (attached) markNeedsPaint();
    });
  }
}

class _SlowSlide extends Slide {
  const _SlowSlide();

  @override
  String get id => "slow";

  @override
  Widget build(BuildContext context) => const _Slow();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {});
  }
}

void main() {
  testWidgets("a still waits until everything on the slide is ready", (
    tester,
  ) async {
    final take = await tester.take(
      Deck(title: "Test", slides: const [_SlowSlide()]),
      0,
    );
    final picture = await take.image(scale: .1);
    addTearDown(picture.dispose);
    final data = await tester.runAsync(
      () => picture.toByteData(format: ui.ImageByteFormat.rawRgba),
    );
    final middle =
        (picture.height ~/ 2 * picture.width + picture.width ~/ 2) * 4;
    expect(Uint8List.sublistView(data!, middle, middle + 3), [
      for (final part in [Colors.green.r, Colors.green.g, Colors.green.b])
        (part * 255).round(),
    ], reason: "The picture is taken after the last frame of getting ready");
  });
}
