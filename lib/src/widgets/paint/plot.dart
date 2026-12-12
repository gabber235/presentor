import "dart:math";

import "package:flutter/foundation.dart";
import "package:flutter/painting.dart";
import "package:presentor/src/debug/inspect.dart";
import "package:presentor/src/widgets/paint/canvas_kit.dart";

/// The plot of a chart: the area its values span inside the chart's box,
/// and the margin round that area, which holds everything the chart draws
/// beyond its values: the round ends of its lines, the names at their
/// ends, the labels under its axis, a marker that rides above a line.
///
/// A painter lays its chart out from the box it is given, `Plot(Offset.zero
/// & size, margin)`, and a scene places the chart from where its values
/// should span, `Plot.around(area, margin).box`. The same margin works both
/// ways, so the box a chart stands in holds what it draws: a chart's region
/// is worked out from its plot, never measured by hand.
///
/// What [Plot] draws itself stays inside [box]: lines are traced through
/// values clamped to [area] and stroked [stroke] wide, which [margin] must
/// leave room for, and [drawNames] keeps the names inside the box.
@immutable
class Plot {
  /// The plot of a chart that fills [box], keeping [margin] free round its
  /// values. Each side of [margin] is at least half of [stroke].
  Plot(this.box, this.margin, {this.stroke = 6})
    : assert(
        [
          margin.left,
          margin.top,
          margin.right,
          margin.bottom,
        ].every((side) => side >= stroke / 2),
        "The margin $margin leaves no room for the stroke of $stroke",
      );

  /// The plot whose values span [area], in the box [margin] grows it to.
  Plot.around(Rect area, EdgeInsets margin, {double stroke = 6})
    : this(margin.inflateRect(area), margin, stroke: stroke);

  /// Everything the chart draws: its region on the slide.
  final Rect box;

  /// The room between [area] and [box] on each side.
  final EdgeInsets margin;

  /// The width of the lines [drawSeries] strokes.
  final double stroke;

  /// Where the values span: share 0 to 1 across and up. Its bottom edge is
  /// the axis.
  Rect get area => margin.deflateRect(box);

  /// Where [share] of the way across lies; shares outside 0 to 1 lie
  /// outside [area], for marks of a chart that scrolls.
  double x(double share) => area.left + share * area.width;

  /// Where [share] of the way up lies, flat at the bottom and the top
  /// beyond them.
  double y(double share) => area.bottom - share.clamp(0.0, 1.0) * area.height;

  /// The point [across] and [up] of the way, as [x] and [y] place them.
  Offset at(double across, double up) => Offset(x(across), y(up));

  /// The line through the values [up] gives from [from] to [to] of the way
  /// across, a point every [step], both ends included; [up] is the share
  /// up at a share across. Points outside 0 to 1 across are left out, so a
  /// trace never leaves the area.
  Path trace(
    double from,
    double to,
    double Function(double across) up, {
    double step = 0.005,
  }) {
    final start = from.clamp(0.0, 1.0);
    final end = to.clamp(0.0, 1.0);
    final path = Path()..moveTo(x(start), y(up(start)));
    for (var across = start + step; across < end; across += step) {
      path.lineTo(x(across), y(up(across)));
    }
    return path..lineTo(x(end), y(up(end)));
  }

  /// Strokes [path], such as a [trace], as a data series of this chart
  /// called [name]: in [color], [stroke] wide, with round ends and joins.
  /// With [dashed], it draws dashes [dashed].dash long along the path,
  /// [dashed].gap apart, from its start. Layout checks know it is data:
  /// series of one chart may cross, as their data does.
  void drawSeries(
    Canvas canvas,
    Path path,
    Color color, {
    required String name,
    ({double dash, double gap})? dashed,
  }) => canvas
    ..inspectAs(name, chart: box)
    ..drawPath(
      dashed == null ? path : _dashes(path, dashed),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );

  /// The dashes of [dashed] along [path], as one path.
  static Path _dashes(Path path, ({double dash, double gap}) dashed) {
    final dashes = Path();
    for (final metric in path.computeMetrics()) {
      for (var at = 0.0; at < metric.length; at += dashed.dash + dashed.gap) {
        dashes.addPath(
          metric.extractPath(at, min(at + dashed.dash, metric.length)),
          Offset.zero,
        );
      }
    }
    return dashes;
  }

  /// Draws the axis along the bottom of [area], [width] thick, in [color].
  void drawAxis(Canvas canvas, Color color, {double width = 3}) =>
      canvas.drawLine(
        area.bottomLeft,
        area.bottomRight,
        Paint()
          ..color = color
          ..strokeWidth = width,
      );

  /// Writes each of [names] [gap] right of the line end it names, centred
  /// on it from top to bottom, in turn: a name that comes closer than
  /// [spacing] to one already written steps away from it, to the other
  /// side where the box ends there, and every name stays inside [box] from
  /// top to bottom. A name in a clear colour is
  /// not drawn, but still keeps its place.
  ///
  /// Returns the boxes of the names it drew.
  List<Rect> drawNames(
    Canvas canvas,
    Iterable<PlotName> names, {
    double gap = 16,
    double spacing = 34,
  }) {
    final taken = <double>[];
    final drawn = <Rect>[];
    for (final name in names) {
      final half = name.style.measure(name.text).height / 2;
      final low = box.top + half;
      final high = box.bottom - half;
      var at = name.end.dy;
      for (final other in taken) {
        if ((at - other).abs() >= spacing) continue;
        // It steps to the side it is on, or to the other one where the
        // box ends.
        final away = at >= other ? spacing : -spacing;
        at = other + away;
        if (at < low || at > high) at = other - away;
      }
      taken.add(at);
      if ((name.style.color?.a ?? 1) <= 0) continue;
      at = at.clamp(low, high);
      drawn.add(
        canvas.drawText(name.text, name.style, Offset(name.end.dx + gap, at)),
      );
    }
    return drawn;
  }
}

/// A line's name for [Plot.drawNames]: [text] in [style], for the line
/// that ends at [end].
@immutable
class PlotName {
  /// Creates the name [text] in [style] for the line that ends at [end].
  const PlotName(this.text, this.style, this.end);

  /// The name of the line.
  final String text;

  /// The style of the name.
  final TextStyle style;

  /// Where the line ends, in canvas coordinates.
  final Offset end;
}
