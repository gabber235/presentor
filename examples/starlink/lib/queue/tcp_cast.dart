/// The cast of scene 12, what Starlink does to TCP: the two senders at the
/// download queue's entrance, the glows that point at its tap and its
/// rail, CUBIC's loop under the card, the measured rates and the lesson,
/// and the poses they stand in on the stage scene 11 leaves.
///
/// A sender reads its queue: CUBIC goes round its loop while the queue
/// plays [Sawtooth] traffic of its flow, BBR probes while its flow floods
/// the queue. A scene names the traffic; the senders follow:
///
/// ```dart
/// ref.set(reconfigQueue.traffic, const Sawtooth(flow: cubicFlow));
/// yield* ref(tcpLoop.fadeIn(duration: Duration.zero));
/// ```
library;

import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/style.dart";
import "package:starlink/burst/rail_zoom.dart";
import "package:starlink/queue/queue_actor.dart";
import "package:starlink/queue/queue_director.dart";
import "package:starlink/queue/rate_track.dart";
import "package:starlink/queue/reconfig_cast.dart";
import "package:starlink/queue/shared_cast.dart";
import "package:starlink/queue/sky_cast.dart";
import "package:starlink/queue/sky_stage.dart";
import "package:starlink/sky/flight_art.dart";

/// The slide shape colours of the two senders, as in scene 4's chart.
const tcpCubicColor = 4;
const tcpBbrColor = 0;

/// The flows of the two senders' packets, beside scene 11's flows.
const cubicFlow = 2;
const bbrFlow = 3;

/// The download queue's colours while the senders fill it: each sender's
/// flow in its colour, scene 11's packets in the colours of their numbers.
const tcpColours = PacketColours({
  cubicFlow: PacketTint(tcpCubicColor),
  bbrFlow: PacketTint(tcpBbrColor),
});

/// Where the scene's parts sit on the stage at rest, in sky canvas units.
abstract final class TcpAt {
  /// How far the card grows down for the sender under its queue.
  static const grow = 80.0;

  /// The sender at the queue's entrance: where it stands, its speed dial
  /// and its name. Packets come out from behind it.
  static const senderFoot = Offset(505, 548);
  static const senderScale = 0.6;
  static const dial = Offset(505, 602);
  static const dialRadius = 32.0;
  static const name = Offset(505, 664);

  /// The room a sender draws in, with its drop's flash.
  static const sender = Rect.fromLTRB(425, 420, 585, 690);

  /// CUBIC's loop of four steps, under the card, and the room it draws in
  /// with its labels.
  static const cycle = Offset(985, 862);
  static const cycleRadii = Size(230, 88);
  static const loop = Rect.fromLTRB(520, 720, 1450, 1010);

  /// Where the measured chart's rates span, under the card and right of
  /// the clock (see [tcpChart]).
  static const chartPlot = Rect.fromLTRB(470, 743, 1650, 958);

  /// The room round the measured chart's rates: half a name above the top
  /// rate, the round end of a line on the left, the names of the lines on
  /// the right, and the reconfiguration's name under the axis.
  static const chartMargin = EdgeInsets.fromLTRB(3, 15, 170, 70);

  /// The lesson, where the chart was.
  static const lesson = Rect.fromLTWH(470, 760, 1000, 160);

  /// How far scene 11's plane moves while it flies off.
  static const leave = Offset(1500, -160);

  /// The tap and the rail on the queue, which glow while the story points
  /// at them, and how far round them a glow draws.
  static const tap = Rect.fromLTRB(1330, 463, 1522, 543);
  static const rail = Rect.fromLTRB(676, 463, 1226, 543);
  static const glowRoom = 100.0;
}

/// The card grown down to hold the sender under its queue, at rest.
final tcpCard = Rect.fromLTRB(
  SharedAt.card.left,
  SharedAt.card.top,
  SharedAt.card.right,
  SharedAt.card.bottom + TcpAt.grow,
);

/// Where the card's right edge meets the rail at rest, and where it
/// stands once zoomed in: the point the zoom keeps fixed.
const _restEdge = Offset(1530, 503);
const _zoomedEdge = Offset(1850, 640);

/// How much larger the card's contents are drawn once zoomed in: as much
/// as keeps the sender inside the card's left edge.
const _zoomScale = 1.3;

/// Where [point] of the card's contents at rest stands on the stage zoomed
/// in on the queue and its sender: the queue, its sender and the glows on
/// it grow together about the card's right edge on the rail.
Offset _zoomed(Offset point) => _zoomedEdge + (point - _restEdge) * _zoomScale;

Rect _zoomedRect(Rect rect) =>
    Rect.fromPoints(_zoomed(rect.topLeft), _zoomed(rect.bottomRight));

/// The grown card on the stage zoomed in, lowered into the room the plane
/// leaves (see [zoomedCard]).
final _zoomedCard = zoomedCard(tcpCard.shift(stageLowered(1)), 1);

/// The download queue at rest, as scene 11 has it.
final _queue = RailPlace.ofBox(SharedAt.queue, 8);

/// The stage zoomed in on the queue and its sender, the card grown for
/// the sender, while they are all there is to see.
final tcpZoomed = Pose([
  satellite.at(SkyZoom.satellite),
  skyCard.at(Place.rect(_zoomedCard)),
  cardLabel.at(
    const LabelPlace(SkyZoom.label, size: SkyZoom.labelSize).on(_zoomedCard),
  ),
  reconfigQueue.at(
    RailPlace(_zoomed(_queue.head), _queue.pitch * _zoomScale).on(_zoomedCard),
  ),
  for (final actor in _onTheCard)
    actor.at(_placeOn(_zoomedRect(_roomOf(actor)), _zoomedCard)),
]);

/// The stage at rest, the card grown for the sender, with room for CUBIC's
/// loop, the clock and the chart below it.
final tcpGrown = Pose([
  satellite.at(SkyStage.satellite),
  skyCard.at(Place.rect(tcpCard)),
  cardLabel.at(const LabelPlace(SkyStage.label).on(tcpCard)),
  reconfigQueue.at(_queue.on(tcpCard)),
  for (final actor in _onTheCard) actor.at(_placeOn(_roomOf(actor), tcpCard)),
]);

/// What stands on the card beside the queue, and where each draws at rest.
List<BoxActor> get _onTheCard => [
  cubicSender,
  bbrSender,
  tcpTapGlow,
  tcpRailGlow,
];

Rect _roomOf(BoxActor actor) => switch (actor) {
  _ when actor == tcpTapGlow => TcpAt.tap.inflate(TcpAt.glowRoom),
  _ when actor == tcpRailGlow => TcpAt.rail.inflate(TcpAt.glowRoom),
  _ => TcpAt.sender,
};

/// [rect], given on the sky canvas, in the coordinates of [card].
Place _placeOn(Rect rect, Rect card) => Place.rect(rect.shift(-card.topLeft));

/// Scene 11's plane flies off to the right in [duration], climbing gently,
/// after its seat streams have faded, and leaves once it is out of sight.
Choreographer tcpPlaneFliesOff(Duration duration) => [
  sharedPlane.to(
    sharedPlaneAt.shift(TcpAt.leave),
    duration,
    curve: Curves.easeInCubic,
  ),
  sharedPlaneTilt(-0.07, duration, curve: Curves.easeOut),
  sharedSeatStreams.leave(duration: duration * 0.3, curve: Curves.easeIn),
  sharedPlane.leave(duration: Duration.zero).delayed(duration),
].all();

/// A TCP sender at the queue's entrance: a server with its speed [dial]
/// and its name under it, in its colour, drawn in [TcpAt.sender] at the
/// size of its box. It reads its [queue] and plays its part of what the
/// queue gets ([behaviour]).
abstract class TcpSender extends BoxActor {
  TcpSender(
    String name, {
    required this.label,
    required this.colour,
    required this.flow,
    required double dial,
  }) : dial = Signal.constant(dial, debugLabel: "$name dial"),
       flash = Signal.constant(0.0, debugLabel: "$name flash"),
       super(
         name,
         _placeOn(TcpAt.sender, tcpCard),
         (context) => const SizedBox(),
         parent: skyCard,
       );

  /// The name under the server, and its slide shape colour.
  final String label;
  final int colour;

  /// The flow its packets belong to.
  final int flow;

  /// How fast it sends, from 0 to 1, as its speed dial shows it.
  final Signal<double> dial;

  /// How brightly a drop flashes at it, from 0 to 1.
  final Signal<double> flash;

  /// The queue it sends into.
  QueueActor get queue => reconfigQueue;

  /// A drop reaching the sender: a flash, and the dial snapping down to
  /// [low].
  Choreographer backOff(double low, Duration time) => [
    flash(1, time * (1 / 7), curve: Curves.easeOut),
    flash(0, time * (6 / 7), curve: Curves.easeIn).delayed(time * (1 / 7)),
    dial(
      low,
      time * (3 / 7),
      curve: Curves.easeOutCubic,
    ).delayed(time * (1 / 7)),
  ].all();

  @override
  Widget build(BuildContext context) => _SenderView(this);
}

/// The dial of a CUBIC sender at full speed, and after it backs off.
const cubicTop = 0.9;
const cubicLow = 0.4;

/// A loss based sender. While its queue plays [Sawtooth] traffic of its
/// flow, it goes round its loop with the queue: its dial rises once the
/// queue has emptied, the highlight of [tcpLoop] moves on as the queue
/// fills and drops, and it backs off at the drop.
///
/// Guarantees:
///
/// * It plays from its queue's traffic and queue alone; under any other
///   traffic it changes nothing.
/// * [phase] only grows, so the highlight always moves on round the loop,
///   and each move lands on the step the queue is at, also after a jump.
class CubicSender extends TcpSender {
  CubicSender()
    : phase = Signal.constant(3.0, debugLabel: "cubic phase"),
      super(
        "cubic sender",
        label: "CUBIC",
        colour: tcpCubicColor,
        flow: cubicFlow,
        dial: cubicTop,
      );

  /// Where the sender is in its loop: 0 the queue fills, 1 drops, 2 it
  /// slows down, 3 the queue empties, and on round again from 4.
  final Signal<double> phase;

  /// The highlight's move on to [step] of the loop, or none when it is
  /// there.
  Choreographer _toStep(AnimationRef ref, int step) {
    var to = ref.read(phase).round();
    while (to % 4 != step) {
      to++;
    }
    return phase(to.toDouble(), 700.ms, curve: Curves.easeInOut);
  }

  @override
  Iterable<Performer> behaviour(AnimationRef ref) sync* {
    final stage = queue.stage;
    while (true) {
      final traffic = ref.read(queue.traffic);
      bool changed() => ref.read(queue.traffic) != traffic;
      if (traffic is! Sawtooth || traffic.flow != flow) {
        yield* ref.waitUntil(changed);
        continue;
      }
      // The queue has emptied: after a while the sender grows again.
      yield* ref.waitUntil(() => changed() || queue.isEmpty(ref));
      if (changed()) continue;
      yield* ref(
        [
          _toStep(ref, 0),
          dial(cubicTop, 1400.ms, curve: Curves.easeOutCubic),
        ].all().delayed(1200.ms),
      );
      yield* ref.waitUntil(() => changed() || queue.isFull(ref));
      if (changed()) continue;
      final dropped = ref.read(stage.queue).dropped;
      yield* ref(_toStep(ref, 1));
      yield* ref.waitUntil(
        () => changed() || ref.read(stage.queue).dropped > dropped,
      );
      if (changed()) continue;
      yield* ref([_toStep(ref, 2), backOff(cubicLow, 1050.ms)].all());
      yield* ref(_toStep(ref, 3));
    }
  }
}

/// The dial of a BBR sender at rest, and the two speeds it probes between.
const _bbrRest = 0.85;
const _bbrHigh = 0.9;
const _bbrLow = 0.8;

/// A sender that measures the link. While its flow floods its queue, its
/// dial breathes as it probes; otherwise the dial rests.
class BbrSender extends TcpSender {
  BbrSender()
    : super(
        "bbr sender",
        label: "BBR",
        colour: tcpBbrColor,
        flow: bbrFlow,
        dial: _bbrRest,
      );

  @override
  Iterable<Performer> behaviour(AnimationRef ref) sync* {
    while (true) {
      final traffic = ref.read(queue.traffic);
      bool changed() => ref.read(queue.traffic) != traffic;
      if (traffic is Flooding && traffic.flows.contains(flow)) {
        final probing = ref.loop(
          "probe",
          () => [
            dial(_bbrHigh, 1300.ms, curve: Curves.easeInOutSine),
            dial(_bbrLow, 1300.ms, curve: Curves.easeInOutSine),
          ].sequence(),
        );
        yield probing;
        yield* ref.waitUntil(changed);
        ref.cancel(probing);
      } else {
        if (ref.read(dial) != _bbrRest) {
          yield* ref(dial(_bbrRest, 600.ms, curve: Curves.easeInOut));
        }
        yield* ref.waitUntil(changed);
      }
    }
  }
}

/// The two senders.
final cubicSender = CubicSender();
final bbrSender = BbrSender();

/// How far [bbrSender] takes over from [cubicSender] at the entrance: CUBIC
/// sinks away in the first half, BBR rises into its place in the second,
/// both over [duration].
Choreographer tcpHandOver(Duration duration) {
  const down = Offset(0, 24);
  final place = _placeOn(TcpAt.sender, tcpCard);
  return [
    cubicSender.leave(duration: duration, curve: const _Half(first: true)),
    cubicSender.to(
      place.shift(down),
      duration,
      curve: const _Half(first: true),
    ),
    bbrSender.slideIn(
      place,
      duration,
      offset: -down,
      curve: const _Half(first: false),
    ),
  ].all();
}

/// One half of a move that eases in and out as a whole: the first half
/// eases in, the second eases out.
class _Half extends Curve {
  const _Half({required this.first});

  final bool first;

  @override
  double transformInternal(double t) {
    final whole = Curves.easeInOut.transform(t);
    return first
        ? Curves.easeIn.transform((whole * 2).clamp(0.0, 1.0))
        : Curves.easeOut.transform((whole * 2 - 1).clamp(0.0, 1.0));
  }
}

/// A sender as [TcpSender] draws it, in [TcpAt.sender] scaled to its box.
class _SenderView extends ConsumerWidget {
  const _SenderView(this.sender);

  final TcpSender sender;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final slide = context.slide;
    return CustomPaint(
      size: Size.infinite,
      painter: _SenderPainter(
        look: SkyLook.of(context),
        name: slide.caption.copyWith(fontSize: 24, fontWeight: FontWeight.w700),
        label: sender.label,
        color: slide.shape(sender.colour),
        dial: ref.watch(sender.dial),
        flash: ref.watch(sender.flash),
      ),
    );
  }
}

class _SenderPainter extends CustomPainter {
  _SenderPainter({
    required this.look,
    required this.name,
    required this.label,
    required this.color,
    required this.dial,
    required this.flash,
  });

  final SkyLook look;
  final TextStyle name;
  final String label;
  final Color color;
  final double dial;
  final double flash;

  @override
  void paint(Canvas canvas, Size size) {
    const room = TcpAt.sender;
    canvas
      ..save()
      ..scale(size.width / room.width)
      ..translate(-room.left, -room.top);
    final art = FlightArt(look, time: 0, screen: 1);
    const foot = TcpAt.senderFoot;
    // A drop's flash: a soft disc of the sender's colour that swells
    // behind it and fades.
    if (flash > 0) {
      canvas.drawCircle(
        foot - const Offset(0, 44),
        50 + 20 * flash,
        Paint()..color = color.withValues(alpha: 0.35 * flash),
      );
    }
    canvas
      ..save()
      ..translate(foot.dx, foot.dy)
      ..scale(TcpAt.senderScale);
    art.server(canvas, 1);
    canvas
      ..restore()
      ..drawSpeedDial(
        centre: TcpAt.dial,
        radius: TcpAt.dialRadius,
        value: dial,
        color: color,
        ink: look.ink,
      );
    art.text(canvas, label, name.copyWith(color: color), TcpAt.name);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SenderPainter old) =>
      old.look != look ||
      old.name != name ||
      old.label != label ||
      old.color != color ||
      old.dial != dial ||
      old.flash != flash;
}

extension SpeedDialCanvas on Canvas {
  /// A speed dial in the clock's look: a faint arc open at the bottom, the
  /// part up to [value] in [color] and a hand pointing at it.
  void drawSpeedDial({
    required Offset centre,
    required double radius,
    required double value,
    required Color color,
    required Color ink,
  }) {
    const start = math.pi * 0.75;
    const sweep = math.pi * 1.5;
    final dial = Rect.fromCircle(center: centre, radius: radius);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round;
    final shown = value.clamp(0.0, 1.0);
    drawArc(
      dial,
      start,
      sweep,
      false,
      stroke..color = ink.withValues(alpha: 0.22 * ink.a),
    );
    drawArc(
      dial,
      start,
      math.max(0.001, sweep * shown),
      false,
      stroke..color = color,
    );
    final hand = start + sweep * shown;
    final paint = Paint()
      ..color = ink
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round;
    this
      ..drawLine(
        centre,
        centre + Offset(math.cos(hand), math.sin(hand)) * radius * 0.68,
        paint,
      )
      ..drawCircle(centre, 7, paint);
  }
}

/// A highlight round the queue's tap, and one round its rail: a soft halo,
/// a tinted fill and a bold ring that settle from a little wider onto it
/// as the glow comes in. They stand on the card under the queue.
final tcpTapGlow = _glow("tap glow", TcpAt.tap);
final tcpRailGlow = _glow("rail glow", TcpAt.rail);

/// Where [tcpTapGlow] stands round the tap of [reconfigQueue] while that
/// queue is at [rail], given on the sky canvas, on the card at [card].
Place tcpTapGlowAt(RailPlace rail, Rect card) {
  final room = TcpAt.tap.inflate(TcpAt.glowRoom);
  final scale = rail.pitch / _queue.pitch;
  return _placeOn(
    rail.head + (room.topLeft - _queue.head) * scale & room.size * scale,
    card,
  );
}

BoxActor _glow(String name, Rect rect) {
  late final BoxActor glow;
  return glow = BoxActor(
    name,
    _placeOn(rect.inflate(TcpAt.glowRoom), tcpCard),
    (context) => ConsumerBuilder(
      builder: (context, ref) => CustomPaint(
        size: Size.infinite,
        painter: _GlowPainter(
          rect: rect,
          colour: SkyLook.of(context).shapes[3],
          shown: ref.watch(glow.presence),
        ),
      ),
    ),
    parent: skyCard,
    order: -1,
  );
}

class _GlowPainter extends CustomPainter {
  _GlowPainter({required this.rect, required this.colour, required this.shown});

  final Rect rect;
  final Color colour;
  final double shown;

  @override
  void paint(Canvas canvas, Size size) {
    final room = rect.inflate(TcpAt.glowRoom);
    final wider = 24 * (1 - shown);
    final ring = RRect.fromRectAndRadius(
      rect.inflate(6 + wider),
      Radius.circular(rect.height / 2 + 6 + wider),
    );
    canvas
      ..save()
      ..scale(size.width / room.width)
      ..translate(-room.left, -room.top)
      ..drawRRect(
        ring,
        Paint()
          ..color = colour.withValues(alpha: 0.45)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22),
      )
      ..drawRRect(ring, Paint()..color = colour.withValues(alpha: 0.18))
      ..drawRRect(
        ring,
        Paint()
          ..color = colour.withValues(alpha: 0.95)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_GlowPainter old) =>
      old.rect != rect || old.colour != colour || old.shown != shown;
}

/// How far CUBIC's loop has drawn in: its labels one by one, then the
/// arrows round.
final tcpLoopDrawn = Signal.constant(0.0, debugLabel: "tcp_loop_drawn");

/// CUBIC's loop of four steps under the card, joined by arrows, the step
/// [cubicSender] is at lit in CUBIC's colour, as far as [tcpLoopDrawn]
/// says.
final tcpLoop = BoxActor(
  "cubic loop",
  const Place.rect(TcpAt.loop),
  (context) => const _Loop(),
);

/// The loop draws in over [duration] once it is on stage.
Choreographer tcpLoopIn(Duration duration) => [
  tcpLoop.fadeIn(duration: Duration.zero),
  tcpLoopDrawn(1, duration, curve: Curves.linear),
].sequence();

/// The loop undraws over [duration] and leaves.
Choreographer tcpLoopOut(Duration duration) => [
  tcpLoopDrawn(0, duration, curve: Curves.easeIn),
  tcpLoop.leave(duration: Duration.zero),
].sequence();

/// The steps of CUBIC's loop, clockwise from the top.
const _steps = ["queue fills", "drops", "slows down", "queue empties"];

class _Loop extends ConsumerWidget {
  const _Loop();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shown = ref.watch(tcpLoopDrawn);
    if (shown <= 0) return const SizedBox();
    final slide = context.slide;
    return CustomPaint(
      size: Size.infinite,
      painter: _LoopPainter(
        shown: shown,
        phase: ref.watch(cubicSender.phase),
        lit: slide.shape(tcpCubicColor),
        ink: slide.ink,
        muted: slide.muted,
        text: slide.caption.copyWith(fontSize: 26, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _LoopPainter extends CustomPainter {
  _LoopPainter({
    required this.shown,
    required this.phase,
    required this.lit,
    required this.ink,
    required this.muted,
    required this.text,
  });

  final double shown;
  final double phase;
  final Color lit;
  final Color ink;
  final Color muted;
  final TextStyle text;

  static double _angle(double step) => -math.pi / 2 + step * math.pi / 2;

  Offset _on(double angle) => Offset(
    TcpAt.cycle.dx + math.cos(angle) * TcpAt.cycleRadii.width,
    TcpAt.cycle.dy + math.sin(angle) * TcpAt.cycleRadii.height,
  );

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..translate(-TcpAt.loop.left, -TcpAt.loop.top);
    // The labels come in one by one, starting where the sender is now,
    // then the arrows draw round.
    for (var step = 0; step < 4; step++) {
      final order = (step - 3) % 4;
      final appear = ((shown - order * 0.14) / 0.2).clamp(0.0, 1.0);
      if (appear <= 0) continue;
      final away = ((phase - step) % 4 + 4) % 4;
      final near = 1.0 - math.min(1.0, math.min(away, 4 - away));
      final color = Color.lerp(muted, lit, near)!.withValues(alpha: appear);
      // Each label stands clear of the loop, on its own side of it.
      final (anchor, gap) = switch (step) {
        0 => (Alignment.bottomCenter, const Offset(0, -4)),
        1 => (Alignment.centerLeft, const Offset(14, 0)),
        2 => (Alignment.topCenter, const Offset(0, 4)),
        _ => (Alignment.centerRight, const Offset(-14, 0)),
      };
      canvas.drawText(
        _steps[step],
        text.copyWith(color: color),
        _on(_angle(step.toDouble())) + gap + Offset(0, 8 * (1 - appear)),
        anchor: anchor,
      );
    }
    final drawn = ((shown - 0.6) / 0.4).clamp(0.0, 1.0);
    if (drawn > 0) _arrows(canvas, drawn);
    canvas.restore();
  }

  void _arrows(Canvas canvas, double drawn) {
    final paint = Paint()
      ..color = ink.withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    // Each arrow leaves room round the labels at its ends: the side
    // labels sit beside the loop, the top and bottom ones on it.
    for (var step = 0; step < 4; step++) {
      final from = _angle(step + (step.isEven ? 0.3 : 0.12));
      final to = _angle(step + 1 - (step.isEven ? 0.12 : 0.3));
      final end = from + (to - from) * drawn;
      final path = Path()..moveTo(_on(from).dx, _on(from).dy);
      for (var t = 1; t <= 24; t++) {
        final point = _on(from + (end - from) * t / 24);
        path.lineTo(point.dx, point.dy);
      }
      canvas.drawPath(path, paint);
      if (drawn < 1) continue;
      final tip = _on(to);
      final back = _on(to - 0.08);
      final along = (tip - back) / (tip - back).distance;
      canvas.drawArrowHead(tip, along, paint, length: 13, halfWidth: 9);
    }
  }

  @override
  bool shouldRepaint(_LoopPainter old) =>
      old.shown != shown ||
      old.phase != phase ||
      old.lit != lit ||
      old.ink != ink ||
      old.muted != muted ||
      old.text != text;
}

/// How far the measured chart's main lines have drawn, and how far the two
/// careful designs have drawn.
final tcpDraw = Signal.constant(0.0, debugLabel: "tcp_draw");
final tcpFlags = Signal.constant(0.0, debugLabel: "tcp_flags");

/// The paper's measured download rates around a reconfiguration, under
/// the card right of the clock, as far as [tcpDraw] and [tcpFlags] have
/// drawn them.
final tcpChart = BoxActor(
  "measured rates",
  Place.rect(Plot.around(TcpAt.chartPlot, TcpAt.chartMargin).box),
  (context) => const _Chart(),
);

/// The lesson under the card, where the chart was.
final tcpLesson = BoxActor(
  "lesson",
  const Place.rect(TcpAt.lesson),
  (context) => const _LessonView(),
);

/// The words of [tcpLesson] in a headline reveal, whose key words,
/// "doesn't" and "slow down", hold a drifting blue highlight until it
/// turns back to ink in reading order: [tcpLessonReveal] brings the
/// letters in, [tcpLessonDrift] holds the highlight and [tcpLessonInk]
/// takes it away.
const tcpLessonText = "On Starlink, a drop doesn't\nalways mean slow down.";

/// The key words of [tcpLessonText] in reading order: "doesn't", then
/// "slow down".
final tcpLessonKey = LetterRange.union([
  LetterRange.match("doesn't"),
  LetterRange.match("slow down"),
]);

/// One run over the whole lesson in reading order: the second line goes
/// on where the first ends, from soft and grey to sharp ink with a slight
/// rise.
final tcpLessonReveal = LetterRun(
  LetterEffect.focusIn(blur: 0.16) &
      LetterEffect.rise(distance: 0.18) &
      LetterEffect(
        (letter, t) => LetterLook(
          tint: letter.tokens.muted.withValues(alpha: 0.7 * (1 - t)),
        ),
      ).curved(LetterEffect.calm),
  timing: const Stagger(spread: 0.7),
  debugLabel: "tcp lesson reveal",
);

/// The key words in the accent, its hue drifting along them, a sway
/// about once in a hold.
final tcpLessonDrift = LetterLoop(
  LetterEffect.drift(),
  on: tcpLessonKey,
  phase: 0.3,
  period: const Duration(milliseconds: 2400),
  debugLabel: "tcp lesson drift",
);

/// A soft front that turns the key words back to ink in reading order,
/// each letter in one smooth move from its accent to the ink.
final tcpLessonInk = LetterRun(
  LetterEffect.ramp(
    (tokens) => [tokens.ink.withValues(alpha: 0), tokens.ink],
    curve: LetterEffect.calm,
  ),
  on: tcpLessonKey,
  timing: const Sweep(curve: Curves.easeInOutSine, soft: 1.5),
  debugLabel: "tcp lesson ink",
);

final _lesson = LetterTextProperties(
  tcpLessonText,
  tracks: [tcpLessonReveal, tcpLessonDrift, tcpLessonInk],
  debugLabel: "tcp lesson",
);

class _LessonView extends StatelessWidget {
  const _LessonView();

  @override
  Widget build(BuildContext context) {
    final slide = context.slide;
    return Align(
      alignment: Alignment.topLeft,
      child: LetterText(
        properties: _lesson,
        style: slide.body.copyWith(
          fontSize: 60,
          fontWeight: FontWeight.w600,
          color: slide.ink,
          height: 1.25,
        ),
      ),
    );
  }
}

/// The paper's measured download rates around a reconfiguration at second
/// 0, from slow start six seconds before to six seconds after (Figure 12,
/// DL), in Mbps, read off its mean lines:
///
/// * UDP, the link's capacity, climbs to about 290 and holds near 280;
///   it drops to almost nothing at the reconfiguration and is back within
///   about 400 ms;
/// * BBRv1 holds about 230, dips at the reconfiguration and recovers
///   about as fast;
/// * CUBIC peaks near 160 in slow start, decays to about 55 under the
///   AQM's losses and stays near 40 after the reconfiguration;
/// * HyStart leaves slow start early near 70 and settles about 50, then
///   40;
/// * SatPipe holds about 215, stops sending at the reconfiguration and
///   recovers several hundred milliseconds later than BBRv1.
final _capacity = const RateTrack(0)
    .glide(-6, 290, seconds: 0.5, curve: Curves.easeOut)
    .glide(-5.5, 280, seconds: 1)
    .glide(-0.12, 10, seconds: 0.12, curve: Curves.easeIn)
    .glide(0.05, 300, seconds: 1.4, curve: Curves.easeOutCubic)
    .glide(1.6, 285, seconds: 1.5);
final _bbrRate = const RateTrack(0)
    .glide(-6, 222, seconds: 0.9, curve: Curves.easeOut)
    .glide(-5, 235, seconds: 3)
    .glide(-0.08, 15, seconds: 0.1, curve: Curves.easeIn)
    .glide(0.08, 232, seconds: 1.1, curve: Curves.easeOutCubic);
final _cubicRate = const RateTrack(0)
    .glide(-6, 160, seconds: 0.6, curve: Curves.easeOut)
    .glide(-5.4, 55, seconds: 4.9, curve: Curves.easeOutCubic)
    .glide(-0.08, 25, seconds: 0.1, curve: Curves.easeIn)
    .glide(0.08, 42, seconds: 0.6);
final _hyStartRate = const RateTrack(0)
    .glide(-6, 70, seconds: 1.6, curve: Curves.easeOut)
    .glide(-4.2, 50, seconds: 3.5)
    .glide(-0.08, 30, seconds: 0.1, curve: Curves.easeIn)
    .glide(0.1, 40, seconds: 0.5);
final _satPipeRate = const RateTrack(0)
    .glide(-6, 215, seconds: 1, curve: Curves.easeOut)
    .glide(-0.08, 0, seconds: 0.1, curve: Curves.easeIn)
    .glide(0.35, 205, seconds: 1.7, curve: Curves.easeInOut);

/// The chart's seconds either side of the reconfiguration, and its top.
const _span = 6.0;
const _top = 320.0;

/// HyStart's line ends just after the reset, where it would lie on CUBIC.
const _hyStartEnd = 0.15;

/// Where each line of the measured chart, drawn whole, passes at [second]
/// on the canvas, for checks that its names keep clear of every line.
@visibleForTesting
List<Offset> tcpChartLinesAt(double second) {
  final plot = TcpAt.chartPlot;
  final x = plot.left + (second + _span) / (2 * _span) * plot.width;
  return [
    for (final track in [
      _capacity,
      _bbrRate,
      _cubicRate,
      if (second <= _hyStartEnd) _hyStartRate,
      _satPipeRate,
    ])
      Offset(
        x,
        plot.bottom -
            (track.valueAt(second) / _top).clamp(0.0, 1.0) * plot.height,
      ),
  ];
}

/// The width of the chart's lines.
const tcpChartStroke = 6.0;

class _Chart extends ConsumerWidget {
  const _Chart();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final slide = context.slide;
    return CustomPaint(
      size: Size.infinite,
      painter: _ChartPainter(
        drawn: ref.watch(tcpDraw),
        flags: ref.watch(tcpFlags),
        capacity: slide.muted,
        bbr: slide.shape(tcpBbrColor),
        cubic: slide.shape(tcpCubicColor),
        hyStart: slide.shape(1),
        // The sun line is light; its name darkens until it reads.
        hyStartName: slide.readable(
          slide.shape(1),
          on: Theme.of(context).colorScheme.surface,
        ),
        satPipe: slide.shape(2),
        tick: slide.shape(3),
        muted: slide.muted,
        axis: Theme.of(context).colorScheme.outlineVariant,
        label: slide.caption.copyWith(
          fontSize: 28,
          fontWeight: FontWeight.w700,
        ),
        code: slide.code.copyWith(fontSize: 22, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.drawn,
    required this.flags,
    required this.capacity,
    required this.bbr,
    required this.cubic,
    required this.hyStart,
    required this.hyStartName,
    required this.satPipe,
    required this.tick,
    required this.muted,
    required this.axis,
    required this.label,
    required this.code,
  });

  final double drawn;
  final double flags;
  final Color capacity;
  final Color bbr;
  final Color cubic;
  final Color hyStart;
  final Color hyStartName;
  final Color satPipe;
  final Color tick;
  final Color muted;
  final Color axis;
  final TextStyle label;
  final TextStyle code;

  late Plot _plot;

  double _across(double at) => (at + _span) / (2 * _span);
  double _x(double at) => _plot.x(_across(at));
  double _y(double rate) => _plot.y(rate / _top);

  @override
  void paint(Canvas canvas, Size size) {
    _plot = Plot(Offset.zero & size, TcpAt.chartMargin, stroke: tcpChartStroke)
      ..drawAxis(canvas, axis);
    final until = -_span + 2 * _span * drawn;
    _reconfiguration(canvas, until);
    // The two careful designs draw under the main lines, which step back
    // a little while they are the story.
    final back = 1 - 0.25 * Curves.easeInOut.transform(flags.clamp(0.0, 1.0));
    if (flags > 0) {
      final flagUntil = -_span + 2 * _span * flags;
      _line(
        canvas,
        _hyStartRate,
        hyStart,
        math.min(flagUntil, _hyStartEnd),
        name: "HyStart",
      );
      _line(canvas, _satPipeRate, satPipe, flagUntil, name: "SatPipe");
      final named = ((flags - 0.75) / 0.25).clamp(0.0, 1.0);
      // HyStart's line lies under CUBIC's all the way, too close to it for
      // a name between them, so its name sits under it, just after it
      // leaves slow start early, where the line still runs high enough
      // above the axis. SatPipe's sits beside its late climb after the
      // reconfiguration.
      canvas
        ..inspectAs("HyStart")
        ..drawText(
          "HyStart",
          label.copyWith(color: hyStartName.withValues(alpha: named)),
          Offset(_x(-4), _y(30)),
          anchor: Alignment.center,
        )
        ..inspectAs("SatPipe")
        ..drawText(
          "SatPipe",
          label.copyWith(color: satPipe.withValues(alpha: named)),
          Offset(_x(1.55), _y(80)),
        );
    }
    if (drawn <= 0) return;
    final names = <PlotName>[];
    for (final (track, color, name) in [
      (_capacity, capacity, "max"),
      (_bbrRate, bbr, "BBR"),
      (_cubicRate, cubic, "CUBIC"),
    ]) {
      final shade = color.withValues(alpha: back);
      _line(canvas, track, shade, until, name: name);
      names.add(
        PlotName(
          name,
          label.copyWith(color: shade.withValues(alpha: shade.a * _named)),
          Offset(_x(until), _y(track.valueAt(until))),
        ),
      );
    }
    _plot.drawNames(canvas, names);
  }

  /// The names at the line ends come in once the lines have drawn, so
  /// they do not chase the tips through the dip, where they would cross.
  double get _named => ((drawn - 0.85) / 0.15).clamp(0.0, 1.0);

  /// Draws [track] up to [until] in [color] as the chart's series of
  /// [name].
  void _line(
    Canvas canvas,
    RateTrack track,
    Color color,
    double until, {
    required String name,
  }) => _plot.drawSeries(
    canvas,
    _plot.trace(
      0,
      _across(until),
      (across) => track.valueAt(-_span + across * 2 * _span) / _top,
      step: 0.02 / (2 * _span),
    ),
    color,
    // Apart from the name written at it, which is the text itself.
    name: "$name line",
  );

  /// A grape dot on the axis at the reconfiguration, as in scene 10, which
  /// swells in as the lines reach it.
  void _reconfiguration(Canvas canvas, double until) {
    final grow = Curves.easeOut.transform((until / 0.6).clamp(0.0, 1.0));
    if (grow <= 0) return;
    final centre = Offset(_x(0), _plot.area.bottom);
    canvas.drawCircle(centre, 10 * grow, Paint()..color = tick);
    canvas.drawText(
      "reconfiguration",
      code.copyWith(color: muted.withValues(alpha: grow)),
      centre + const Offset(0, 40),
      anchor: Alignment.center,
    );
  }

  @override
  bool shouldRepaint(_ChartPainter old) =>
      old.drawn != drawn ||
      old.flags != flags ||
      old.capacity != capacity ||
      old.bbr != bbr ||
      old.cubic != cubic ||
      old.hyStart != hyStart ||
      old.hyStartName != hyStartName ||
      old.satPipe != satPipe ||
      old.tick != tick ||
      old.muted != muted ||
      old.axis != axis ||
      old.label != label ||
      old.code != code;
}
