import "package:flutter/rendering.dart";
import "package:flutter/widgets.dart";

/// Paints [shadow] inside [clipRRect] on [canvas], as if the box were pressed into the surface.
void paintInnerShadow(
  Canvas canvas,
  Rect bounds,
  RRect clipRRect,
  BoxShadow shadow, {
  Offset canvasOffset = Offset.zero,
}) {
  final shadowRect = bounds.shift(shadow.offset);
  final shadowRRect = RRect.fromRectAndCorners(
    shadowRect,
    topLeft: clipRRect.tlRadius,
    topRight: clipRRect.trRadius,
    bottomLeft: clipRRect.blRadius,
    bottomRight: clipRRect.brRadius,
  );

  final outerRect = bounds.inflate(shadow.blurRadius * 2);
  final outerRRect = RRect.fromRectAndCorners(
    outerRect,
    topLeft: clipRRect.tlRadius,
    topRight: clipRRect.trRadius,
    bottomLeft: clipRRect.blRadius,
    bottomRight: clipRRect.brRadius,
  );

  canvas
    ..save()
    ..translate(canvasOffset.dx, canvasOffset.dy)
    ..clipRRect(clipRRect);

  final paint = Paint()
    ..color = shadow.color
    ..maskFilter = MaskFilter.blur(BlurStyle.normal, shadow.blurSigma);

  final path = Path()
    ..addRRect(outerRRect)
    ..addRRect(shadowRRect)
    ..fillType = PathFillType.evenOdd;

  canvas
    ..drawPath(path, paint)
    ..restore();
}
