import "dart:math";
import "dart:ui";

import "package:flutter_test/flutter_test.dart";
import "package:fold_in_half/geometry.dart";

void main() {
  test("A single camera keeps its subject in view during the dive", () {
    const start = Camera(Offset.zero, Offset(800, 500), .8);
    const end = Camera(Offset(130, 100), Offset(1360, 490), 10.4);
    var zoom = 0.0;
    for (var i = 0; i <= 60; i++) {
      final t = i / 60;
      final view = start.towards(end, t);
      final subject = view.project(end.anchor);
      expect(
        view.scale,
        greaterThan(zoom),
        reason: "The camera never stops to reset its zoom",
      );
      zoom = view.scale;
      expect(
        subject,
        Offset.lerp(start.project(end.anchor), end.position, t),
        reason: "The ticket must stay on the same continuous path",
      );
      expect(
        (view.world(subject) - end.anchor).distance,
        lessThan(1e-10),
        reason: "Hit testing should track the print",
      );
    }
  });
  test("Turning over a half preserves only the diagonal ratio", () {
    for (final x in [1.0, 1.12, 1.414, 1.85]) {
      expect(
        x.foldedRatio,
        1 / (x / 2),
        reason: "The short side becomes half the original long side",
      );
      expect(
        x.foldedRatio,
        isNot(x),
        reason: "Even the printed decimal is only an approximation",
      );
    }
    expect(1.414.snapped, sqrt2, reason: "The diagonal uses its exact length");
    expect(
      sqrt2.foldedRatio,
      closeTo(sqrt2, 1e-14),
      reason: "Both edges must coincide after turning",
    );
    expect(
      1.6.snapped,
      1.6,
      reason: "Away from the mark the mismatch remains visible",
    );
  });

  test("The flap travels on a circle about the crease", () {
    for (var i = 0; i <= 100; i++) {
      final t = i / 100;
      expect(
        t.projection * t.projection + t.rise * t.rise,
        closeTo(1, 1e-14),
        reason: "The paper cannot stretch",
      );
    }
    expect(
      .5.projection,
      closeTo(0, 1e-14),
      reason: "At a quarter turn only the edge shows",
    );
    expect(1.0.projection, -1, reason: "The two short edges must meet");
  });

  for (final portrait in [false, true]) {
    test("All eight cuts fit inside their parent, portrait $portrait", () {
      final rect =
          Offset.zero &
          (portrait ? const Size(1, sqrt2) : const Size(sqrt2, 1));
      final sheets = nest(rect, portrait: portrait);
      expect(sheets.length, 9, reason: "The poster counts as A0");
      for (var i = 1; i < sheets.length; i++) {
        final sheet = sheets[i];
        final parent = sheets[i - 1];
        expect(
          sheet.intersect(parent),
          sheet,
          reason: "A$i stays on the previous sheet",
        );
        expect(
          sheet.width * sheet.height,
          closeTo(parent.width * parent.height / 2, 1e-14),
          reason: "Each cut halves the area",
        );
        expect(
          sheet.longestSide / sheet.shortestSide,
          closeTo(sqrt2, 1e-14),
          reason: "The same drawing must fit A$i",
        );
      }
    });
  }

  test("The nominal cuts leave a rim and every ticket can be chosen", () {
    for (var i = 0; i <= 8; i++) {
      final run = Run(i);
      expect(
        run.count,
        1 << i,
        reason: "Each impression should double the block",
      );
      expect(
        run.across,
        run.down * (i.isOdd ? 2 : 1),
        reason: "Pair across first, then down",
      );
      for (var j = 0; j < run.count; j++) {
        expect(
          run.indexAt(run.cell(j).center),
          j,
          reason: "The hand should receive the selected ticket",
        );
      }
    }
    final block = const Run(8).block;
    expect(
      block.center,
      Run.poster.center,
      reason: "Divide the spare stock equally",
    );
    expect(
      Run.poster.width - block.width,
      9,
      reason: "The nominal widths leave nine millimetres",
    );
    expect(
      Run.poster.height - block.height,
      5,
      reason: "The nominal lengths leave five millimetres",
    );
  });
}
