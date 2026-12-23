import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/style.dart";
import "package:starlink/queue/question_chips.dart";
import "package:starlink/queue/sky_stage.dart";
import "package:starlink/sky/flight_art.dart";
import "package:starlink/sky/path_traffic.dart";
import "package:starlink/sky/probe_traffic.dart";
import "package:starlink/sky/tile_planet.dart";
import "package:starlink/slides/prior_work_slide.dart";
import "package:starlink/sounds.dart";

/// Seconds of stream time; the stream starts early enough that the queue
/// has settled by the time the scene shows it.
final probeTime = ClockSignal(start: 6, debugLabel: "probe_time");

/// How far the black box has grown out of scene 4's second, and how far
/// the two ends, the computer and the server, have come in.
final probeIntro = Signal.constant(0.0, debugLabel: "probe_intro");
final probeEnds = Signal.constant(0.0, debugLabel: "probe_ends");

/// How much of the packet stream shows, from 0 to 1.
final probeStream = Signal.constant(0.0, debugLabel: "probe_stream");

/// The one packet steps 2 and 3 follow: how far it has come from the
/// computer to Starlink, how far from Starlink to the server, and how much
/// of it shows.
final probeHeroOut = Signal.constant(0.0, debugLabel: "probe_hero_out");
final probeHeroIn = Signal.constant(0.0, debugLabel: "probe_hero_in");
final probeHero = Signal.constant(0.0, debugLabel: "probe_hero");

/// The two stamps, linear from 0 to 1 as they land, and the delay bracket
/// between them.
final probeSent = Signal.constant(0.0, debugLabel: "probe_sent");
final probeReceived = Signal.constant(0.0, debugLabel: "probe_received");
final probeBracket = Signal.constant(0.0, debugLabel: "probe_bracket");

/// How far the path has shrunk to its tiny place at the top to make room
/// for the row of arrivals, linear from 0 to 1; the painter eases it.
final probeRoom = Signal.constant(0.0, debugLabel: "probe_room");

/// The row of arrivals, the opened box, and the live chart.
final probeLine = Signal.constant(0.0, debugLabel: "probe_line");
final probeOpen = Signal.constant(0.0, debugLabel: "probe_open");
final probeChart = Signal.constant(0.0, debugLabel: "probe_chart");

/// The three dishes, each linear from 0 to 1 as its pin drops.
final probePins = [
  for (var index = 0; index < 3; index++)
    Signal.constant(0.0, debugLabel: "probe_pin_$index"),
];

/// Scene 5: how the paper sees inside a box it cannot open. Every packet is
/// stamped when it leaves and when it arrives; counting packets in and out
/// gives the queue, and the queue becomes the live chart.
class TimestampSlide extends Slide {
  const TimestampSlide();

  @override
  String get id => "TimestampSlide";

  @override
  String get label => "Timestamp every packet";

  /// Its loops play on between clicks while the presenter talks.
  @override
  bool get movesWhileWaiting => true;

  @override
  bool get hasFooter => false;

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    late final LoopPerformerFactory drift;
    late final LoopPerformerFactory arrivals;
    late final LoopPerformerFactory counting;
    yield* ref.stage("both_ends", (ref) sync* {
      ref.plan(const Duration(seconds: 12));
      ref.say(
        "The problem is, Starlink is a black box. We can't look inside. But the authors do control both ends: a computer behind the dish, and a server in the cloud.",
      );
      // Scene 4's questions stay at the top.
      for (final drop in questionDrops) {
        ref.set(drop, 1.0);
      }
      ref.set(questionSettle, 1.0);
      ref.set(probeTime.speed, 1.0);

      // Scene 4's second gives way to the black box that hides it, and the
      // two ends come in on "both ends".
      yield* ref.beat(
        "introduce_probe",
        1400.ms,
        (time) => probeIntro(1, time, curve: Curves.linear),
        marks: const {"fastest": .35},
        sounds: [Sounds.whoosh.at("fastest")],
      );
      yield* ref.waitFor(2600.ms);
      yield* ref.beat(
        "endpoints",
        1.seconds,
        (time) => probeEnds(1, time, curve: Curves.linear),
        marks: const {"lands": .3},
        sounds: [Sounds.pop.at("lands")],
      );
      yield* ref.beat(
        "start_stream",
        1200.ms,
        (time) => probeStream(0.35, time, curve: Curves.easeInOut),
        marks: const {"fastest": .7},
        sounds: [Sounds.swish.at("fastest")],
      );
    });

    yield* ref.stage("leaves", (ref) sync* {
      ref.plan(const Duration(seconds: 6));
      ref.say("So every packet gets a timestamp when it leaves,");

      yield* ref.beat(
        "isolate_packet",
        600.ms,
        (time) => [
          probeStream(0, time, curve: Curves.easeInOut),
          probeHero(1, time * (2 / 3), curve: Curves.easeOut),
        ].all(),
        marks: const {"lit": .2},
        sounds: [Sounds.click.at("lit")],
      );
      yield* ref.beat(
        "sent_time",
        700.ms,
        (time) => probeSent(1, time, curve: Curves.linear),
        marks: const {"lands": .24},
        sounds: [Sounds.stamp.at("lands")],
      );
      // The stamped packet drifts on towards Starlink until the next click.
      drift = ref.loopScript(
        "drift",
        (ref) => ref(probeHeroOut(0.85, 7.seconds, curve: Curves.linear)),
        times: 1,
      );
      yield drift;
    });

    yield* ref.stage("arrives", (ref) sync* {
      ref.plan(const Duration(seconds: 7));
      ref.say(
        "and another one when it arrives. The difference between the two is the delay.",
      );

      ref.cancel(drift);
      yield* ref.beat(
        "departure",
        400.ms,
        (time) => probeHeroOut(1, time, curve: Curves.easeIn),
        marks: const {"fastest": .6},
        sounds: [Sounds.swish.at("fastest")],
      );
      yield* ref.waitFor(300.ms);
      yield* ref.beat(
        "arrival",
        900.ms,
        (time) => probeHeroIn(1, time, curve: Curves.easeOut),
      );
      yield* ref.beat(
        "received_time",
        700.ms,
        (time) => probeReceived(1, time, curve: Curves.linear),
        marks: const {"lands": .24},
        sounds: [Sounds.stamp.at("lands")],
      );
      yield* ref.beat(
        "delay",
        800.ms,
        (time) => probeBracket(1, time, curve: Curves.easeInOut),
        marks: const {"starts": .12},
        sounds: [Sounds.draw.at("starts")],
      );
    });

    yield* ref.stage("arrivals", (ref) sync* {
      ref.plan(const Duration(seconds: 8));
      ref.say(
        "At the server, we line the packets up as they come in, one after another. And see those gaps? Some packets never show up at all. Those are the ones that got lost.",
      );

      var heard = -1;
      var afterLoss = false;
      arrivals = ref.loopScript("arrivals", (ref) sync* {
        yield* ref.waitUntil(() => ref.read(probeLine) >= .8);
        final now = ref.read(probeTime);
        final probes = probesUntil(now + 12 * probeGap);
        final known = _ProbePainter._known(probes);
        final next = probes
            .where((probe) => probe.id > heard)
            .map((probe) => (probe, known[probe.id] + _Row.push))
            .where((place) => place.$2.isFinite && place.$2 > now - .05)
            .firstOrNull;
        if (next == null) {
          yield* ref.waitFor(250.ms);
          return;
        }
        final (probe, at) = next;
        heard = probe.id;
        // Packets lost in a row leave one gap. It shows as the packet after
        // it lands, and sounds clear of that landing.
        final inGap = afterLoss;
        afterLoss = probe.lost;
        yield* ref.waitUntil(() => ref.read(probeTime) >= at);
        if (!probe.lost) {
          yield ref(
            Beat(
              "land",
              100.ms,
              Choreographer.wait,
              sounds: const [Sounds.arrive],
            ),
          );
          return;
        }
        if (inGap) return;
        yield ref(
          Beat(
            "gap",
            100.ms,
            Choreographer.wait,
            sounds: const [Sounds.missing],
          ).delayed(60.ms),
        );
      });
      yield arrivals;
      // The path shrinks out of the way to the top as the arrivals row comes
      // in big under it; it is the point of this step.
      yield* ref.beat(
        "packet_stream",
        1300.ms,
        (time) => [
          probeHero(0, time * (4 / 13), curve: Curves.easeIn),
          probeSent(0, time * (4 / 13), curve: Curves.easeIn),
          probeReceived(0, time * (4 / 13), curve: Curves.easeIn),
          probeBracket(0, time * (4 / 13), curve: Curves.easeIn),
          probeStream(1, time * (8 / 13), curve: Curves.easeInOut),
          probeRoom(1, time * (11 / 13), curve: Curves.linear),
          probeLine(
            1,
            time * (8 / 13),
            curve: Curves.easeInOut,
          ).delayed(time * (5 / 13)),
        ].all(),
        marks: const {"fastest": .4},
        sounds: [Sounds.whoosh.at("fastest")],
      );
    });

    yield* ref.stage("queue_level", (ref) sync* {
      ref.cancel(arrivals);
      ref.plan(const Duration(seconds: 10));
      ref.say(
        "Now if you count how many packets went in, and how many came out or got lost, you know how full the queue is at any moment.",
      );

      // The box opens and grows big enough to read its queue; the row of
      // arrivals stays under it as the packets going out.
      yield* ref.beat(
        "open_queue",
        1.seconds,
        (time) => probeOpen(1, time, curve: Curves.easeInOut),
        marks: const {"fastest": .5},
        sounds: [Sounds.whoosh.at("fastest")],
      );
      int inQueue() {
        final now = ref.read(probeTime);
        return waitingAt(probeQueue(probesUntil(now)), now);
      }

      // A packet that comes in as another leaves makes the number flicker.
      // Only a step further the way it is going sounds, or one of two back.
      var counted = inQueue();
      var way = -1;
      bool moved() {
        final step = inQueue() - counted;
        return step.sign == way || step.abs() > 1;
      }

      counting = ref.loopScript("counting", (ref) sync* {
        yield* ref.waitUntil(moved);
        final now = inQueue();
        way = (now - counted).sign;
        counted = now;
        yield ref(
          Beat(
            "count",
            100.ms,
            Choreographer.wait,
            sounds: [Sounds.count.on((counted * NotedSound.full / 12).round())],
          ),
        );
      });
      yield counting;
    });

    yield* ref.stage("chart", (ref) sync* {
      ref.cancel(counting);
      ref.plan(const Duration(seconds: 8));
      ref.say(
        "Put all of that together, and you get a chart like this: how full the queue is, moment by moment.",
      );

      // The row of arrivals steps down a little to make room for the chart
      // between it and the box.
      yield* ref.beat(
        "draw_chart",
        1200.ms,
        (time) => probeChart(1, time, curve: Curves.easeInOut),
        marks: const {"starts": .12},
        sounds: [Sounds.draw.at("starts")],
      );
    });

    yield* ref.stage("three_dishes", (ref) sync* {
      ref.plan(const Duration(seconds: 10));
      ref.say(
        "They did this from three dishes, one in Munich and one on each U.S. coast, and ended up with about 400 gigabytes of packet traces.",
      );

      yield* ref.beat(
        "pin_dishes",
        1100.ms,
        (time) => [
          for (final (index, pin) in probePins.indexed)
            [
              Choreographer.wait(time * (250 * index / 1100)),
              pin(1, time * (6 / 11), curve: Curves.linear),
            ].sequence(),
        ].all(),
        marks: {"first": 250 / 1100, "second": 500 / 1100, "third": 750 / 1100},
        sounds: [
          Sounds.pop.at("first"),
          Sounds.pop.at("second"),
          Sounds.pop.at("third"),
        ],
      );
    });
  }

  @override
  Widget build(BuildContext context) => const _Timestamps();
}

class _Timestamps extends ConsumerWidget {
  const _Timestamps();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chart = 1 - (ref.watch(probeIntro) / 0.5).clamp(0.0, 1.0);
    return Stack(
      fit: StackFit.expand,
      children: [
        const TimestampView(),
        if (chart > 0) PriorWorkChart(shown: chart),
        const QuestionChips(),
      ],
    );
  }
}

/// Scene 5's picture as it stands. Scene 6 shows it on its way out:
/// [leave] from 0 to 1 fades all but the box, which becomes scene 6's
/// small queue card.
class TimestampView extends ConsumerWidget {
  const TimestampView({super.key, this.leave = 0});

  final double leave;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final slide = context.slide;
    return CustomPaint(
      size: Size.infinite,
      painter: _ProbePainter(
        look: SkyLook.of(context),
        surface: slide.surface,
        text: slide.caption.copyWith(fontWeight: FontWeight.w700),
        mono: slide.code.copyWith(fontWeight: FontWeight.w700),
        onPacket: slide.textOn(SkyLook.of(context).shapes[4]),
        time: ref.watch(probeTime),
        intro: ref.watch(probeIntro),
        ends: ref.watch(probeEnds),
        leave: leave,
        stream: ref.watch(probeStream),
        heroOut: ref.watch(probeHeroOut),
        heroIn: ref.watch(probeHeroIn),
        hero: ref.watch(probeHero),
        sent: ref.watch(probeSent),
        received: ref.watch(probeReceived),
        bracket: ref.watch(probeBracket),
        room: ref.watch(probeRoom),
        line: ref.watch(probeLine),
        open: ref.watch(probeOpen),
        chart: ref.watch(probeChart),
        pins: [for (final pin in probePins) ref.watch(pin)],
      ),
    );
  }
}

/// The middle of scene 4's zoomed in second, where the box grows from.
final _second = Offset(
  priorPlot.center.dx,
  priorPlot.top + priorPlot.height * 0.58,
);

/// The queue's track inside the opened box: how many packets it holds.
const _queueSlots = 11;

/// Where the live chart of the queue's length lies, in sky canvas units:
/// between the opened box and the row of arrivals, across the row's width.
const _chartPlot = Rect.fromLTRB(200, 490, 1720, 630);

/// Where the row of arrivals lies, in sky canvas units: its middle at
/// height [y], running from [left] to [right], its tiles drawn [scale]
/// times their full size.
///
/// It stands [alone] under the path, and moves down a little and tightens
/// [underChart] once the chart comes in above it.
class _Row {
  const _Row({
    required this.y,
    required this.left,
    required this.right,
    required this.scale,
  });

  /// The row as far as the [chart] has come in, from [alone] (0) to
  /// [underChart] (1).
  factory _Row.at(double chart) {
    if (chart <= 0) return alone;
    if (chart >= 1) return underChart;
    double lerp(double a, double b) => a + (b - a) * chart;
    return _Row(
      y: lerp(alone.y, underChart.y),
      left: lerp(alone.left, underChart.left),
      right: lerp(alone.right, underChart.right),
      scale: lerp(alone.scale, underChart.scale),
    );
  }

  final double y;
  final double left;
  final double right;
  final double scale;

  static const alone = _Row(y: 720, left: 200, right: 1720, scale: 1);
  static const underChart = _Row(y: 770, left: 200, right: 1720, scale: 0.9);

  /// A packet tile's side and corner, and the room one packet takes along
  /// the row.
  double get tile => 84 * scale;
  double get corner => 20 * scale;
  double get pitch => 108 * scale;

  /// Seconds a new arrival takes to push the row one place left, to drop
  /// into its own place, and a lost packet's ghost to fall away.
  static const push = 0.25;
  static const land = 0.4;
  static const fall = 0.8;
}

/// Where the path from the computer through Starlink to the server lies,
/// in sky canvas units: drawn [scale] times its size along the height
/// [y], with the computer at [laptop], the server at [server] and
/// Starlink filling [box].
///
/// It starts [big], filling the slide below the questions, and shrinks
/// into [tiny] at the top as the row of arrivals comes in. Once the box
/// opens it grows into [opened], big enough to read its queue, with the
/// row still under it.
class _Path {
  const _Path({
    required this.scale,
    required this.y,
    required this.laptop,
    required this.server,
    required this.box,
  });

  /// The path as far as it has made [room], from [big] (0) to [tiny] (1),
  /// and as far as the box has [open]ed, from there to [opened].
  factory _Path.at(double room, double open) =>
      _Path.lerp(_Path.lerp(big, tiny, room), opened, open);

  /// The path [t] of the way from [from] to [to].
  factory _Path.lerp(_Path from, _Path to, double t) {
    if (t <= 0) return from;
    if (t >= 1) return to;
    double lerp(double a, double b) => a + (b - a) * t;
    return _Path(
      scale: lerp(from.scale, to.scale),
      y: lerp(from.y, to.y),
      laptop: lerp(from.laptop, to.laptop),
      server: lerp(from.server, to.server),
      box: Rect.lerp(from.box, to.box, t)!,
    );
  }

  final double scale;
  final double y;
  final double laptop;
  final double server;
  final Rect box;

  static const big = _Path(
    scale: 1.6,
    y: 630,
    laptop: 210,
    server: 1710,
    box: Rect.fromLTWH(700, 410, 520, 440),
  );

  static const tiny = _Path(
    scale: 0.75,
    y: 280,
    laptop: 560,
    server: 1360,
    box: Rect.fromLTWH(805, 172, 310, 216),
  );

  static const opened = _Path(
    scale: 0.9,
    y: 320,
    laptop: 330,
    server: 1590,
    box: Rect.fromLTWH(726, 185, 468, 270),
  );

  /// Labels grow less than the drawing, so the big path's words stay in
  /// proportion to the questions above it.
  double get text => 1 + (scale - 1) * 0.6;

  /// Where a packet leaves the computer and arrives at the server.
  double get leave => laptop + 90 * scale;
  double get arrive => server - 90 * scale;

  /// The head of the queue's track inside the opened box, and the room
  /// one packet takes on it.
  double get head => box.right - 52 * scale;
  double get pitch => 38 * scale;
}

/// Seconds of stream the timeline and chart show.
const _window = 8.0;

/// The queue length at the top of the chart.
const _chartTop = 12.0;

/// Seconds between the points of the chart's queue trace.
const _traceStep = 0.05;

class _ProbePainter extends CustomPainter {
  _ProbePainter({
    required this.look,
    required this.surface,
    required this.text,
    required this.mono,
    required this.time,
    required this.intro,
    required this.ends,
    required this.leave,
    required this.stream,
    required this.heroOut,
    required this.heroIn,
    required this.hero,
    required this.sent,
    required this.received,
    required this.bracket,
    required double room,
    required this.line,
    required this.open,
    required this.chart,
    required this.pins,
    required this.onPacket,
  }) : room = Curves.easeInOutCubic.transform(room);

  final SkyLook look;
  final Color surface;
  final TextStyle text;
  final TextStyle mono;

  /// Text on a packet tile.
  final Color onPacket;

  final double time;
  final double intro;
  final double ends;
  final double leave;
  final double stream;
  final double heroOut;
  final double heroIn;
  final double hero;
  final double sent;
  final double received;
  final double bracket;

  /// How far the path has made room, eased.
  final double room;

  /// Where the path lies as far as it has made room and the box opened.
  late final _Path place = _Path.at(
    room,
    Curves.easeInOutCubic.transform(open),
  );

  /// Where the row of arrivals lies as far as the chart has come in.
  late final _Row row = _Row.at(chart);
  final double line;
  final double open;
  final double chart;
  final List<double> pins;

  Color get _packet => look.shapes[4];
  Color get _muted => look.ink.withValues(alpha: 0.55);

  @override
  void paint(Canvas canvas, Size size) {
    final screen = size.width / skyCanvas.width;
    canvas
      ..save()
      ..scale(screen)
      ..drawSky(Offset.zero & skyCanvas, look);
    final art = FlightArt(look, time: time, screen: 1);
    final probes = probesUntil(time);
    final queue = probeQueue(probes);
    // Leaving, everything but the box goes first.
    final stays = 1 - (leave / 0.4).clamp(0.0, 1.0);

    canvas.drawFaded(stays, () {
      canvas.drawFaded(ends, () => _ends(canvas, art));
      _stream(canvas, probes, queue);
      _heroPacket(canvas);
    });
    _box(canvas, probes, queue);
    canvas.drawFaded(stays, () {
      _timeline(canvas, probes, queue);
      _stamps(canvas);
      _pins(canvas);
    });
    canvas.restore();
  }

  /// The two ends the authors control, each sliding in from its side of
  /// the slide, and the dotted path between them.
  void _ends(Canvas canvas, FlightArt art) {
    final away = 80 * (1 - Curves.easeOutCubic.transform(ends));
    final scale = place.scale;
    final labels = place.y + 120 * scale;
    final size = 26 * place.text;
    _path(canvas);
    canvas
      ..save()
      ..translate(-away, 0)
      ..save()
      ..translate(place.laptop, place.y + 50 * scale)
      ..scale(scale);
    art.laptop(canvas, 1);
    canvas.restore();
    canvas.drawText(
      "your computer",
      text.copyWith(color: _muted, fontSize: size),
      Offset(place.laptop, labels),
      anchor: Alignment.center,
    );
    canvas
      ..restore()
      ..save()
      ..translate(away, 0)
      ..save()
      ..translate(place.server, place.y + 75 * scale)
      ..scale(scale);
    art.server(canvas, 1);
    canvas.restore();
    canvas.drawText(
      "server",
      text.copyWith(color: _muted, fontSize: size),
      Offset(place.server, labels),
      anchor: Alignment.center,
    );
    canvas.restore();
  }

  /// The dotted path from the computer into Starlink and on to the server.
  void _path(Canvas canvas) {
    final dot = Paint()..color = look.ink.withValues(alpha: 0.18);
    final scale = place.scale;
    for (final (from, to) in [
      (place.leave - 20 * scale, place.box.left),
      (place.box.right, place.arrive + 20 * scale),
    ]) {
      for (var x = from; x < to; x += 18 * scale) {
        canvas.drawCircle(Offset(x, place.y), 3 * scale, dot);
      }
    }
  }

  void _tile(
    Canvas canvas,
    double x,
    double alpha, {
    Color? color,
    double squash = 1,
  }) {
    if (alpha <= 0) return;
    canvas
      ..save()
      ..translate(x, place.y)
      ..scale(place.scale)
      ..scale(squash, 1 / squash)
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: 30, height: 30),
          const Radius.circular(8),
        ),
        Paint()..color = (color ?? _packet).withValues(alpha: alpha),
      )
      ..restore();
  }

  /// The stream: packets on their way into Starlink and out of it.
  void _stream(Canvas canvas, List<Probe> probes, List<Stay> queue) {
    if (stream <= 0) return;
    final (leave, arrive, box) = (place.leave, place.arrive, place.box);
    for (final probe in probes) {
      if (time < probe.enter) {
        final t = (time - probe.send) / probeTravel;
        _tile(canvas, leave + (box.left - leave) * t, stream);
      } else if (time >= probe.exit && !probe.lost && time < probe.arrive) {
        final t = (time - probe.exit) / probeTravel;
        _tile(canvas, box.right + (arrive - box.right) * t, stream);
      }
    }
  }

  /// Once the box opens, the packets waiting in its queue.
  void _queued(Canvas canvas, List<Probe> probes, List<Stay> queue) {
    if (stream <= 0 || open <= 0) return;
    final lost = {for (final probe in probes) probe.id: probe.lost};
    final (head, box, scale) = (place.head, place.box, place.scale);
    for (final slot in slotsAt(queue, time, slots: _queueSlots)) {
      final dropped = slot.slot < 0 && (lost[slot.id] ?? false);
      final x = head - slot.slot * place.pitch;
      if (x < box.left + 40 * scale) continue;
      _tile(
        canvas,
        dropped ? head : math.min(x, box.right - 20 * scale),
        stream * open * slot.alpha,
        color: dropped ? look.ink.withValues(alpha: 0.3) : null,
      );
    }
  }

  /// The one packet steps 2 and 3 follow; it gives under each stamp.
  void _heroPacket(Canvas canvas) {
    if (hero <= 0) return;
    double squash(double stamp) {
      final t = (stamp - 0.15) / 0.3;
      return t > 0 && t < 1 ? 1 + 0.35 * math.sin(t * math.pi) : 1;
    }

    final inset = 30 * place.scale;
    final (leave, arrive, box) = (place.leave, place.arrive, place.box);
    if (heroIn > 0) {
      final x = box.right - inset + (arrive - box.right + inset) * heroIn;
      _tile(canvas, x, hero, squash: squash(received));
    } else {
      final x = leave + (box.left + inset - leave) * heroOut;
      _tile(canvas, x, hero, squash: squash(sent));
    }
  }

  /// Starlink: a closed dark box, later open with its queue and counter.
  ///
  /// It grows out of the middle of scene 4's second as the scene opens.
  /// Leaving, its insides fade and the card glides into scene 6's small
  /// queue card.
  void _box(Canvas canvas, List<Probe> probes, List<Stay> queue) {
    if (intro <= 0) return;
    final grow = Curves.easeOutCubic.transform(intro);
    final box = place.box;
    canvas.save();
    if (grow < 1) {
      final centre = Offset.lerp(_second, box.center, grow)!;
      canvas
        ..translate(centre.dx, centre.dy)
        ..scale(0.3 + 0.7 * grow)
        ..translate(-box.center.dx, -box.center.dy);
    }
    canvas.drawFaded((intro * 2.5).clamp(0.0, 1.0), () {
      final glide = Curves.easeInOutCubic.transform(
        ((leave - 0.15) / 0.85).clamp(0.0, 1.0),
      );
      final corner = 40 * place.scale;
      final frame = RRect.fromRectAndRadius(
        Rect.lerp(box, SkyStage.smallCard, glide)!,
        Radius.circular(corner + (24 - corner) * glide),
      );
      // A black box in both looks: the ink in light, near black in dark,
      // where a faint outline keeps it apart from the night sky.
      final shut = look.dark
          ? Color.lerp(look.skyTop, Colors.black, 0.6)!
          : look.ink;
      // Opening turns it into a card of the slide look.
      canvas.drawRRect(
        frame,
        Paint()..color = Color.lerp(shut, surface, open)!,
      );
      if (look.dark && open < 1) {
        canvas.drawRRect(
          frame,
          Paint()
            ..color = look.ink.withValues(alpha: 0.12 * (1 - open))
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      }
      canvas.drawFaded(1 - (leave / 0.3).clamp(0.0, 1.0), () {
        _insides(canvas, queue);
        _queued(canvas, probes, queue);
      });
    });
    canvas.restore();
  }

  /// What the box shows inside: a question mark while it is shut, its name,
  /// and once open the queue's track and counter.
  void _insides(Canvas canvas, List<Stay> queue) {
    final (box, y, scale) = (place.box, place.y, place.scale);
    final centre = box.center.dx;
    if (open < 1) {
      canvas.drawText(
        "?",
        text.copyWith(
          color: Colors.white.withValues(alpha: 0.12 * (1 - open)),
          fontSize: 120 * scale,
        ),
        Offset(centre, y + 10 * scale),
        anchor: Alignment.center,
      );
    }
    final labelInk = open < 0.5
        ? Colors.white.withValues(alpha: 0.9 * (1 - open * 2))
        : look.ink.withValues(alpha: 0.7 * (open * 2 - 1));
    canvas.drawText(
      "Starlink",
      text.copyWith(color: labelInk, fontSize: 30 * place.text),
      Offset(centre, box.top + 50 * scale),
      anchor: Alignment.center,
    );
    if (open <= 0) return;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(
          box.left + 30 * scale,
          y - 27 * scale,
          box.right - 30 * scale,
          y + 27 * scale,
        ),
        Radius.circular(16 * scale),
      ),
      Paint()..color = look.ink.withValues(alpha: 0.07 * open),
    );
    canvas.drawText(
      "${waitingAt(queue, time)}",
      mono.copyWith(
        color: look.ink.withValues(alpha: open),
        fontSize: 64 * scale,
      ),
      Offset(centre, box.bottom - 82 * scale),
      anchor: Alignment.center,
    );
    canvas.drawText(
      "in the queue",
      text.copyWith(
        color: _muted.withValues(alpha: 0.55 * open),
        fontSize: 22 * place.text,
      ),
      Offset(centre, box.bottom - 28 * scale),
      anchor: Alignment.center,
    );
  }

  /// The row of arrivals; once the chart comes in, the queue's length
  /// traced above it.
  ///
  /// The row holds the numbered packets the server lines up as they come
  /// in: each new one drops into place at the right and pushes the row
  /// left, and a lost one leaves an empty slot with a cross, its ghost
  /// falling away.
  void _timeline(Canvas canvas, List<Probe> probes, List<Stay> queue) {
    if (line <= 0) return;
    final (left, right, y) = (row.left, row.right, row.y);
    final (tile, pitch, scale) = (row.tile, row.pitch, row.scale);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(
          left - 24,
          y - tile / 2 - 18,
          right + 24,
          y + tile / 2 + 18,
        ),
        Radius.circular(tile / 2 + 18),
      ),
      Paint()..color = look.ink.withValues(alpha: 0.06 * line),
    );
    canvas.drawText(
      "arrivals at the server",
      text.copyWith(
        color: look.ink.withValues(alpha: 0.75 * line),
        fontSize: 44 * scale,
      ),
      Offset(left - 8, y - tile / 2 - 70 * scale),
    );
    canvas
      ..save()
      ..clipRect(
        Rect.fromLTRB(left - 12 - tile / 2, 0, right + 12 + tile / 2, 1080),
      );
    final known = _known(probes);
    var newest = -1;
    while (newest + 1 < probes.length && known[newest + 1] <= time) {
      newest++;
    }
    // Every packet the server knows of, newest first: how many places the
    // row has moved left of it, one for every packet lined up after it,
    // eased as each pushes in to make room.
    final slots = <(Probe, double)>[];
    var shift = 0.0;
    for (var index = newest; index >= 0; index--) {
      if (index < newest) {
        shift += Curves.easeOutCubic.transform(
          ((time - known[index + 1]) / _Row.push).clamp(0.0, 1.0),
        );
      }
      final x = right - pitch * (shift + 0.5);
      if (x < left - pitch) break;
      slots.add((probes[index], x));
    }
    // Oldest first, so a packet dropping in lands on top.
    for (final (probe, x) in slots.reversed) {
      final at = Offset(x, y);
      // Slots fade out as they reach the left end of the row.
      final fade = line * ((x - left) / pitch).clamp(0.0, 1.0);
      // A packet drops into its place once the row has made room for it.
      final age = time - known[probe.id] - _Row.push;
      if (probe.lost) {
        _lost(canvas, probe.id, at, age, fade);
      } else {
        _arrival(canvas, probe.id, at, age, fade);
      }
    }
    canvas.restore();
    if (chart > 0) _chart(canvas, queue);
  }

  /// The live chart: the queue's length over the last few seconds, drawn
  /// in from the right above the row of arrivals, over a time axis.
  void _chart(Canvas canvas, List<Stay> queue) {
    const plot = _chartPlot;
    canvas.drawLine(
      plot.bottomLeft,
      plot.bottomRight,
      Paint()
        ..color = look.ink.withValues(alpha: 0.25 * chart)
        ..strokeWidth = 3,
    );
    canvas.drawText(
      "time",
      text.copyWith(
        color: look.ink.withValues(alpha: 0.5 * chart),
        fontSize: 24,
      ),
      plot.bottomRight + const Offset(0, 24),
      anchor: Alignment.centerRight,
    );
    double x(double at) => plot.right - (time - at) / _window * plot.width;
    double y(double length) => plot.bottom - length / _chartTop * plot.height;
    final from = time - _window * chart;
    final trace = Path()..moveTo(x(from), y(_trace(queue, from)));
    for (var k = (from / _traceStep).floor() + 1; k * _traceStep < time; k++) {
      final at = k * _traceStep;
      trace.lineTo(x(at), y(_trace(queue, at)));
    }
    trace.lineTo(x(time), y(_trace(queue, time)));
    canvas.drawPath(
      trace,
      Paint()
        ..color = _packet
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawText(
      "queue",
      text.copyWith(
        color: _packet.withValues(alpha: (chart * 2).clamp(0.0, 1.0)),
        fontSize: 32,
      ),
      Offset(plot.right + 18, y(_trace(queue, time))),
    );
  }

  /// When the server knows of each of [probes]: an arrival as it lands, a
  /// loss once the packet after it lands instead.
  static List<double> _known(List<Probe> probes) {
    final known = List.filled(probes.length, double.infinity);
    var next = double.infinity;
    for (var index = probes.length - 1; index >= 0; index--) {
      final probe = probes[index];
      if (!probe.lost) next = probe.arrive;
      known[index] = next;
    }
    return known;
  }

  /// Packet [id] that arrived [age] seconds ago, at [centre] of the row: a
  /// numbered tile that drops in from above.
  void _arrival(
    Canvas canvas,
    int id,
    Offset centre,
    double age,
    double alpha,
  ) {
    final landed = (age / _Row.land).clamp(0.0, 1.0);
    final shown = alpha * (landed * 3).clamp(0.0, 1.0);
    if (shown <= 0) return;
    final at = centre - Offset(0, 70 * row.scale * (1 - _backOut(landed)));
    canvas
      ..inspectAs("arrival $id")
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: at, width: row.tile, height: row.tile),
          Radius.circular(row.corner),
        ),
        Paint()..color = _packet.withValues(alpha: shown),
      );
    canvas.drawText(
      "$id",
      mono.copyWith(
        color: onPacket.withValues(alpha: shown),
        fontSize: 32 * row.scale,
      ),
      at,
      anchor: Alignment.center,
    );
  }

  /// Packet [id], lost, noticed [age] seconds ago at [centre] of the row:
  /// an empty dashed slot between its neighbours' numbers with a cross
  /// that pops in, a ghost of the packet falling out of it, and the word
  /// "lost" under it.
  void _lost(Canvas canvas, int id, Offset centre, double age, double alpha) {
    if (alpha <= 0 || age < 0) return;
    final miss = look.shapes[3];
    final (size, scale) = (row.tile, row.scale);
    final slot = RRect.fromRectAndRadius(
      Rect.fromCenter(center: centre, width: size, height: size),
      Radius.circular(row.corner),
    );
    canvas
      ..inspectAs("lost slot $id")
      ..drawRRect(slot, Paint()..color = miss.withValues(alpha: 0.1 * alpha))
      ..drawPath(
        (Path()..addRRect(slot)).dashed(dash: 10 * scale, gap: 8 * scale),
        Paint()
          ..color = miss.withValues(alpha: 0.7 * alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3 * scale,
      );
    final fall = (age / _Row.fall).clamp(0.0, 1.0);
    if (fall < 1) {
      final drop = Curves.easeInCubic.transform(fall);
      canvas
        ..save()
        ..translate(centre.dx + 18 * drop, centre.dy + 220 * drop)
        ..rotate(0.5 * drop)
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset.zero, width: size, height: size),
            Radius.circular(row.corner),
          ),
          Paint()..color = _packet.withValues(alpha: alpha * (1 - fall)),
        )
        ..restore();
    }
    // The word comes in as the ghost falls past it.
    final named = alpha * ((fall - 0.3) / 0.5).clamp(0.0, 1.0);
    if (named > 0) {
      canvas.drawText(
        "lost",
        text.copyWith(
          color: miss.withValues(alpha: named),
          fontSize: 34 * scale,
        ),
        centre + Offset(0, size / 2 + 46 * scale),
        anchor: Alignment.center,
      );
    }
    final reach = size * 0.24 * _backOut((age / _Row.land).clamp(0.0, 1.0));
    if (reach <= 0) return;
    final cross = Paint()
      ..color = miss.withValues(alpha: alpha)
      ..strokeWidth = 9 * scale
      ..strokeCap = StrokeCap.round;
    canvas
      ..inspectAs("lost $id")
      ..drawLine(
        centre - Offset(reach, reach),
        centre + Offset(reach, reach),
        cross,
      )
      ..drawLine(
        centre + Offset(reach, -reach),
        centre - Offset(reach, -reach),
        cross,
      );
  }

  /// The traced queue length at [at]: [_smooth] taken on a fixed grid of
  /// times and joined straight between them, so the trace scrolls as one
  /// line instead of being sampled afresh, and shimmering, every frame.
  double _trace(List<Stay> queue, double at) {
    final k = (at / _traceStep).floor();
    final share = at / _traceStep - k;
    final before = _smooth(queue, k * _traceStep);
    if (share == 0) return before;
    return before + (_smooth(queue, (k + 1) * _traceStep) - before) * share;
  }

  /// The queue's length at [at], softened over a few tenths of a second so
  /// the chart reads as a trace rather than a staircase.
  double _smooth(List<Stay> queue, double at) {
    var sum = 0;
    for (var k = 0; k < 8; k++) {
      sum += waitingAt(queue, at - k * 0.06);
    }
    return sum / 8;
  }

  /// The sent and received stamps, and the delay bracket between them.
  void _stamps(Canvas canvas) {
    final scale = place.scale;
    final y = place.y - 110 * scale;
    // Each stamp sits just inside its end of the path, one mirroring the
    // other.
    final sentAt = place.leave + 60 * scale;
    final receivedAt = place.arrive - 60 * scale;
    _stamp(
      canvas,
      "sent",
      "0.000 ms",
      Offset(sentAt, y),
      sent,
      look.beam,
      TileShape.circle,
    );
    _stamp(
      canvas,
      "received",
      "31.200 ms",
      Offset(receivedAt, y),
      received,
      look.land,
      TileShape.diamond,
    );
    if (bracket <= 0) return;
    final top = place.y - 210 * scale;
    final stroke = Paint()
      ..color = look.shapes[3]
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5 * scale
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final reach = sentAt + (receivedAt - sentAt) * bracket;
    final path = Path()
      ..moveTo(sentAt, top + 24 * scale)
      ..lineTo(sentAt, top)
      ..lineTo(reach, top);
    if (bracket >= 1) path.lineTo(receivedAt, top + 24 * scale);
    canvas.drawPath(path, stroke);
    canvas.drawText(
      "delay  31.2 ms",
      text.copyWith(
        color: look.shapes[3].withValues(
          alpha: ((bracket - 0.6) / 0.4).clamp(0.0, 1.0),
        ),
        fontSize: 34 * place.text,
      ),
      Offset((sentAt + receivedAt) / 2, top - 36 * scale),
      anchor: Alignment.center,
    );
  }

  /// A stamp in the slide look: a card with a solid tile mark on its top
  /// right corner, pressed down onto its spot as it lands.
  void _stamp(
    Canvas canvas,
    String name,
    String value,
    Offset at,
    double landed,
    Color mark,
    TileShape shape,
  ) {
    if (landed <= 0) return;
    final scale = place.text * (1.35 + (1 - 1.35) * _backOut(landed * 1.6));
    final alpha = (landed * 4).clamp(0.0, 1.0);
    final valueStyle = mono.copyWith(color: look.ink, fontSize: 32);
    final width = math.max(220.0, valueStyle.measure(value).width + 64);
    const height = 104.0;
    final card = Rect.fromCenter(
      center: Offset.zero,
      width: width,
      height: height,
    );
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..scale(scale)
      ..saveLayer(null, Paint()..color = Colors.black.withValues(alpha: alpha))
      ..drawRRect(
        RRect.fromRectAndRadius(card, const Radius.circular(24)),
        Paint()..color = surface,
      );
    canvas.drawText(
      name,
      text.copyWith(color: _muted, fontSize: 20),
      const Offset(0, -24),
      anchor: Alignment.center,
    );
    canvas.drawText(
      value,
      valueStyle,
      const Offset(0, 16),
      anchor: Alignment.center,
    );
    canvas
      ..drawTile(card.topRight + const Offset(-4, 4), 40, mark, shape: shape)
      ..restore()
      ..restore();
  }

  static const _sites = ["Munich", "US west coast", "US east coast"];

  /// The three dishes the traces come from, as pins that drop in.
  void _pins(Canvas canvas) {
    if (pins.every((pin) => pin <= 0)) return;
    for (final (index, shown) in pins.indexed) {
      if (shown <= 0) continue;
      final x = 380 + 1160 * [0.18, 0.46, 0.76][index];
      final y = 900 + 60 * _backOut(shown);
      final color = look.shapes[[0, 2, 3][index]].withValues(
        alpha: (shown * 3).clamp(0.0, 1.0),
      );
      canvas
        ..drawPath(
          Path()
            ..addArc(
              Rect.fromCircle(center: Offset(x, y - 18), radius: 16),
              math.pi,
              math.pi,
            )
            ..lineTo(x, y + 8)
            ..close(),
          Paint()..color = color,
        )
        ..drawCircle(
          Offset(x, y - 18),
          6,
          Paint()..color = surface.withValues(alpha: color.a),
        );
      canvas.drawText(
        _sites[index],
        text.copyWith(color: look.ink.withValues(alpha: color.a), fontSize: 28),
        Offset(x + 30, y - 12),
      );
    }
    final last = ((pins.last - 0.4) / 0.6).clamp(0.0, 1.0);
    if (last > 0) {
      canvas.drawText(
        "≈ 400 GB of packet traces",
        text.copyWith(
          color: _muted.withValues(alpha: 0.6 * last),
          fontSize: 26,
        ),
        const Offset(1620, 1036),
        anchor: Alignment.centerRight,
      );
    }
  }

  static double _backOut(double t) {
    const overshoot = 1.4;
    final u = t.clamp(0.0, 1.0) - 1;
    return 1 + (overshoot + 1) * u * u * u + overshoot * u * u;
  }

  @override
  bool shouldRepaint(_ProbePainter old) => true;
}
