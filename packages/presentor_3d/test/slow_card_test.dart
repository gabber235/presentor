import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart" hide Switch;
import "package:presentor/presentor.dart";
import "package:presentor_3d/presentor_3d.dart";
import "package:scene3d/src/render/frame_transients.dart";

import "room.dart";
import "support.dart";

extension on WidgetTester {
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

  Future<void> goOn() => runAsync(() async {
    for (var frame = 0; frame < 60; frame++) {
      await pump(16.ms);
      await Future<void>.delayed(5.ms);
    }
  });
}

// What the card has built stays for every later test in a file, so this one is
// alone in its own.
void main() {
  testWidgets("a card that is behind gets no more to do while it gets ready", (
    tester,
  ) async {
    final stage = Stage(
      tester,
      room("slow", const Light(sun: 0, power: 2), things: [ball]),
      use: DrawnFor.audience,
    );
    await stage.start();
    final finish = tester.makeCardBusy();
    await tester.goOn();
    expect(stage.space.isWarm, isFalse, reason: "The card is still busy");
    final given = rendererSubmissions.latestSubmission;
    await tester.goOn();
    expect(
      rendererSubmissions.latestSubmission,
      given,
      reason: "More work would keep a slow card behind for ever",
    );

    finish();
    await stage.settle();
    expect(stage.space.isWarm, isTrue, reason: "The card has caught up");
  }, timeout: roomTime);
}
