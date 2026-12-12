/// Earlier studies' throughput over one minute, a sample a second, dipping
/// at every reconfiguration: the minute chart of scene 4, which scene 10
/// brings back to explain its dips.
///
/// Both scenes draw it with [DipsChartCanvas.drawDipsChart] in sky canvas
/// units, so they show the same lines, marks and labels: scene 4 spreads
/// its plot over the whole slide, scene 10 scales it from [dipsPlot] into
/// its corner.
library;

import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/style.dart";
import "package:starlink/sky/packet_path.dart";

/// Where the plot sits unless a scene gives it its own place, in sky
/// canvas units.
const dipsPlot = Rect.fromLTWH(220, 300, 1380, 520);

/// Throughput as earlier studies measured it: one sample a second over a
/// minute, dipping at every reconfiguration and recovering over
/// [recover] seconds.
List<double> _series(double base, double dip, int recover, int seed) => [
  for (var second = 0; second <= 60; second++)
    base +
        (_noise(second, seed) - 0.5) * base * 0.18 -
        [
          for (final mark in reconfigurations)
            if (second - mark >= 0 && second - mark < recover)
              dip * (1 - (second - mark) / recover),
        ].fold(0.0, (sum, drop) => sum + drop),
];

/// A steady pseudo random number from 0 to 1 for [index] and [seed].
double _noise(int index, int seed) {
  final x = math.sin(index * 12.9898 + seed * 78.233) * 43758.5453;
  return x - x.floorToDouble();
}

final _bbr = _series(210, 150, 2, 1);
final _cubic = _series(118, 90, 4, 2);

/// The top of the throughput axis.
const _maxThroughput = 260.0;

/// The second scene 4's box frames: around the dip at :27.
const _boxFrom = 26.6;
const _boxTo = 27.6;

/// How far scene 4's view has zoomed in for a [zoom] that runs linearly
/// from 0 to 1.
double _zoomEase(double zoom) =>
    Curves.easeInOutCubic.transform(((zoom * 1.7 - 0.1) / 1.6).clamp(0, 1));

extension DipsChartCanvas on Canvas {
  /// Scene 4's minute chart with its plot at [plot], all at [alpha]: the
  /// axis, its labels, the reconfigurations on the time axis, and BBR and
  /// CUBIC drawn over [draw] of the minute, named as they reach its end.
  /// The labels keep their size whatever room the plot takes.
  ///
  /// [title] fades in the chart's title. Scene 4 also frames one second
  /// in a box ([box], breathing with [breath]), zooms into it ([zoom],
  /// linear from 0 to 1, eased here), and lets the lines step back for
  /// its questions ([asked]). Scene 10 moves the names of the lines from
  /// their end to their start ([namesLeft], from 0 to 1) while the chart
  /// stands at the left of the slide. [pulseOf] swells the mark of a
  /// reconfiguration (by its second of the minute) from 0 to 1, as the
  /// clock's mark swells when it passes.
  void drawDipsChart({
    required SkyLook look,
    required TextStyle text,
    double draw = 1,
    double title = 1,
    double box = 0,
    double breath = 0,
    double zoom = 0,
    double asked = 0,
    double namesLeft = 0,
    double alpha = 1,
    double Function(int mark)? pulseOf,
    Rect plot = dipsPlot,
  }) {
    if (alpha <= 0 || (draw <= 0 && zoom <= 0)) return;
    _DipsChart(
      canvas: this,
      plot: plot,
      look: look,
      text: text,
      draw: draw,
      box: box,
      breath: breath,
      zoomed: _zoomEase(zoom),
      pan: Curves.easeInOutCubic.transform(
        ((zoom * 1.7 - 0.1) / 1.2).clamp(0.0, 1.0),
      ),
      asked: asked,
      namesLeft: namesLeft,
      alpha: alpha,
      pulseOf: pulseOf,
    ).paint(title);
  }
}

/// One frame of the minute chart, with the view as far as it has zoomed.
class _DipsChart {
  _DipsChart({
    required this.canvas,
    required Rect plot,
    required this.look,
    required this.text,
    required this.draw,
    required this.box,
    required this.breath,
    required this.zoomed,
    required double pan,
    required this.asked,
    required this.namesLeft,
    required this.alpha,
    required this.pulseOf,
  }) : _plot = plot,
       span = 60.0 * math.pow((_boxTo - _boxFrom) / 60, zoomed).toDouble(),
       centre = 30 + ((_boxFrom + _boxTo) / 2 - 30) * pan;

  final Canvas canvas;
  final SkyLook look;
  final TextStyle text;
  final double draw;
  final double box;
  final double breath;
  final double zoomed;
  final double asked;
  final double namesLeft;
  final double alpha;
  final double Function(int mark)? pulseOf;

  /// The seconds the view shows, and the second in its middle.
  final double span;
  final double centre;

  final Rect _plot;

  double get _from => centre - span / 2;
  double _x(double second) =>
      _plot.left + (second - _from) / span * _plot.width;
  double _y(double value) =>
      _plot.bottom - value / _maxThroughput * _plot.height;

  Color get _bbrColor => look.shapes[0];
  Color get _cubicColor => look.shapes[4];
  Color get _tickColor => look.shapes[3];

  void paint(double title) {
    // What belongs to the minute view fades as the zoom starts, and the
    // second's own marks come in as it settles.
    final minute = 1 - (zoomed / 0.3).clamp(0.0, 1.0);
    final second = ((zoomed - 0.85) / 0.15).clamp(0.0, 1.0);
    // The axis and its labels come in as the lines start.
    final frame = (draw * 12).clamp(0.0, 1.0);
    final muted = look.ink.withValues(alpha: 0.55 * frame);

    canvas.drawLine(
      _plot.bottomLeft,
      _plot.bottomRight,
      Paint()
        ..color = look.ink.withValues(alpha: 0.25 * frame * alpha)
        ..strokeWidth = 3,
    );
    // The questions take the top once they come in.
    _text(
      "Throughput",
      muted.withValues(alpha: muted.a * (1 - asked)),
      26,
      Offset(_plot.left, _plot.top - 30),
    );
    if (title > 0 && minute > 0) {
      _text(
        "Earlier studies",
        look.ink.withValues(alpha: title * minute),
        30,
        Offset(_plot.left, _plot.top - 80),
      );
    }
    if (minute > 0) {
      final scale = look.ink.withValues(alpha: 0.28 * minute * frame);
      _text(
        "0 s",
        scale,
        22,
        _plot.bottomLeft + const Offset(0, 40),
        centred: true,
      );
      _text(
        "60 s",
        scale,
        22,
        _plot.bottomRight + const Offset(0, 40),
        centred: true,
      );
    }

    // The reconfigurations on the time axis, each coming in as the lines
    // reach it.
    canvas
      ..save()
      ..clipRect(Rect.fromLTRB(_plot.left - 40, 0, _plot.right + 40, 1080));
    for (final mark in reconfigurations) {
      final shown = ((draw * 60 - mark) / 1.5).clamp(0.0, 1.0);
      if (shown <= 0) continue;
      final at = Offset(_x(mark.toDouble()), _plot.bottom);
      final pulse = (pulseOf?.call(mark) ?? 0).clamp(0.0, 1.0);
      canvas.drawCircle(
        at,
        (10 + 9 * pulse) * shown,
        Paint()..color = _tickColor.withValues(alpha: shown * alpha),
      );
      _text(
        ":$mark",
        look.ink.withValues(alpha: shown),
        24,
        at + const Offset(0, 40),
        centred: true,
      );
    }
    canvas.restore();
    if (second > 0) {
      _text(
        "one second, one sample",
        look.ink.withValues(alpha: 0.6 * second),
        26,
        Offset(_plot.center.dx, _plot.bottom + 90),
        centred: true,
      );
    }

    // The two lines: solid over the minute, dotted inside the second,
    // where nothing between the samples was measured.
    final fade = 1 - 0.55 * asked;
    final ends = <double>[];
    for (final (values, color) in [(_bbr, _bbrColor), (_cubic, _cubicColor)]) {
      ends.add(_line(values, color, fade, second));
    }
    // The names fade in as the lines reach their end, and cross over to
    // where the lines start as [namesLeft] goes to 1.
    final named = ((draw - 0.95) / 0.05).clamp(0.0, 1.0) * minute;
    if (named > 0) {
      for (final (index, (name, values, color)) in [
        ("BBR", _bbr, _bbrColor),
        ("CUBIC", _cubic, _cubicColor),
      ].indexed) {
        final style = text.copyWith(fontSize: 30);
        final right = named * (1 - namesLeft);
        final left = named * namesLeft;
        canvas
          ..drawText(
            name,
            style.copyWith(color: color.withValues(alpha: right * alpha)),
            Offset(_plot.right + 20, ends[index]),
          )
          ..drawText(
            name,
            style.copyWith(color: color.withValues(alpha: left * alpha)),
            Offset(_plot.left - 20, _y(values[math.max(0, _from.floor())])),
            anchor: Alignment.centerRight,
          );
      }
    }

    _box();
  }

  /// One series as a line, drawn up to [draw] of the minute, and its
  /// samples as dots once [second] shows the zoomed in second. Returns where
  /// its last sample sits.
  double _line(List<double> values, Color color, double fade, double second) {
    final end = draw * 60;
    final first = math.max(0, _from.floor() - 1);
    final last = math.min(60, (_from + span).ceil() + 1);
    final points = <Offset>[];
    for (var index = first; index <= last && index <= end; index++) {
      points.add(Offset(_x(index.toDouble()), _y(values[index])));
    }
    if (end < last && end >= first) {
      final index = end.floor();
      final value =
          values[index] +
          (values[math.min(60, index + 1)] - values[index]) * (end - index);
      points.add(Offset(_x(end), _y(value)));
    }
    canvas
      ..save()
      ..clipRect(
        Rect.fromLTRB(_plot.left, _plot.top - 40, _plot.right, _plot.bottom),
      );
    if (points.length > 1) {
      final path = Path()..addPolygon(points, false);
      if (second < 1) {
        canvas.drawPath(
          path,
          Paint()
            ..color = color.withValues(alpha: fade * (1 - second) * alpha)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 6
            ..strokeJoin = StrokeJoin.round
            ..strokeCap = StrokeCap.round,
        );
      }
      if (second > 0) {
        final dot = Paint()
          ..color = color.withValues(alpha: fade * second * alpha);
        for (final metric in path.computeMetrics()) {
          for (var along = 0.0; along < metric.length; along += 18) {
            final at = metric.getTangentForOffset(along)!.position;
            if (at.dx < _plot.left - 10 || at.dx > _plot.right + 10) continue;
            canvas.drawCircle(at, 3.2, dot);
          }
        }
        for (var index = first; index <= last; index++) {
          canvas.drawCircle(
            Offset(_x(index.toDouble()), _y(values[index])),
            11,
            dot,
          );
        }
      }
    }
    canvas.restore();
    return _y(values[60]);
  }

  /// The box around one second: it breathes while the presenter waits, and
  /// fades once the zoom carries the view inside it.
  void _box() {
    final shown = box * (1 - ((zoomed - 0.25) / 0.3).clamp(0.0, 1.0));
    if (shown <= 0) return;
    final left = _x(_boxFrom);
    final right = _x(_boxTo);
    final width = math.max(28.0, right - left);
    final frame = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset((left + right) / 2, _plot.center.dy),
        width: width,
        height: _plot.height + 20,
      ),
      const Radius.circular(10),
    );
    final still = 1 - (zoomed / 0.2).clamp(0.0, 1.0);
    canvas
      ..drawRRect(
        frame,
        Paint()
          ..color = _tickColor.withValues(
            alpha: 0.22 * breath * still * shown * alpha,
          )
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5 + 16 * breath,
      )
      ..drawRRect(
        frame,
        Paint()
          ..color = _tickColor.withValues(alpha: shown * alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5,
      );
    _text(
      "1 s",
      _tickColor.withValues(alpha: shown * still),
      26,
      Offset(frame.center.dx, frame.top - 30),
      centred: true,
    );
  }

  /// Draws [label] centred on [at] from top to bottom, and from left to
  /// right too when [centred], at [alpha].
  void _text(
    String label,
    Color color,
    double size,
    Offset at, {
    bool centred = false,
  }) {
    canvas.drawText(
      label,
      text.copyWith(
        color: color.withValues(alpha: color.a * alpha),
        fontSize: size,
      ),
      at,
      anchor: centred ? Alignment.center : Alignment.centerLeft,
    );
  }
}
