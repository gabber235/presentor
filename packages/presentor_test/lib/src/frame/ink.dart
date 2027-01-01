import "package:flutter/rendering.dart";

/// Opacity below which a shape counts as invisible.
const invisible = 0.02;

/// Where the glyphs of a line of text whose letters are [em] tall are:
/// capitals and ascenders reach three quarters of it above the [baseline],
/// descenders a quarter below it.
Rect inkOf(double left, double right, double baseline, double em) =>
    Rect.fromLTRB(left, baseline - em * 0.75, right, baseline + em * 0.25);
