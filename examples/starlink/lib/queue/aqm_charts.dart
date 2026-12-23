/// The graphs of the queue management scene as actors: the queue lengths on
/// screen over scene time, on a chart below the stage's card, and the share
/// of frames with a drop at each length, as a hill on each queue's rail.
/// First the uplink in its orange, then, once the downlink comes, the
/// downlink in its blue.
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
import "package:starlink/burst/rail_zoom.dart";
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

/// Scene seconds, which the graphs follow. They run while a sender pushes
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

/// How far the uplink's hill has drawn, from the front of the queue back,
/// and its marker shows.
final aqmUpCurve = Signal.constant(0.0, debugLabel: "aqm_up_curve");
final aqmUpDot = Signal.constant(0.0, debugLabel: "aqm_up_dot");

/// How far the queue chart has turned to the downlink: it grows to 1,600
/// packets with the downlink's full mark.
final aqmToDownlink = Signal.constant(0.0, debugLabel: "aqm_to_down");

/// How visible the uplink's line is; it fades back with the uplink.
final aqmUpGraphs = Signal.constant(1.0, debugLabel: "aqm_up_graphs");

/// How far the downlink's hill has drawn and its marker shows.
final aqmDownCurve = Signal.constant(0.0, debugLabel: "aqm_down_curve");
final aqmDownDot = Signal.constant(0.0, debugLabel: "aqm_down_dot");

/// How often both queues drop, from 1 to nothing at 0: it lowers the hills
/// as the taps open.
final aqmDropping = Signal.constant(1.0, debugLabel: "aqm_dropping");

/// Room right of the queue chart's plot, as scene 7's rate chart keeps it.
const _labelRoom = 300.0;

Rect _plotAt(double low) => Rect.fromLTRB(
  SkyZoom.pairPlot.left,
  SkyZoom.pairPlot.top - 100 + 130 * low,
  SkyZoom.pairPlot.right,
  SkyZoom.pairPlot.bottom,
);

EdgeInsets _queueMargin([double zoom = 0]) =>
    RateChart.room(labelRoom: _labelRoom - (_labelRoom - 150) * zoom);

/// Where the queue chart stands below the card, [low] from 0 under a card
/// of one queue to 1 under a card grown for two.
Rect aqmChartAt(double low) => Plot.around(_plotAt(low), _queueMargin()).box;

/// The queue lengths over scene time. It samples the rails while it is on
/// stage: the uplink from the start, the downlink once its first tile
/// shows.
final aqmQueueChart = BoxActor(
  "queue chart",
  Place.rect(aqmChartAt(1)),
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

/// How often each queue drops a frame at the length it has, as a hill that
/// stands on its rail and follows it.
final aqmUpHill = BoxActor(
  "upload drop hill",
  Place.fill,
  (context) => _DropHill(
    queue: farUpQueue,
    share: upDropShare,
    span: _upSpan,
    drawn: aqmUpCurve,
    dot: aqmUpDot,
    trace: aqmUpTrace,
    color: 4,
  ),
  parent: farUpQueue,
);
final aqmDownHill = BoxActor(
  "download drop hill",
  Place.fill,
  (context) => _DropHill(
    queue: farDownQueue,
    share: downDropShare,
    span: _downSpan,
    drawn: aqmDownCurve,
    dot: aqmDownDot,
    trace: aqmDownTrace,
    color: 0,
  ),
  parent: farDownQueue,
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

/// The packets the hill of the uplink reaches back to, a little past the
/// front its card shows, and those of the full downlink.
const _upSpan = 600.0;
const _downSpan = 1500.0;

/// How high a hill stands per share of frames with a drop, on the canvas.
const _hillScale = 128.0;

/// The share of frames with a drop as a hill on the rail of [queue]: it
/// rises over the slots as [share] rises with the packets that wait there.
/// Dropping less often lowers it. A marker rides it at the back of the
/// queue, so the fuller the queue, the higher it climbs.
class _DropHill extends ConsumerWidget {
  const _DropHill({
    required this.queue,
    required this.share,
    required this.span,
    required this.drawn,
    required this.dot,
    required this.trace,
    required this.color,
  });

  final QueueActor queue;
  final double Function(double packets) share;
  final double span;
  final Signal<double> drawn;
  final Signal<double> dot;
  final Signal<Trace> trace;
  final int color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final slide = context.slide;
    return CustomPaint(
      size: Size.infinite,
      painter: _DropHillPainter(
        name: "${queue.name} drops",
        rail: ref.watch(queue.place),
        unit: queue.stage.unit,
        share: share,
        span: span,
        drawn: ref.watch(drawn),
        dot: ref.watch(dot),
        height: ref.watch(aqmDropping),
        packets: ref.watch(trace).valueAt(ref.watch(aqmTime)),
        color: slide.shape(color),
        surface: slide.surface,
      ),
    );
  }
}

class _DropHillPainter extends CustomPainter {
  _DropHillPainter({
    required this.name,
    required this.rail,
    required this.unit,
    required this.share,
    required this.span,
    required this.drawn,
    required this.dot,
    required this.height,
    required this.packets,
    required this.color,
    required this.surface,
  });

  final String name;
  final RailPlace rail;
  final int unit;
  final double Function(double packets) share;
  final double span;
  final double drawn;
  final double dot;
  final double height;
  final double packets;
  final Color color;
  final Color surface;

  @override
  void paint(Canvas canvas, Size size) {
    if (drawn <= 0) return;
    final foot = rail.head.dy - rail.pitch * 0.62;
    Offset at(double packets) => Offset(
      rail.slotX(packets / unit - 0.5),
      foot - share(packets) * _hillScale * height,
    );
    final reach = span * drawn;
    final ridge = Path()..moveTo(at(0).dx, at(0).dy);
    for (var packets = 5.0; packets < reach; packets += 5) {
      ridge.lineTo(at(packets).dx, at(packets).dy);
    }
    ridge.lineTo(at(reach).dx, at(reach).dy);
    final hill = Path.from(ridge)
      ..lineTo(at(reach).dx, foot)
      ..lineTo(at(0).dx, foot)
      ..close();
    final top = foot - share(span) * _hillScale;
    canvas
      ..inspectAs(name)
      ..drawPath(
        hill,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              color.withValues(alpha: 0.42 * color.a),
              color.withValues(alpha: 0.12 * color.a),
            ],
          ).createShader(Rect.fromLTRB(at(span).dx, top, at(0).dx, foot)),
      )
      ..drawPath(
        ridge,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    if (dot <= 0) return;
    final marker = at(packets.clamp(0.0, reach));
    canvas
      ..drawLine(
        Offset(marker.dx, foot),
        marker,
        Paint()
          ..color = color.withValues(alpha: color.a * dot)
          ..strokeWidth = 4,
      )
      ..drawCircle(marker, 15 * dot, Paint()..color = surface)
      ..drawCircle(marker, 11 * dot, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_DropHillPainter old) =>
      old.rail != rail ||
      old.drawn != drawn ||
      old.dot != dot ||
      old.height != height ||
      old.packets != packets ||
      old.color != color ||
      old.surface != surface;
}
