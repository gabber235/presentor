// Plays every talk with 3D as an audience sees it. The pictures of a talk that
// did not load would pass for a slide, so each stage has to show its scene.
@Tags(["guard", "space"])
library;

import "dart:ui" as ui;

import "package:flutter/rendering.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";

import "support/plays.dart";
import "support/talk_lists.dart";

extension on WidgetTester {
  /// How many colours the slide shows now.
  Future<int> get coloursShown async => (await runAsync(() async {
    final canvas = firstRenderObject<RenderRepaintBoundary>(
      find.descendant(
        of: find.byType(Presentation),
        matching: find.byType(RepaintBoundary),
      ),
    );
    final image = await canvas.toImage(pixelRatio: .25);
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
      onStage: (tester) async {
        await tester.waitUntilReady(
          tester.renderObject(find.byType(Presentation)),
        );
        expect(
          await tester.coloursShown,
          greaterThan(200),
          reason: "$id should show its scene, not an empty slide",
        );
      },
    );
  }
}
