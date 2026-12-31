/// Workaround: large circles that Flutter draws wrong on AMD cards on Linux.
///
/// Flutter 3.50 measures how far a dot is from a circle, or from the middle of
/// a round gradient, in `mediump` numbers, in the units of the canvas. AMD's
/// OpenGL driver keeps those in 16 bits, where the square of a distance beyond
/// 256 no longer fits. The corners around a circle then fill up, and a
/// gradient breaks off.
///
/// So both are drawn an eighth as large here, on a canvas that is enlarged.
/// Remove this file once the pinned Flutter is 3.52 or later, whose
/// `uber_sdf_common.glsl` measures in `highp` (flutter/flutter#196997). To
/// test that Flutter, draw a circle with a radius of 400 and a round gradient
/// over a whole slide on an AMD card on Linux, and look at their corners.
library;

import "package:flutter/widgets.dart";

const _times = 8.0;

/// Rings too large for [Canvas.drawCircle] and [Canvas.drawArc].
extension LargeRings on Canvas {
  /// Draws a ring around [middle] in [color], with a line of [wide] that has
  /// [radius] in its middle.
  void drawLargeRing(Offset middle, double radius, Color color, double wide) =>
      this
        ..save()
        ..scale(_times)
        ..drawCircle(
          middle / _times,
          radius / _times,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = wide / _times,
        )
        ..restore();
}

/// Fills its place with [child], laid out an eighth as large.
class Enlarged extends StatelessWidget {
  /// Shows [child] enlarged.
  const Enlarged({required this.child, super.key});

  /// What to draw, such as a round gradient over the whole slide.
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, room) => FittedBox(
      fit: BoxFit.fill,
      child: SizedBox.fromSize(size: room.biggest / _times, child: child),
    ),
  );
}
