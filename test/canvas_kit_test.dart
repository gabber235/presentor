import "dart:ui";

import "package:flutter/painting.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

void main() {
  const style = TextStyle(fontSize: 20, height: 1);

  Rect drawn(Alignment anchor) {
    final canvas = Canvas(PictureRecorder());
    return canvas.drawText(
      "queue",
      style,
      const Offset(100, 50),
      anchor: anchor,
    );
  }

  test("drawText puts the anchor point of the text's box at the offset", () {
    final size = style.measure("queue");

    expect(drawn(Alignment.centerLeft).centerLeft, const Offset(100, 50));
    expect(drawn(Alignment.center).center, const Offset(100, 50));
    expect(drawn(Alignment.centerRight).centerRight, const Offset(100, 50));
    expect(drawn(Alignment.topLeft).topLeft, const Offset(100, 50));
    expect(drawn(Alignment.center).size, size);
  });

  test("drawText paints nothing in a fully transparent colour", () {
    final canvas = _Paragraphs();

    final box = canvas.drawText(
      "queue",
      style.copyWith(color: const Color(0x00000000)),
      const Offset(100, 50),
    );
    canvas.drawText(
      "queue",
      style.copyWith(color: const Color(0x01000000)),
      const Offset(100, 50),
    );

    expect(canvas.painted, 1);
    expect(box.size, style.measure("queue"));
  });

  test("a dashed path keeps the dashes and leaves out the gaps", () {
    final line = Path()..lineTo(100, 0);

    final dashes = line.dashed(dash: 10, gap: 20).computeMetrics().toList();

    expect(dashes.map((dash) => dash.length), everyElement(closeTo(10, 1e-3)));
    expect(dashes, hasLength(4));
    expect(dashes.last.getTangentForOffset(0)!.position.dx, closeTo(90, 1e-3));
  });

  test("a dash that runs past the end of the path is cut off there", () {
    final line = Path()..lineTo(25, 0);

    final dashes = line.dashed(dash: 10, gap: 10).computeMetrics().toList();

    expect(dashes.map((dash) => dash.length), [
      closeTo(10, 1e-3),
      closeTo(5, 1e-3),
    ]);
  });

  test("drawFaded draws nothing at 0 and without a layer at 1", () {
    var draws = 0;
    Canvas(PictureRecorder())
      ..drawFaded(0, () => draws++)
      ..drawFaded(1, () => draws++)
      ..drawFaded(0.5, () => draws++);

    expect(draws, 2);
  });

  test("Hermite starts and ends with the speeds it is given", () {
    const curve = Hermite(2, 0.5);
    const step = 1e-6;

    expect(curve.transform(0), 0);
    expect(curve.transform(1), 1);
    expect(curve.transform(step) / step, closeTo(2, 1e-3));
    expect((1 - curve.transform(1 - step)) / step, closeTo(0.5, 1e-3));
  });
}

/// A canvas that counts the paragraphs painted on it.
class _Paragraphs implements Canvas {
  int painted = 0;

  @override
  void drawParagraph(Paragraph paragraph, Offset offset) => painted++;

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
