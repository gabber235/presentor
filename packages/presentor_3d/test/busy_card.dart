import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:scene3d/src/render/frame_transients.dart";

/// A graphics card that still works on something else.
///
/// What the card has built stays for every later test in a file, and then
/// nothing waits for it any more. So a test of a space that gets ready on a busy
/// card has a file of its own.
extension BusyCard on WidgetTester {
  /// Has the card still work on three frames of something else. Gives back what
  /// finishes them.
  VoidCallback makeCardBusy() {
    final open = [
      for (var frame = 0; frame < 3; frame++)
        () {
          rendererSubmissions.beginFrame(Object());
          final id = rendererSubmissions.record();
          rendererSubmissions.endFrame();
          return id;
        }(),
    ];
    return () => open.forEach(rendererSubmissions.complete);
  }

  /// Shows frames until the card has finished nothing for five seconds. The end
  /// of any work also wakes what waits for something else.
  Future<void> goOnUntilCardIsStuck() async {
    var finished = 0;
    void count() => finished++;
    rendererSubmissions.addCompletionListener(count);
    for (var before = -1; before != finished;) {
      before = finished;
      for (var second = 0; second < 5; second++) {
        await goOn();
      }
    }
    rendererSubmissions.removeCompletionListener(count);
  }

  /// Shows a second of frames, in which the card can work.
  Future<void> goOn() => runAsync(() async {
    for (var frame = 0; frame < 60; frame++) {
      await pump(16.ms);
      await Future<void>.delayed(5.ms);
    }
  });
}
