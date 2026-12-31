// Plays every talk with 3D as an audience sees it. The pictures of a talk that
// did not load would pass for a slide, so each stage has to show its scene.
@Tags(["guard", "space"])
library;

import "dart:ui" as ui;

import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

import "support/plays.dart";
import "support/talk_lists.dart";

/// More colours than a slide shows without its scene: a shade over the page has
/// some 500, and the plainest scene has over 2000.
const _coloursOfScene = 1000;

extension on WidgetTester {
  /// How many colours the slide shows now.
  Future<int> get coloursShown async => (await runAsync(() async {
    final image = await captureImage(element(find.byType(Presentation)));
    final dots = await image.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    );
    image.dispose();
    return dots!.buffer.asUint32List().toSet().length;
  }))!;
}

void main() {
  for (final MapEntry(key: id, value: deck) in talksWithSpace.entries) {
    testPlays(
      id,
      deck,
      // Without a graphics card it takes minutes until the first scene is
      // ready.
      timeout: const Timeout(Duration(minutes: 60)),
      onStage: (tester) async {
        final wait = ReadyWait(
          tester.renderObject(find.byType(Presentation)),
          limit: 20.minutes,
        );
        while (await tester.coloursShown < _coloursOfScene) {
          expect(
            wait.goesOn(),
            isTrue,
            reason: "$id should show its scene, not an empty slide",
          );
          await tester.runAsync(() => Future<void>.delayed(100.ms));
          await tester.pump(16.ms);
        }
      },
    );
  }
}
