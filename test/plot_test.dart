import "dart:ui";

import "package:flutter/painting.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

void main() {
  const margin = EdgeInsets.fromLTRB(3, 15, 120, 14);
  const area = Rect.fromLTRB(100, 200, 700, 400);

  test("a plot around an area has that area inside the box it grows", () {
    final plot = Plot.around(area, margin);

    expect(plot.box, const Rect.fromLTRB(97, 185, 820, 414));
    expect(plot.area, area);
    expect(Plot(plot.box, margin).area, area);
  });

  test("shares map across and up the area, flat beyond its top", () {
    final plot = Plot.around(area, margin);

    expect(plot.at(0, 0), area.bottomLeft);
    expect(plot.at(1, 1), area.topRight);
    expect(plot.at(0.5, 0.25), const Offset(400, 350));
    expect(plot.y(1.4), area.top);
    expect(plot.y(-0.2), area.bottom);
  });

  test("a trace runs through every step and both ends, inside the area", () {
    final plot = Plot.around(area, margin);

    final trace = plot.trace(-0.5, 2, (across) => 2 * across, step: 0.25);

    final bounds = trace.getBounds();
    expect(bounds.left, area.left);
    expect(bounds.right, area.right);
    expect(bounds.top, area.top);
    expect(bounds.bottom, area.bottom);
    expect(
      trace.computeMetrics().single.length,
      closeTo(
        (plot.at(0.5, 1) - plot.at(0, 0)).distance + area.width / 2,
        1e-3,
      ),
    );
  });

  test("a margin that leaves no room for the stroke is refused", () {
    expect(
      () => Plot(area, const EdgeInsets.all(2)),
      throwsA(isA<AssertionError>()),
    );
  });

  group("names", () {
    const style = TextStyle(fontSize: 20, height: 1);

    List<Rect> written(Plot plot, List<(Offset, Color)> ends) {
      final recorder = PictureRecorder();
      final boxes = plot.drawNames(Canvas(recorder), [
        for (final (index, (end, color)) in ends.indexed)
          PlotName("line $index", style.copyWith(color: color), end),
      ]);
      recorder.endRecording().dispose();
      return boxes;
    }

    const ink = Color(0xFF000000);

    test("a name starts right of its line's end, centred on it", () {
      final plot = Plot.around(area, margin);

      final boxes = written(plot, [(area.centerRight, ink)]);

      expect(boxes.single.centerLeft, area.centerRight + const Offset(16, 0));
    });

    test("names step apart and stay inside the box", () {
      final plot = Plot.around(area, margin);

      final boxes = written(plot, [
        (area.bottomRight, ink),
        (area.bottomRight, ink),
      ]);

      for (final box in boxes) {
        expect(plot.box.top, lessThanOrEqualTo(box.top));
        expect(plot.box.bottom, greaterThanOrEqualTo(box.bottom));
      }
      expect(boxes.first.center.dy, area.bottom);
      expect(boxes.last.center.dy, area.bottom - 34);
    });

    test("a clear name is not drawn but keeps its place", () {
      final plot = Plot.around(area, margin);

      final boxes = written(plot, [
        (area.center, const Color(0x00000000)),
        (area.center, ink),
      ]);

      expect(boxes.single.center.dy, area.center.dy + 34);
    });
  });
}
