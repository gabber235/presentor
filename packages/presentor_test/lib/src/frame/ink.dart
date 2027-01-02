import "package:flutter/rendering.dart";

/// Opacity below which a shape counts as invisible.
const invisible = 0.02;

/// Where the glyphs of a line of text whose letters are [em] tall are:
/// capitals and ascenders reach three quarters of it above the [baseline],
/// descenders a quarter below it.
Rect inkOf(double left, double right, double baseline, double em) =>
    Rect.fromLTRB(left, baseline - em * 0.75, right, baseline + em * 0.25);

/// Where the glyphs of a piece of text are: [area] with the room below the
/// baseline that only a few letters use, and [body] without it.
typedef Ink = ({Rect area, Rect body});

/// The ink of a piece of text as [inkOf] gives it, whose [body] holds the
/// letters that reach below the baseline when it [descends].
Ink inkIn(
  double left,
  double right,
  double baseline,
  double em, {
  bool descends = false,
}) {
  final area = inkOf(left, right, baseline, em);
  final body = Rect.fromLTRB(area.left, area.top, area.right, baseline);
  return (area: area, body: descends ? area : body);
}

final _standsOnBaseline = RegExp(
  r"""^[A-IK-PR-Za-fhik-or-xz0-9.:!?…'"“”‘’+=%*#-]*$""",
);

/// Whether a letter of [text] may reach below the baseline.
bool descends(String text) => !_standsOnBaseline.hasMatch(text);

/// The pieces of a text.
extension InkPieces on List<Ink> {
  /// The area around all of them.
  Rect get around => [
    for (final ink in this) ink.area,
  ].reduce((all, area) => all.expandToInclude(area));

  /// Whether [point] is among the letters of one of them.
  bool hold(Offset point) => any((ink) => ink.body.contains(point));
}
