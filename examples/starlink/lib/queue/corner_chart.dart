/// The one second chart of scene 6 and the thumbnail it shrinks into: a
/// quiet reminder in the top right corner of the three things the later
/// scenes explain, each ticked off as its scene explains it.
///
/// Using the thumbnail in a later scene:
///
/// * [cornerChartSlot] is where it sits, in slide units (1920 by 1080),
///   flush in the top right corner. A scene that also shows a clock there
///   parks the clock below it, from y = 230 down.
/// * [cornerChartChecks] holds one global signal per marker, from 0 (the
///   numbered ring) to 1 (filled, with a tick). Animate one to tick a
///   marker off: `yield* ref(cornerChartChecks[0](1, 600.ms))`. Signals
///   outlive slides, so a marker ticked in scene 8 stays ticked later.
/// * [CornerChart] paints the thumbnail into its box and watches those
///   signals: `Positioned.fromRect(rect: cornerChartSlot, child: const
///   CornerChart())` in a [Stack] over the whole slide. Painters drawing in
///   sky canvas units call [OneSecondChartCanvas.drawOneSecondChart] with
///   [OneSecondChart.thumbnail] instead.
library;

import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:starlink/queue/one_second.dart";

/// Where the thumbnail sits, in slide units.
const cornerChartSlot = Rect.fromLTWH(1508, 36, 376, 170);

/// How far each marker is ticked off, from 0 to 1, in [OneSecondMark]
/// order.
final cornerChartChecks = [
  for (final mark in OneSecondMark.values)
    Signal.constant(0.0, debugLabel: "corner_check_${mark.number}"),
];

/// The thumbnail of the one second chart, filling its box, with its three
/// markers ticked off as far as [cornerChartChecks] say.
class CornerChart extends ConsumerWidget {
  const CornerChart({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = OneSecondColors.of(context);
    final checks = [for (final check in cornerChartChecks) ref.watch(check)];
    return CustomPaint(
      size: Size.infinite,
      painter: _CornerPainter(colors: colors, checks: checks),
    );
  }
}

class _CornerPainter extends CustomPainter {
  _CornerPainter({required this.colors, required this.checks});

  final OneSecondColors colors;
  final List<double> checks;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawOneSecondChart(
    OneSecondChart.thumbnail(
      rect: Offset.zero & size,
      colors: colors,
      checks: checks,
    ),
  );

  @override
  bool shouldRepaint(_CornerPainter old) =>
      old.colors != colors || !_same(old.checks, checks);
}

bool _same(List<double> a, List<double> b) {
  if (a.length != b.length) return false;
  for (var index = 0; index < a.length; index++) {
    if (a[index] != b[index]) return false;
  }
  return true;
}

/// The colours and type the chart is drawn with, from the slide theme.
@immutable
class OneSecondColors {
  const OneSecondColors({
    required this.download,
    required this.loss,
    required this.mark,
    required this.ink,
    required this.axis,
    required this.expected,
    required this.surface,
    required this.text,
    required this.mono,
  });

  factory OneSecondColors.of(BuildContext context) {
    final slide = context.slide;
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return OneSecondColors(
      download: slide.shape(0),
      loss: slide.shape(4),
      mark: slide.shape(2),
      ink: slide.ink,
      axis: theme.colorScheme.outlineVariant,
      // A night sky swallows a faint blue, so the ghost line is stronger.
      expected: slide.shape(0).withValues(alpha: dark ? 0.45 : 0.28),
      surface: slide.surface,
      text: slide.caption.copyWith(fontWeight: FontWeight.w700),
      mono: slide.code.copyWith(fontWeight: FontWeight.w700),
    );
  }

  /// Rates, and the downlink's delay: blue, the paper's downlink colour.
  final Color download;
  final Color loss;
  final Color mark;
  final Color ink;

  /// The time axes, as in scene 7's live chart.
  final Color axis;

  /// The ghost line of what a normal link would deliver.
  final Color expected;
  final Color surface;
  final TextStyle text;
  final TextStyle mono;

  @override
  bool operator ==(Object other) =>
      other is OneSecondColors &&
      other.download == download &&
      other.loss == loss &&
      other.mark == mark &&
      other.ink == ink &&
      other.axis == axis &&
      other.expected == expected &&
      other.surface == surface &&
      other.text == text &&
      other.mono == mono;

  @override
  int get hashCode => Object.hash(
    download,
    loss,
    mark,
    ink,
    axis,
    expected,
    surface,
    text,
    mono,
  );
}

/// One moment of the one second chart: the rates on the left, delay and
/// loss on the right, each against the second of sending.
///
/// [detail] runs from 0, the thumbnail on its card, to 1, the full chart
/// with its labels; scene 6 shrinks one into the other.
@immutable
class OneSecondChart {
  const OneSecondChart({
    required this.rect,
    required this.colors,
    this.detail = 1,
    this.labels = 1,
    this.sent = 1,
    this.expected = 1,
    this.played = oneSecond,
    this.spike = 1,
    this.marks = const [1, 1, 1],
    this.checks = const [0, 0, 0],
    this.normal = 0,
    this.ghost = 1,
    this.margin = EdgeInsets.zero,
  });

  /// The finished chart as a thumbnail on its card.
  const OneSecondChart.thumbnail({
    required this.rect,
    required this.colors,
    this.checks = const [0, 0, 0],
  }) : detail = 0,
       labels = 0,
       sent = 1,
       expected = 1,
       played = oneSecond,
       spike = 1,
       marks = const [1, 1, 1],
       normal = 0,
       ghost = 1,
       margin = EdgeInsets.zero;

  final Rect rect;
  final OneSecondColors colors;
  final double detail;

  /// How much the line labels and time ticks show, from 0 to 1; they go
  /// before the chart starts to shrink.
  final double labels;

  /// How much of the dashed sent line and of the expected line is drawn,
  /// from 0 to 1, left to right.
  final double sent;
  final double expected;

  /// The send time, in milliseconds, up to which every line is drawn.
  final double played;

  /// How strongly the delay and loss lines show, from 0 to 1: faint while
  /// the climb is the story, full once they are.
  final double spike;

  /// How far each marker has popped in, and how far it is ticked off.
  final List<double> marks;
  final List<double> checks;

  /// How much of a normal link's delay and loss is drawn, from 0 to 1,
  /// left to right, and how strongly they and the expected line show once
  /// Starlink's lines draw over them.
  final double normal;
  final double ghost;

  /// The room the full chart keeps round [room], where its two plots stand
  /// with their names right of them and their time ticks below; the box of
  /// a full chart is [room] grown by it. The chart shrinks this room away
  /// on its way to the thumbnail.
  final EdgeInsets margin;

  /// The room a full chart keeps round [room], which its plots fill: the
  /// sent rate's value left of them, and above them the reach of its
  /// highest marker.
  static EdgeInsets marginAround(Rect room) => EdgeInsets.only(
    left: _valueRoom,
    top: _over * (room.height - _tickRoom) + _ringReach,
  );
}

/// The room left of the full chart's rate plot for the sent rate's value.
const _valueRoom = 130.0;

/// The room under the full chart's plots for their time ticks.
const _tickRoom = 46.0;

/// The radius of a marker's ring on the full chart, its stroke, and how
/// far the ring reaches from its centre.
const _ring = 30.0;
const _ringStroke = 4.0;
const _ringReach = _ring + _ringStroke / 2;

/// How far the highest marker's centre rides above the plots of the full
/// chart, as a share of their height.
final _over = _markAt.values.map((at) => at.$2.$2 - 1).reduce(math.max);

extension OneSecondChartCanvas on Canvas {
  void drawOneSecondChart(OneSecondChart chart) => _ChartPaint(this, chart)();
}

/// Where a marker sits: its panel (0 rates, 1 delay and loss), its send
/// time, and its height as a share of the plot, on the full chart and on
/// the thumbnail, where the plot is too low to hold it above its feature.
const _markAt = {
  OneSecondMark.climb: (0, (140.0, 0.47), (330.0, 0.17)),
  OneSecondMark.spike: (1, (80.0, 0.98), (340.0, 0.86)),
  OneSecondMark.end: (1, (900.0, 1.08), (820.0, 0.86)),
};

class _ChartPaint {
  _ChartPaint(this.canvas, this.chart);

  final Canvas canvas;
  final OneSecondChart chart;

  OneSecondColors get colors => chart.colors;
  double get d => chart.detail;

  double _lerp(double thumbnail, double full) =>
      thumbnail + (full - thumbnail) * d;

  late final double _stroke = _lerp(3, 6);
  late final List<Rect> _plots = _layout();

  /// The chart's box without the full chart's room round its plots, as
  /// far as that room has not yet shrunk away: the thumbnail's card.
  late final Rect _room = (chart.margin * d).deflateRect(chart.rect);

  List<Rect> _layout() {
    // The thumbnail keeps its card's padding round the plots.
    final inner = _room.deflate(_lerp(18, 0));
    final gap = inner.width * _lerp(0.08, 0.06);
    final labels = inner.width * 0.085 * d;
    final panel = (inner.width - gap) / 2;
    final ticks = _tickRoom * d;
    final top = inner.top + _lerp(4, 0);
    return [
      for (var index = 0; index < 2; index++)
        Rect.fromLTRB(
          inner.left + index * (panel + gap),
          top,
          inner.left + index * (panel + gap) + panel - labels,
          inner.bottom - ticks,
        ),
    ];
  }

  double _x(Rect plot, double ms) => plot.left + ms / oneSecond * plot.width;
  double _y(Rect plot, double share) => plot.bottom - share * plot.height;
  double _rateY(double mbps) => _y(_plots[0], mbps / rateTop);

  void call() {
    _card();
    for (final plot in _plots) {
      canvas.drawLine(
        plot.bottomLeft,
        plot.bottomRight,
        Paint()
          ..color = colors.axis
          ..strokeWidth = _lerp(2, 3)
          ..strokeCap = StrokeCap.round,
      );
      _ticks(plot);
    }
    _rates();
    _normal();
    _delayAndLoss();
    for (final mark in OneSecondMark.values) {
      _mark(mark);
    }
  }

  /// The thumbnail's card, which fades in as the chart shrinks onto it.
  void _card() {
    if (d >= 1) return;
    canvas.drawRRect(
      RRect.fromRectAndRadius(_room, const Radius.circular(24)),
      Paint()..color = colors.surface.withValues(alpha: 1 - d),
    );
  }

  void _ticks(Rect plot) {
    if (d <= 0 || chart.labels <= 0) return;
    final color = colors.ink.withValues(alpha: 0.5 * d * chart.labels);
    _text("0", color, 22, Offset(plot.left, plot.bottom + 28), mono: true);
    _text("1 s", color, 22, Offset(plot.right, plot.bottom + 28), mono: true);
  }

  /// A ghost line's opacity: [faint] once Starlink's lines show, and full
  /// while the normal link is the point on the full chart.
  double _ghostly(double faint) => faint + (1 - faint) * chart.ghost * d;

  void _rates() {
    final plot = _plots[0];
    final blue = colors.download;
    if (chart.expected > 0) {
      final y = _rateY(expectedAt(0));
      _series(
        plot,
        Path()
          ..moveTo(plot.left, y)
          ..lineTo(plot.left + plot.width * chart.expected, y),
        colors.expected.withValues(
          // While a normal link is the point it shows as strongly as its
          // delay and loss; once Starlink's lines come it turns faint.
          alpha:
              math.min(1, chart.expected * 3) *
              _ghostly(colors.expected.a * (0.5 + 0.5 * chart.ghost)),
        ),
        name: "normal link",
      );
      final shown = ((chart.expected - 0.7) / 0.3).clamp(0.0, 1.0);
      _label(
        "normal link",
        blue.withValues(alpha: shown * chart.ghost),
        plot.right,
        y,
      );
    }
    if (chart.sent > 0) {
      final y = _rateY(sentRate);
      _series(
        plot,
        Path()
          ..moveTo(plot.left, y)
          ..lineTo(plot.left + plot.width * chart.sent, y),
        blue,
        name: "sent",
        dashed: (dash: _lerp(8, 18), gap: _lerp(7, 14)),
      );
      final shown = ((chart.sent - 0.7) / 0.3).clamp(0.0, 1.0);
      _label("sent", blue.withValues(alpha: shown), plot.right, y);
      _text(
        "500 Mbps",
        colors.ink.withValues(alpha: 0.5 * shown * d * chart.labels),
        22,
        Offset(plot.left - 18, y),
        mono: true,
        align: 1,
      );
    }
    if (chart.played > 0) {
      final until = math.min(chart.played, oneSecond);
      final line = _trace(plot, until, (ms) => receivedAt(ms) / rateTop);
      _series(plot, line, blue, name: "received");
      final tip = Offset(_x(plot, until), _rateY(receivedAt(until)));
      _label("received", blue, tip.dx, tip.dy + 38);
    }
  }

  /// A normal link's delay and loss, drawn first, then faint behind
  /// Starlink's.
  void _normal() {
    if (chart.normal <= 0) return;
    final plot = _plots[1];
    final until = oneSecond * chart.normal;
    // The faint lines stay on the full chart only; the thumbnail is the
    // findings alone.
    final alpha = (0.25 + 0.75 * chart.ghost) * d;
    final loss = colors.loss.withValues(alpha: alpha * colors.loss.a);
    final delay = colors.download.withValues(alpha: alpha * colors.download.a);
    _series(plot, _trace(plot, until, normalLossAt), loss, name: "normal loss");
    _series(
      plot,
      _trace(plot, until, normalDelayAt),
      delay,
      name: "normal delay",
    );
    final shown = ((chart.normal - 0.7) / 0.3).clamp(0.0, 1.0) * chart.ghost;
    final x = _x(plot, until);
    _label(
      "delay",
      delay.withValues(alpha: shown),
      x,
      _y(plot, normalDelayAt(until)),
    );
    _label(
      "loss",
      loss.withValues(alpha: shown),
      x,
      _y(plot, normalLossAt(until)),
    );
  }

  void _delayAndLoss() {
    if (chart.spike <= 0 || chart.played <= 0) return;
    final plot = _plots[1];
    final until = math.min(chart.played, oneSecond);
    final strength = chart.spike.clamp(0.0, 1.0);
    final loss = colors.loss.withValues(alpha: strength);
    final delay = colors.download.withValues(alpha: strength);
    _series(plot, _trace(plot, until, lossAt), loss, name: "loss");
    _series(plot, _trace(plot, until, delayAt), delay, name: "delay");
    final delayY = _y(plot, delayAt(until));
    final lossY = _y(plot, lossAt(until));
    final x = _x(plot, until);
    final shown = strength * (chart.played / 30).clamp(0.0, 1.0);
    _label("delay", delay.withValues(alpha: shown), x, delayY);
    // Where the lines cross, the loss label steps aside to the right of
    // the delay label and back, so neither covers the other nor jumps.
    final close = 1 - ((lossY - delayY).abs() - 24) / 20;
    final aside = Curves.easeInOut.transform(close.clamp(0.0, 1.0));
    _label(
      "loss",
      loss.withValues(alpha: shown),
      x + aside * (_width("delay") + 14),
      lossY,
    );
  }

  /// The panel [plot] as a [Plot] whose values span it, with room for the
  /// round ends of its lines.
  Plot _panel(Rect plot) =>
      Plot.around(plot, EdgeInsets.all(_stroke / 2), stroke: _stroke);

  Path _trace(Rect plot, double until, double Function(double ms) share) =>
      _panel(plot).trace(
        0,
        until / oneSecond,
        (across) => share(across * oneSecond),
        step: 4 / oneSecond,
      );

  /// Draws [path] as the data series [name] of the panel [plot].
  void _series(
    Rect plot,
    Path path,
    Color color, {
    required String name,
    ({double dash, double gap})? dashed,
  }) =>
      _panel(plot).drawSeries(canvas, path, color, name: name, dashed: dashed);

  /// A numbered ring that pops in on its feature and, once ticked off,
  /// fills and draws a tick, as scene 7's marker does.
  void _mark(OneSecondMark mark) {
    final shown = chart.marks[mark.index];
    if (shown <= 0) return;
    final (panel, (fullMs, fullShare), (smallMs, smallShare)) = _markAt[mark]!;
    final plot = _plots[panel];
    final center = Offset(
      _x(plot, _lerp(smallMs, fullMs)),
      _y(plot, _lerp(smallShare, fullShare)),
    );
    final check = chart.checks[mark.index].clamp(0.0, 1.0);
    final pop = Curves.easeOutCubic.transform(shown.clamp(0.0, 1.0));
    final pulse = math.sin(math.pi * check);
    final radius = _lerp(20, _ring) * (0.6 + 0.4 * pop) * (1 + .48 * pulse);
    final color = colors.mark.withValues(alpha: pop);
    if (pulse > 0) {
      canvas.drawCircle(
        center,
        radius + 24 * check,
        Paint()
          ..color = colors.mark.withValues(alpha: .64 * pulse)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5 * pulse,
      );
    }
    canvas
      ..drawCircle(
        center,
        radius,
        Paint()..color = colors.surface.withValues(alpha: pop),
      )
      ..drawCircle(
        center,
        radius,
        Paint()..color = colors.mark.withValues(alpha: pop * check),
      )
      ..drawCircle(
        center,
        radius,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = _lerp(2.5, _ringStroke),
      );
    if (check < 0.5) {
      _text(
        "${mark.number}",
        color.withValues(alpha: pop * (1 - check * 2)),
        _lerp(22, 30) * (0.6 + 0.4 * pop),
        center,
        mono: true,
      );
      return;
    }
    final drawn = (check - 0.5) * 2;
    final side = radius * 2;
    final corner = center - Offset(radius, radius);
    final tick = Path()
      ..moveTo(corner.dx + side * 0.3, corner.dy + side * 0.52)
      ..lineTo(corner.dx + side * 0.44, corner.dy + side * 0.66)
      ..lineTo(corner.dx + side * 0.71, corner.dy + side * 0.37);
    final metric = tick.computeMetrics().single;
    canvas.drawPath(
      metric.extractPath(0, metric.length * drawn),
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = _lerp(4, 6) * (1 + .35 * pulse)
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  /// A line's label at its end, in its colour; gone in the thumbnail.
  void _label(String text, Color color, double x, double y) {
    final alpha = color.a * d * chart.labels;
    if (alpha <= 0) return;
    _text(
      text,
      color.withValues(alpha: alpha),
      28,
      Offset(x + 18, y),
      align: 0,
    );
  }

  /// How wide a line label is.
  double _width(String text) =>
      colors.text.copyWith(fontSize: 28).measure(text).width;

  /// Draws [text] centred on [at], or starting at it for [align] 0, or
  /// ending at it for [align] 1.
  void _text(
    String text,
    Color color,
    double size,
    Offset at, {
    bool mono = false,
    double align = 0.5,
  }) {
    if (color.a <= 0) return;
    canvas.drawText(
      text,
      (mono ? colors.mono : colors.text).copyWith(color: color, fontSize: size),
      at,
      anchor: Alignment(align * 2 - 1, 0),
    );
  }
}
