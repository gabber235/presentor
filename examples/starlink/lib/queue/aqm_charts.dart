/// The two charts of the queue management scene as actors below the
/// stage's card: the queue lengths on screen over scene time, and the
/// share of frames with a drop against that length. First the uplink in
/// its orange, then, once the downlink comes, the downlink in its blue.
///
/// The queue chart follows the far queues' rails by itself for as long as
/// it is on stage, and runs its own time while a sender pushes a queue or
/// a rail still moves; a scene shows its marks:
///
/// ```dart
/// yield* ref(aqmQueueChart.enter());
/// ref.set(farUpQueue.traffic, const Growing(until: 40));
/// yield* ref(aqmThousand(1, 900.ms));
/// ```
library;

import "dart:math" as math;
import "dart:ui" show lerpDouble;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:starlink/queue/far_queues.dart";
import "package:starlink/queue/queue_actor.dart";
import "package:starlink/queue/queue_director.dart";
import "package:starlink/queue/queue_state.dart";
import "package:starlink/queue/rate_chart.dart";
import "package:starlink/queue/sky_stage.dart";

// What the audience sees of a queue.
// ---------------------------------------------------------------------------

/// The packets a queue's rail shows at this moment: every tile on it counts
/// [QueueStage.unit] packets, a tile that glides in counts as far as it has
/// faded in, a dropped tile as far as it has not yet fallen away, and a
/// sent tile as far as it still is from the head.
///
/// It is what a chart of the queue follows, so the line rises as tiles
/// land and falls as they leave, never ahead of or behind the rail.
extension on QueueStage {
  double onScreen(AnimationRef ref) {
    var tiles = 0.0;
    for (final tile in sprites) {
      if (ref.read(tile.packet) == 0) continue;
      final ahead = ((ref.read(tile.x) - headSlot) / -headSlot).clamp(0.0, 1.0);
      tiles += ref.read(tile.opacity) * (1 - ref.read(tile.grey)) * ahead;
    }
    return tiles * unit;
  }

  /// The packets the queue holds, which [onScreen] comes to rest at.
  double held(AnimationRef ref) =>
      ref.read(queue).packets.length * unit.toDouble();
}

/// Whether [traffic] still adds packets to [queue], so time on the queue
/// chart runs.
bool _pushes(Traffic traffic, QueueState queue) => switch (traffic) {
  Resting() || Draining() => false,
  Growing(:final until) => queue.packets.length < until,
  Bursting(:final packets) => queue.nextId <= packets,
  Trickling() ||
  Flooding() ||
  Managed() ||
  Steady() ||
  Overflowing() ||
  Sharing() ||
  Sawtooth() => true,
};

/// A queue length over scene seconds, as the samples a chart took of the
/// rail: a point every [step] seconds, and the last one where the line
/// ends now.
@immutable
class Trace {
  const Trace([this.points = const []]);

  /// Scene second and packets, oldest first.
  final List<Offset> points;

  /// Seconds between two kept samples.
  static const step = 1 / 30;

  bool get isEmpty => points.isEmpty;

  /// This trace with a sample of [packets] at scene second [at]. The last
  /// sample moves along until it is [step] past the one before, so the
  /// line always ends at the newest value.
  Trace add(double at, double packets) {
    final n = points.length;
    if (n > 0 && points.last.dx == at && points.last.dy == packets) {
      return this;
    }
    final keep = n >= 2 && at - points[n - 2].dx < step ? n - 1 : n;
    return Trace([...points.take(keep), Offset(at, packets)]);
  }

  /// The packets at scene second [at], between the samples around it.
  double valueAt(double at) {
    if (points.isEmpty) return 0;
    if (at <= points.first.dx) return points.first.dy;
    if (at >= points.last.dx) return points.last.dy;
    var low = 0;
    var high = points.length - 1;
    while (high - low > 1) {
      final mid = (low + high) ~/ 2;
      if (points[mid].dx <= at) {
        low = mid;
      } else {
        high = mid;
      }
    }
    final a = points[low];
    final b = points[high];
    return lerpDouble(a.dy, b.dy, (at - a.dx) / (b.dx - a.dx))!;
  }
}

// ---------------------------------------------------------------------------
// The charts.
// ---------------------------------------------------------------------------

/// Scene seconds, which both charts follow. They run while a sender pushes
/// a queue or a rail still moves, so a pause in the talk never shows as a
/// flat queue.
final aqmTime = ClockSignal(debugLabel: "aqm_time");

/// The uplink and downlink as the charts sampled them.
final aqmUpTrace = Signal.constant(const Trace(), debugLabel: "aqm_up_trace");
final aqmDownTrace = Signal.constant(
  const Trace(),
  debugLabel: "aqm_down_trace",
);

/// How far the 1,000 and 500 levels show.
final aqmThousand = Signal.constant(0.0, debugLabel: "aqm_thousand");
final aqmHalf = Signal.constant(0.0, debugLabel: "aqm_half");

/// Where the ghost leaves the uplink's line, and how far it has drawn in.
final aqmGhostFrom = Signal.constant(Offset.zero, debugLabel: "aqm_ghost_at");
final aqmGhost = Signal.constant(0.0, debugLabel: "aqm_ghost");

/// How far the queue chart has zoomed in from 2,000 packets to 1,200.
final aqmChartZoom = Signal.constant(0.0, debugLabel: "aqm_chart_zoom");

/// How far the uplink's drop curve has drawn and its dot shows.
final aqmUpCurve = Signal.constant(0.0, debugLabel: "aqm_up_curve");
final aqmUpDot = Signal.constant(0.0, debugLabel: "aqm_up_dot");

/// How far the charts have turned to the downlink: the uplink's graphs
/// fade back, the queue chart grows to 1,600 packets with the downlink's
/// full mark, and the drop chart's axis widens from 500 to 1,500.
final aqmToDownlink = Signal.constant(0.0, debugLabel: "aqm_to_down");

/// How visible the uplink's graphs are; they fade back with the uplink.
final aqmUpGraphs = Signal.constant(1.0, debugLabel: "aqm_up_graphs");

/// How far the downlink's drop curve has drawn and its dot shows.
final aqmDownCurve = Signal.constant(0.0, debugLabel: "aqm_down_curve");
final aqmDownDot = Signal.constant(0.0, debugLabel: "aqm_down_dot");

/// The room below the card that the two charts share.
final _width = SkyZoom.pairRight - SkyZoom.pairPlot.left;

/// Room right of the queue chart's plot, as scene 7's rate chart keeps it.
const _labelRoom = 300.0;

Rect _plotAt(double low, double right) => Rect.fromLTRB(
  SkyZoom.pairPlot.left,
  SkyZoom.pairPlot.top - 100 + 130 * low,
  right,
  SkyZoom.pairPlot.bottom,
);

EdgeInsets _queueMargin([double zoom = 0]) =>
    RateChart.room(labelRoom: _labelRoom - (_labelRoom - 150) * zoom);

/// Where the queue chart stands alone below the card, [low] from 0 under
/// a card of one queue to 1 under a card grown for two.
Rect aqmChartsAt(double low) =>
    Plot.around(_plotAt(low, SkyZoom.pairPlot.right), _queueMargin()).box;

/// Where the queue chart stands beside the drop chart.
Rect aqmQueueChartAt(double low) => Plot.around(
  _plotAt(low, SkyZoom.pairPlot.left + _width * 0.58 - _labelRoom),
  _queueMargin(),
).box;

/// Where the drop chart stands, level with the queue chart.
Rect aqmDropChartAt(double low) => Plot.around(
  Rect.fromLTRB(
    SkyZoom.pairRight - _width * 0.34,
    aqmChartsAt(low).top + _dropMargin.top,
    SkyZoom.pairRight - _dropMargin.right,
    SkyZoom.pairPlot.bottom,
  ),
  _dropMargin,
).box;

/// The queue lengths over scene time. It samples the rails while it is on
/// stage: the uplink from the start, the downlink once its first tile
/// shows.
final aqmQueueChart = BoxActor(
  "queue chart",
  Place.rect(aqmChartsAt(1)),
  (context) => const _QueueChart(),
  clocks: [aqmTime],
  behaviour: (ref) sync* {
    while (true) {
      final time = ref.read(aqmTime);
      final up = farUplink.onScreen(ref);
      final down = farDownlink.onScreen(ref);
      ref.set(aqmUpTrace, ref.read(aqmUpTrace).add(time, up));
      final downs = ref.read(aqmDownTrace);
      if (!downs.isEmpty || down > 0) {
        ref.set(aqmDownTrace, downs.add(time, down));
      }
      final pushed =
          _pushes(ref.read(farUpQueue.traffic), ref.read(farUplink.queue)) ||
          _pushes(ref.read(farDownQueue.traffic), ref.read(farDownlink.queue));
      final moving = up != farUplink.held(ref) || down != farDownlink.held(ref);
      ref.set(aqmTime.speed, pushed || moving ? 1.0 : 0.0);
      yield const EmptyPerformer();
    }
  },
);

/// The share of frames with a drop against queue length.
final aqmDropChart = BoxActor(
  "drop chart",
  Place.rect(aqmDropChartAt(0)),
  (context) => const _DropChart(),
);

/// Whether the uplink's line has caught up with a queue that holds still.
bool aqmChartRests(AnimationRef ref) =>
    farUplink.onScreen(ref) == farUplink.held(ref) &&
    ref.read(aqmUpTrace).valueAt(ref.read(aqmTime)) == farUplink.held(ref);

/// The share of frames with a drop at an uplink queue of [packets], after
/// the paper's Figure 7 (UDP, UL): rising over the first 250 packets to
/// about 63 %, then flat.
double upDropShare(double packets) {
  const top = 0.63;
  const slope = top / 250;
  const knee = 200.0;
  const width = 100.0;
  if (packets <= knee) return slope * math.max(packets, 0);
  if (packets >= knee + width) return top;
  final into = packets - knee;
  return slope * (knee + into - into * into / (2 * width));
}

/// The share of frames with a drop at a downlink queue of [packets]: the
/// odd drop while it fills, rising steeply over its last 400 packets
/// before it is full at 1,500. Drawn after the paper's finding that the
/// downlink lets its queue come close to full; the shape is illustrative.
double downDropShare(double packets) {
  final p = packets.clamp(0.0, 1500.0);
  if (p <= 1100) return 0.03 + 0.05 * p / 1100;
  final into = (p - 1100) / 400;
  return 0.08 + 0.42 * into * into;
}

const _top = 2000.0;
const _zoomed = 1200.0;

/// The top once the downlink shows, above its 1,500.
const _downTop = 1600.0;

/// Scene seconds across the queue chart's width.
const _window = 40.0;

class _QueueChart extends ConsumerWidget {
  const _QueueChart();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final slide = context.slide;
    final zoom = ref.watch(aqmChartZoom);
    return CustomPaint(
      size: Size.infinite,
      painter: _QueueChartPainter(
        now: ref.watch(aqmTime),
        up: ref.watch(aqmUpTrace),
        down: ref.watch(aqmDownTrace),
        ghostFrom: ref.watch(aqmGhostFrom),
        ghost: ref.watch(aqmGhost) * (1 - zoom),
        thousand: ref.watch(aqmThousand),
        half: ref.watch(aqmHalf),
        zoom: zoom,
        toDown: ref.watch(aqmToDownlink),
        upOpacity: ref.watch(aqmUpGraphs),
        upColor: slide.shape(4),
        downColor: slide.shape(0),
        axis: Theme.of(context).colorScheme.outlineVariant,
        muted: slide.muted,
        label: slide.caption.copyWith(
          fontSize: 28,
          fontWeight: FontWeight.w700,
        ),
        code: slide.code.copyWith(fontSize: 22, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _QueueChartPainter extends CustomPainter {
  _QueueChartPainter({
    required this.now,
    required this.up,
    required this.down,
    required this.ghostFrom,
    required this.ghost,
    required this.thousand,
    required this.half,
    required this.zoom,
    required this.toDown,
    required this.upOpacity,
    required this.upColor,
    required this.downColor,
    required this.axis,
    required this.muted,
    required this.label,
    required this.code,
  });

  final double now;
  final Trace up;
  final Trace down;
  final Offset ghostFrom;
  final double ghost;
  final double thousand;
  final double half;
  final double zoom;
  final double toDown;
  final double upOpacity;
  final Color upColor;
  final Color downColor;
  final Color axis;
  final Color muted;
  final TextStyle label;
  final TextStyle code;

  @override
  void paint(Canvas canvas, Size size) {
    final plot = Plot(Offset.zero & size, _queueMargin(zoom))
      ..drawAxis(canvas, axis);
    final area = plot.area;
    final start = math.max(0.0, now - _window * 0.8);
    double x(double at) => plot.x((at - start) / _window);
    final top = lerpDouble(lerpDouble(_top, _zoomed, zoom), _downTop, toDown)!;
    double y(double packets) => plot.y(packets / top);

    _level(canvas, area, y(1000), "1,000", thousand * upOpacity);
    _level(canvas, area, y(500), "500", half * upOpacity);
    _level(canvas, area, y(1500), "full", toDown);

    double above(double packets) => area.bottom - packets / top * area.height;
    if (ghost > 0) _ghost(canvas, plot, x, above);

    if (now <= 0) return;
    // The ghost leaves the uplink's line upwards; its name steps down.
    _line(canvas, plot, up, x, y, "upload", upColor, upOpacity, 26 * ghost);
    _line(canvas, plot, down, x, y, "download", downColor, toDown, 0);
  }

  /// [trace] from the chart's left edge to now, named by [name] at its end.
  void _line(
    Canvas canvas,
    Plot plot,
    Trace trace,
    double Function(double) x,
    double Function(double) y,
    String name,
    Color color,
    double opacity,
    double nameDown,
  ) {
    if (trace.isEmpty || opacity <= 0) return;
    final start = math.max(0.0, now - _window * 0.8);
    final path = Path();
    var first = true;
    for (final point in trace.points) {
      if (point.dx < start - Trace.step) continue;
      final at = Offset(x(math.max(point.dx, start)), y(point.dy));
      first ? path.moveTo(at.dx, at.dy) : path.lineTo(at.dx, at.dy);
      first = false;
    }
    final faded = color.withValues(alpha: color.a * opacity);
    plot.drawSeries(canvas, path, faded, name: name);
    final end = y(trace.valueAt(now));
    if (opacity > .5) {
      final tip = Offset(x(now), end);
      final radius = math.min(13.0, tip.dx - plot.area.left);
      canvas
        ..drawCircle(
          tip,
          radius,
          Paint()..color = faded.withValues(alpha: .18 * opacity),
        )
        ..drawCircle(tip, math.min(6.0, radius), Paint()..color = faded);
    }
    canvas.drawText(
      name,
      label.copyWith(color: faded),
      Offset(x(now) + 16, math.min(end + nameDown, plot.area.bottom - 22)),
    );
  }

  void _level(
    Canvas canvas,
    Rect area,
    double at,
    String name,
    double opacity,
  ) {
    if (opacity <= 0) return;
    final faded = muted.withValues(alpha: muted.a * opacity);
    final dot = Paint()
      ..color = faded
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    for (var x = area.left; x <= area.right; x += 14) {
      canvas.drawLine(Offset(x, at), Offset(x + 0.01, at), dot);
    }
    canvas.drawText(
      name,
      code.copyWith(color: faded),
      Offset(area.right + 16, at),
    );
  }

  /// A dashed line on from where the uplink stood at the pace it grew, up
  /// and out of the plot: a queue that would keep growing.
  void _ghost(
    Canvas canvas,
    Plot plot,
    double Function(double) x,
    double Function(double) y,
  ) {
    final from = Offset(x(ghostFrom.dx), y(ghostFrom.dy));
    final pace = ghostFrom.dy / math.max(ghostFrom.dx, 1);
    final out = ghostFrom.dx + (_top * 1.02 - ghostFrom.dy) / math.max(pace, 1);
    final to = Offset(x(out), y(_top * 1.02));
    final path = Path()
      ..moveTo(from.dx, from.dy)
      ..lineTo(to.dx, to.dy);
    final metric = path.computeMetrics().single;
    final drawn = metric.length * ghost;
    final color = upColor.withValues(alpha: 0.45);
    plot.drawSeries(
      canvas,
      metric.extractPath(0, drawn),
      color,
      name: "growing queue",
      dashed: (dash: 12, gap: 14),
    );
    final tip = metric.getTangentForOffset(drawn);
    if (tip == null || drawn < 30) return;
    canvas.drawArrowHead(
      tip.position,
      tip.vector,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = plot.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_QueueChartPainter old) =>
      old.now != now ||
      !identical(old.up, up) ||
      !identical(old.down, down) ||
      old.ghost != ghost ||
      old.thousand != thousand ||
      old.half != half ||
      old.zoom != zoom ||
      old.toDown != toDown ||
      old.upOpacity != upOpacity ||
      old.ghostFrom != ghostFrom ||
      old.upColor != upColor;
}

class _DropChart extends ConsumerWidget {
  const _DropChart();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final slide = context.slide;
    final time = ref.watch(aqmTime);
    return CustomPaint(
      size: Size.infinite,
      painter: _DropChartPainter(
        toDown: ref.watch(aqmToDownlink),
        upOpacity: ref.watch(aqmUpGraphs),
        upDrawn: ref.watch(aqmUpCurve),
        upDot: ref.watch(aqmUpDot),
        upPackets: ref.watch(aqmUpTrace).valueAt(time),
        downDrawn: ref.watch(aqmDownCurve),
        downDot: ref.watch(aqmDownDot),
        downPackets: ref.watch(aqmDownTrace).valueAt(time),
        upColor: slide.shape(4),
        downColor: slide.shape(0),
        axis: Theme.of(context).colorScheme.outlineVariant,
        surface: slide.surface,
        muted: slide.muted,
        label: slide.caption.copyWith(
          fontSize: 28,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// The queue length at the right end of the drop chart: the uplink's 500,
/// then the downlink's 1,500.
const _upSpan = 500.0;
const _downSpan = 1500.0;

/// Room round the drop curve: above its top, a dot on the left (a queue
/// that empties takes its dot to the left edge), its name right, and its
/// axis caption below.
const _dropMargin = EdgeInsets.fromLTRB(_dotRadius, 33, 110, 48);

/// The radius of a dot on a drop curve, with its ring.
const _dotRadius = 15.0;

class _DropChartPainter extends CustomPainter {
  _DropChartPainter({
    required this.toDown,
    required this.upOpacity,
    required this.upDrawn,
    required this.upDot,
    required this.upPackets,
    required this.downDrawn,
    required this.downDot,
    required this.downPackets,
    required this.upColor,
    required this.downColor,
    required this.axis,
    required this.surface,
    required this.muted,
    required this.label,
  });

  final double toDown;
  final double upOpacity;
  final double upDrawn;
  final double upDot;
  final double upPackets;
  final double downDrawn;
  final double downDot;
  final double downPackets;
  final Color upColor;
  final Color downColor;
  final Color axis;
  final Color surface;
  final Color muted;
  final TextStyle label;

  @override
  void paint(Canvas canvas, Size size) {
    final plot = Plot(Offset.zero & size, _dropMargin)..drawAxis(canvas, axis);
    final span = lerpDouble(
      _upSpan,
      _downSpan,
      Curves.easeInOut.transform(toDown),
    )!;
    final rounded = (span / 100).round() * 100;
    canvas.drawText(
      "queue length to ${rounded == 1500 ? "1,500" : rounded}",
      label.copyWith(
        fontSize: 22,
        color: muted,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      // Under the axis, clear of a curve that ends low.
      plot.area.bottomRight + const Offset(0, 14),
      anchor: Alignment.topRight,
    );
    // While the axis widens the uplink's curve keeps its shape in packets,
    // so it squeezes to the left.
    _curve(
      canvas,
      plot,
      "upload drops",
      span,
      upDropShare,
      upDrawn,
      upPackets,
      upDot,
      upColor,
      upOpacity,
      1 - toDown,
    );
    _curve(
      canvas,
      plot,
      "download drops",
      span,
      downDropShare,
      downDrawn,
      downPackets,
      downDot,
      downColor,
      1,
      downDrawn,
    );
  }

  /// The curve of [share] called [name] drawn in [drawn] of the axis, named
  /// "drops" with [naming] of its opacity, with a dot at [packets] that
  /// shows [dot].
  void _curve(
    Canvas canvas,
    Plot plot,
    String name,
    double span,
    double Function(double) share,
    double drawn,
    double packets,
    double dot,
    Color color,
    double opacity,
    double naming,
  ) {
    if (drawn <= 0 || opacity <= 0) return;
    double up(double across) => share(across * span) / 0.8;
    Offset at(double p) => plot.at(p / span, up(p / span));
    final faded = color.withValues(alpha: color.a * opacity);
    plot.drawSeries(
      canvas,
      plot.trace(0, drawn, up, step: 5 / span),
      faded,
      name: name,
    );
    if (naming > 0) {
      plot.drawNames(canvas, [
        PlotName(
          "drops",
          label.copyWith(color: faded.withValues(alpha: faded.a * naming)),
          at(span * drawn),
        ),
      ]);
    }
    final shown = dot * opacity;
    if (drawn < 1) {
      canvas.drawCircle(at(span * drawn), 6, Paint()..color = faded);
    }
    if (shown <= 0) return;
    final centre = at(packets.clamp(0.0, span * drawn));
    if (dot < 1) {
      canvas.drawCircle(
        centre,
        12 + 19 * dot,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = color.withValues(alpha: (1 - dot) * opacity),
      );
    }
    canvas
      ..drawCircle(
        centre,
        _dotRadius * dot,
        Paint()..color = surface.withValues(alpha: shown),
      )
      ..drawCircle(
        centre,
        11 * dot,
        Paint()..color = color.withValues(alpha: shown),
      );
  }

  @override
  bool shouldRepaint(_DropChartPainter old) =>
      old.toDown != toDown ||
      old.upOpacity != upOpacity ||
      old.upDrawn != upDrawn ||
      old.upDot != upDot ||
      old.upPackets != upPackets ||
      old.downDrawn != downDrawn ||
      old.downDot != downDot ||
      old.downPackets != downPackets ||
      old.upColor != upColor;
}
