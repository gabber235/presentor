import "package:flutter/painting.dart";
import "package:presentor/src/debug/inspect.dart";

/// Drawing steps that painters of slides share: text placed by a point of
/// its box, a group of shapes faded as one, an arrow head.
extension CanvasKit on Canvas {
  /// Draws [text] in [style] with the point [anchor] of its box at [at],
  /// and returns that box.
  ///
  /// The default puts the left end of the text's middle line at [at];
  /// [Alignment.center] centres the text on it and
  /// [Alignment.centerRight] ends the text there.
  ///
  /// Text in a fully transparent colour, such as a word faded all the way
  /// out, is not painted at all, so nothing reads it as standing there; its
  /// box is still returned.
  Rect drawText(
    String text,
    TextStyle style,
    Offset at, {
    Alignment anchor = Alignment.centerLeft,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    final origin =
        at -
        Offset(
          painter.width * (anchor.x + 1) / 2,
          painter.height * (anchor.y + 1) / 2,
        );
    if (style.color?.a != 0) painter.paintWords(this, origin);
    final box = origin & painter.size;
    painter.dispose();
    return box;
  }

  /// Draws what [draw] draws at [opacity], as one picture: shapes that
  /// overlap fade together instead of showing through each other.
  ///
  /// Draws nothing at 0 and draws straight onto the canvas at 1. [bounds]
  /// limits the faded picture, which saves work when it is small.
  void drawFaded(double opacity, void Function() draw, {Rect? bounds}) {
    if (opacity <= 0) return;
    if (opacity >= 1) return draw();
    saveLayer(bounds, Paint()..color = Color.fromRGBO(0, 0, 0, opacity));
    draw();
    restore();
  }

  /// Draws the two strokes of an arrow head with its point at [tip],
  /// pointing [along], a direction of length 1.
  ///
  /// The strokes reach [length] back from the tip and [halfWidth] to
  /// either side. [paint] is usually the stroke of the arrow's line.
  void drawArrowHead(
    Offset tip,
    Offset along,
    Paint paint, {
    double length = 18,
    double halfWidth = 12,
  }) {
    final back = tip - along * length;
    final side = Offset(-along.dy, along.dx) * halfWidth;
    drawPath(
      Path()
        ..moveTo(back.dx + side.dx, back.dy + side.dy)
        ..lineTo(tip.dx, tip.dy)
        ..lineTo(back.dx - side.dx, back.dy - side.dy),
      paint,
    );
  }
}

/// Drawing helpers on paths.
extension PathKit on Path {
  /// This path broken into dashes of [dash] with [gap] between them. The
  /// last dash is cut off where the path ends.
  Path dashed({required double dash, required double gap}) {
    final dashed = Path();
    for (final metric in computeMetrics()) {
      for (var at = 0.0; at < metric.length; at += dash + gap) {
        dashed.addPath(metric.extractPath(at, at + dash), Offset.zero);
      }
    }
    return dashed;
  }
}

/// Measuring helpers on text styles.
extension TextStyleKit on TextStyle {
  /// The size [text] takes on one line in this style.
  Size measure(String text) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: this),
      textDirection: TextDirection.ltr,
    )..layout();
    final size = painter.size;
    painter.dispose();
    return size;
  }
}
