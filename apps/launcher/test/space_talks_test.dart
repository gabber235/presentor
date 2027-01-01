@Tags(["guard", "space"])
library;

import "dart:ui" as ui;

import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

import "support/plays.dart";
import "support/talk_lists.dart";

/// What shows a scene on the slide.
final _scene = find.byElementPredicate(
  (element) => element.renderObject is GettingReady,
);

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

/// Plays every talk with 3D as an audience sees it. The pictures of a talk that
/// did not load would pass for a slide, so each stage has to show its scene, and
/// the scene of each slide has to get ready. Without a graphics card that takes
/// minutes.
void main() {
  for (final MapEntry(key: id, value: deck) in talksWithSpace.entries) {
    final waited = <int>{};
    testPlays(
      id,
      deck,
      size: const Size(640, 360),
      timeout: const Timeout(Duration(minutes: 60)),
      onStage: (tester) async {
        final root = tester.renderObject(find.byType(Presentation));
        final wait = ReadyWait(root, limit: 20.minutes);
        Future<void> goOn() async {
          await tester.runAsync(() => Future<void>.delayed(100.ms));
          await tester.pump(16.ms);
        }

        expect(_scene, findsWidgets, reason: "$id should have a scene here");
        final presentor = tester
            .widget<PresentationData>(find.byType(PresentationData).first)
            .presentor;
        if (waited.add(presentor.currentSlideIndex)) {
          while (wait.goesOn()) {
            await goOn();
          }
        }
        while (await tester.coloursShown < _coloursOfScene && wait.goesOn()) {
          await goOn();
        }
        expect(root.readyError, isNull, reason: "$id should load its scene");
        expect(
          await tester.coloursShown,
          greaterThan(_coloursOfScene),
          reason: "$id should show its scene, not an empty slide",
        );
      },
    );
  }
}
