import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

class _CanvasSlide extends Slide {
  _CanvasSlide();

  @override
  String get id => "_CanvasSlide";

  final taps = <Offset>[];
  final drags = <Offset>[];
  Size? mediaQuerySize;

  /// The size the slide was laid out at, in the units of its canvas.
  Size? laidOut;

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {});
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox.expand(
      key: _canvas,
      child: LayoutBuilder(
        builder: (context, constraints) {
          laidOut = constraints.biggest;
          mediaQuerySize = MediaQuery.sizeOf(context);
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (details) => taps.add(details.localPosition),
            onPanUpdate: (details) => drags.add(details.localPosition),
          );
        },
      ),
    );
  }
}

const _canvas = Key("canvas");

Future<Signals> _pump(
  WidgetTester tester,
  _CanvasSlide slide, {
  required Size window,
  Size? designSize,
}) async {
  tester.view.physicalSize = window;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      home: Presentation(slides: [slide], designSize: designSize),
    ),
  );
  await tester.pump(16.ms);
  await tester.pump(16.ms);
  return tester.widget<PresentationData>(find.byType(PresentationData)).signals;
}

void main() {
  const design = Size(1920, 1080);

  for (final canvas in [design, null]) {
    testWidgets("a slide owns pans starting near the edge at $canvas", (
      tester,
    ) async {
      final slide = _CanvasSlide();
      await _pump(
        tester,
        slide,
        window: const Size(960, 540),
        designSize: canvas,
      );
      await tester.timedDragFrom(
        const Offset(880, 270),
        const Offset(-240, 0),
        480.ms,
      );
      expect(
        slide.drags,
        isNotEmpty,
        reason:
            "A horizontal movement on a two dimensional control belongs to the slide",
      );
      expect(
        slide.drags.last,
        offsetMoreOrLessEquals(
          canvas == null ? const Offset(640, 270) : const Offset(1280, 540),
        ),
        reason: "The drag should end under the finger in slide coordinates",
      );
    });
  }

  testWidgets("lays slides out in canvas units", (tester) async {
    final slide = _CanvasSlide();
    await _pump(
      tester,
      slide,
      window: const Size(960, 540),
      designSize: design,
    );

    expect(
      slide.laidOut,
      equals(design),
      reason:
          "A slide should be laid out at the canvas size, not the scaled "
          "window size",
    );
    expect(
      slide.mediaQuerySize,
      equals(design),
      reason: "Slides should see the canvas size through MediaQuery",
    );
  });

  testWidgets("maps taps into canvas coordinates", (tester) async {
    final slide = _CanvasSlide();
    await _pump(
      tester,
      slide,
      window: const Size(960, 540),
      designSize: design,
    );

    await tester.tapAt(const Offset(480, 270));

    expect(
      slide.taps.single,
      equals(const Offset(960, 540)),
      reason: "The window center should be the canvas center",
    );
  });

  testWidgets("letterboxes when the aspect ratio differs", (tester) async {
    final slide = _CanvasSlide();
    await _pump(
      tester,
      slide,
      window: const Size(1000, 1000),
      designSize: design,
    );

    final canvas = tester.getRect(find.byKey(_canvas));
    expect(
      canvas,
      rectMoreOrLessEquals(const Rect.fromLTWH(0, 218.75, 1000, 562.5)),
      reason:
          "A 16:9 canvas in a square window is scaled to the width and centered vertically",
    );

    await tester.tapAt(const Offset(500, 100));
    expect(
      slide.taps,
      isEmpty,
      reason: "Taps on the letterbox must not reach the slide",
    );
  });

  testWidgets("fills the window when no design size is given", (tester) async {
    final slide = _CanvasSlide();
    await _pump(tester, slide, window: const Size(960, 540));

    expect(
      slide.laidOut,
      equals(const Size(960, 540)),
      reason: "Without designSize slides keep using the window size",
    );
  });
}
