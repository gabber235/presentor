import "dart:ui" show lerpDouble;

import "package:flutter/foundation.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:starlink/queue/rate_track.dart";

/// One line of a [RateChart]: a rate over scene time in [color], named by
/// [label] at its end and faded by [opacity].
@immutable
class RateLine {
  const RateLine(
    this.track,
    this.color,
    this.label, {
    this.opacity = 1,
    this.drawn = 1,
  });

  final RateTrack track;
  final Color color;
  final String label;
  final double opacity;
  final double drawn;

  @override
  bool operator ==(Object other) =>
      other is RateLine &&
      identical(other.track, track) &&
      other.color == color &&
      other.label == label &&
      other.drawn == drawn &&
      other.opacity == opacity;

  @override
  int get hashCode => Object.hash(track, color, label, opacity, drawn);
}

/// Received rates over the last [window] scene seconds up to [now], in the
/// live chart's look: a bottom axis only, round strokes and each line's
/// name at its end in its colour.
///
/// It fills its box as a [Plot] with [margin] (see [RateChart.room]); a
/// scene places it from where its rates should span, with
/// `Plot.around(area, margin).box`.
class RateChart extends StatelessWidget {
  const RateChart({
    required this.lines,
    required this.now,
    required this.margin,
    this.window = 12,
    this.top = 400,
    this.resolution = 0.05,
    this.foreground,
    super.key,
  });

  /// The size of the names at the ends of the lines.
  static const nameSize = 28.0;

  /// The room round a rate chart's rates: half a name above the top rate,
  /// [reach] on the left, at least the round end of a line, [labelRoom] on
  /// the right for the names, and [below] under the axis, at least half a
  /// name for a line at 0.
  static EdgeInsets room({
    required double labelRoom,
    double below = nameSize / 2,
    double reach = 3,
  }) => EdgeInsets.fromLTRB(reach, nameSize / 2 + 1, labelRoom, below);

  final List<RateLine> lines;
  final double now;
  final double window;

  /// The rate at the top of the chart, in Mbps.
  final double top;

  /// The room the chart keeps round its rates, for what it draws beyond
  /// them: the names of the lines and whatever [foreground] adds.
  final EdgeInsets margin;

  /// Scene seconds between two points of a line; a chart that shows
  /// moments shorter than the default needs a finer one.
  final double resolution;

  /// Paints over the lines in the chart's own coordinates, for a scene
  /// that marks moments or gaps on it.
  final void Function(Canvas canvas, RateChartFrame frame)? foreground;

  @override
  Widget build(BuildContext context) {
    final slide = context.slide;
    return CustomPaint(
      size: Size.infinite,
      painter: _RateChartPainter(
        lines: lines,
        now: now,
        window: window,
        top: top,
        margin: margin,
        resolution: resolution,
        foreground: foreground,
        axis: Theme.of(context).colorScheme.outlineVariant,
        label: slide.caption.copyWith(
          fontSize: nameSize,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// The dot at the tip of a line that draws. The line's name rides along with
/// it, all there once [_named] of the line is, and from [_settles] on the dot
/// shrinks into the round end of the line.
const _tipRadius = 6.0;
const _named = 0.3;
const _settles = 0.7;

class _RateChartPainter extends CustomPainter {
  _RateChartPainter({
    required this.lines,
    required this.now,
    required this.window,
    required this.top,
    required this.margin,
    required this.resolution,
    required this.foreground,
    required this.axis,
    required this.label,
  });

  final List<RateLine> lines;
  final double now;
  final double window;
  final double top;
  final EdgeInsets margin;
  final double resolution;
  final void Function(Canvas canvas, RateChartFrame frame)? foreground;
  final Color axis;
  final TextStyle label;

  @override
  void paint(Canvas canvas, Size size) {
    final frame = RateChartFrame(
      plot: Plot(Offset.zero & size, margin),
      start: now - window,
      window: window,
      top: top,
      labelStyle: label,
    );
    final plot = frame.plot..drawAxis(canvas, axis);
    final names = <PlotName>[];
    for (final line in lines) {
      if (line.opacity <= 0 || line.drawn <= 0) continue;
      final color = line.color.withValues(alpha: line.opacity);
      final until = frame.start + window * line.drawn;
      plot.drawSeries(
        canvas,
        frame.trace(line.track, resolution, until: until),
        color,
        name: line.label,
      );
      final tip = Offset(frame.x(until), frame.y(line.track.valueAt(until)));
      final settled = Curves.easeInOut.transform(
        ((line.drawn - _settles) / (1 - _settles)).clamp(0.0, 1.0),
      );
      canvas.drawCircle(
        tip,
        lerpDouble(_tipRadius, plot.stroke / 2, settled)!,
        Paint()..color = color,
      );
      final named = Curves.easeOut.transform(
        (line.drawn / _named).clamp(0.0, 1.0),
      );
      names.add(
        PlotName(
          line.label,
          label.copyWith(color: color.withValues(alpha: color.a * named)),
          tip,
        ),
      );
    }
    plot.drawNames(canvas, names);
    foreground?.call(canvas, frame);
  }

  @override
  bool shouldRepaint(_RateChartPainter old) =>
      old.now != now ||
      !listEquals(old.lines, lines) ||
      old.window != window ||
      old.resolution != resolution ||
      old.foreground != foreground;
}

/// Where a [RateChart] draws, handed to its foreground: its plot and the
/// mapping from scene seconds and rates to points in it.
@immutable
class RateChartFrame {
  const RateChartFrame({
    required this.plot,
    required this.start,
    required this.window,
    required this.top,
    required this.labelStyle,
  });

  /// The chart's plot; the bottom edge of its area is the time axis.
  final Plot plot;

  /// The scene second at the left edge, and how many the chart shows.
  final double start;
  final double window;

  /// The rate at the top of the plot, in Mbps.
  final double top;

  /// The style of the labels at the ends of the lines.
  final TextStyle labelStyle;

  /// The scene second at the right edge.
  double get now => start + window;

  /// Where scene second [at] lies across the plot.
  double x(double at) => plot.x((at - start) / window);

  /// Where [rate] lies up the plot, flat at the top beyond it.
  double y(double rate) => plot.y(rate / top);

  /// The line of [track] across the window, a point every [resolution]
  /// scene seconds.
  Path trace(RateTrack track, double resolution, {double? until}) => plot.trace(
    0,
    ((until ?? now) - start) / window,
    (across) => track.valueAt(start + across * window) / top,
    step: resolution / window,
  );

  /// Draws [text] in the line label style and [color], starting at [at]
  /// and centred on it from top to bottom.
  void label(Canvas canvas, String text, Color color, Offset at) =>
      canvas.drawText(text, labelStyle.copyWith(color: color), at);
}
