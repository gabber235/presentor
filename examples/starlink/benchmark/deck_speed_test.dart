// How fast the Starlink deck opens, plays and draws. Not part of the test
// suite; run it with `flutter test benchmark` from this folder and compare
// the printed numbers before and after a change.
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:starlink/starlink.dart";

final _slides = starlinkDeck.slides;

/// The median of [runs] timings of [body], in milliseconds.
double _median(int runs, void Function() body) {
  final times = <double>[];
  for (var run = 0; run < runs; run++) {
    final stopwatch = Stopwatch()..start();
    body();
    times.add(stopwatch.elapsedMicroseconds / 1000);
  }
  times.sort();
  return times[times.length ~/ 2];
}

String _ms(double ms) => "${ms.toStringAsFixed(2)} ms";

void _report(String line) => debugPrint("BENCH $line");

void main() {
  test("opening a presenter", () {
    for (final slide in [0, 3, 6, 8, 9, 10, 12]) {
      final position = PresentationPosition(slide);
      final cold = _median(3, () {
        Playthrough.forgetShared();
        Presentor(
          signals: Signals(),
          slides: _slides,
          start: position,
        ).dispose();
      });
      final warm = _median(5, () {
        Presentor(
          signals: Signals(),
          slides: _slides,
          start: position,
        ).dispose();
      });
      _report("open at scene $slide: cold ${_ms(cold)}, again ${_ms(warm)}");
    }
  });

  test("pressing next and ticking", () {
    Playthrough.forgetShared();
    final presentor = Presentor(signals: Signals(), slides: _slides);
    var elapsed = Duration.zero;
    final next = Stopwatch();
    final ticking = Stopwatch();
    var presses = 0;
    var ticks = 0;
    while (presentor.currentSlideIndex < _slides.length) {
      ticking.start();
      for (var frame = 0; frame < 300 && presentor.awake.value; frame++) {
        elapsed = Animator.frameAfter(elapsed);
        presentor.tick(elapsed);
        ticks++;
      }
      ticking.stop();
      next.start();
      presentor.nextStage();
      next.stop();
      presses++;
    }
    _report(
      "next press: ${_ms(next.elapsedMicroseconds / 1000 / presses)} "
      "over $presses presses",
    );
    _report(
      "tick: ${(ticking.elapsedMicroseconds / ticks).toStringAsFixed(1)} us "
      "over $ticks ticks",
    );
    presentor.dispose();
  });

  for (final slide in [4, 9, 11]) {
    testWidgets("drawing frames of scene $slide", (tester) async {
      tester.view
        ..physicalSize = const Size(1920, 1080)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: starlinkDeck.themeFor(Brightness.light),
          home: Presentation(
            slides: _slides,
            initialSlide: slide,
            positionMemory: PositionMemory.none,
          ),
        ),
      );
      await tester.pump();
      final presentor = tester
          .widget<PresentationData>(find.byType(PresentationData).first)
          .presentor;
      var frames = 0;
      final stopwatch = Stopwatch();
      for (var stage = 0; stage < 3; stage++) {
        stopwatch.start();
        for (var frame = 0; frame < 120; frame++) {
          await tester.pump(const Duration(microseconds: 16667));
          frames++;
        }
        stopwatch.stop();
        presentor.nextStage();
      }
      _report(
        "frame at scene $slide: "
        "${_ms(stopwatch.elapsedMicroseconds / 1000 / frames)} "
        "over $frames frames",
      );
    });
  }
}
