import "dart:math";

import "package:flutter/rendering.dart";

/// Opacity below which a shape counts as invisible.
const invisible = 0.02;

/// Where the glyphs of a line of text whose letters are [em] tall are:
/// capitals and ascenders reach three quarters of it above the [baseline],
/// descenders a quarter below it.
Rect inkOf(double left, double right, double baseline, double em) =>
    Rect.fromLTRB(left, baseline - em * 0.75, right, baseline + em * 0.25);

/// How much larger or smaller a matrix draws things on the canvas.
extension CanvasScale on Matrix4 {
  /// The larger of its scales across and down. Unlike [getMaxScaleOnAxis] it
  /// leaves out the depth, which stays 1 when a widget is drawn smaller.
  double get canvasScale => sqrt(
    max(
      entry(0, 0) * entry(0, 0) + entry(1, 0) * entry(1, 0),
      entry(0, 1) * entry(0, 1) + entry(1, 1) * entry(1, 1),
    ),
  );
}
