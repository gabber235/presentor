import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/style.dart";
import "package:starlink/sky/flight.dart";
import "package:starlink/sky/flight_art.dart";
import "package:starlink/sky/packet_path.dart";
import "package:starlink/sky/path_traffic.dart";
import "package:starlink/sky/tile_planet.dart";
import "package:starlink/slides/flight_slide.dart";
import "package:starlink/sounds.dart";

/// Seconds of scene time, going on from scene 2's clock where it left off.
final pathTime = ClockSignal(start: pathStart, debugLabel: "path_time");

/// Seconds of traffic time: the clock packets and queues run on.
final pathFlow = ClockSignal(start: pathStart, debugLabel: "path_flow");

/// Where scene 2 left off: its scene time, and how far its view had come
/// towards the house.
final pathEntry = Signal.constant(pathStart, debugLabel: "path_entry");
final pathApproach = Signal.constant(1.0, debugLabel: "path_approach");

/// How far each part of the scene has come in, from 0 to 1.
final pathOpen = Signal.constant(0.0, debugLabel: "path_open");
final pathUpload = Signal.constant(0.0, debugLabel: "path_upload");
final pathDownload = Signal.constant(0.0, debugLabel: "path_download");
final pathFocus = Signal.constant(0.0, debugLabel: "path_focus");
final pathPulse = Signal.constant(0.0, debugLabel: "path_pulse");
final _traveller = Signal.constant(-1, debugLabel: "path_traveller");
final _dimmed = Signal.constant(0.0, debugLabel: "path_dimmed");

/// Scene 3: the path from the house to a server, and the two queues where
/// packets wait.
class PacketPathSlide extends Slide {
  const PacketPathSlide();

  @override
  String get id => "PacketPathSlide";

  @override
  String get label => "Where your packets wait";

  /// Its loops play on between clicks while the presenter talks.
  @override
  bool get movesWhileWaiting => true;

  @override
  bool get hasFooter => false;

  LoopPerformerFactory _follow(AnimationRef ref, {required bool downloading}) {
    final id = ref.read(_traveller);
    final traffic = PathTraffic(ticks: const [], now: ref.read(pathFlow) + 10);
    final stay = (downloading
        ? traffic.downloadQueue
        : traffic.uploadQueue)[id];
    final trip = (downloading ? traffic.downloads : traffic.uploads)[id];
    return ref.loopScript("journey", (ref) sync* {
      for (final (name, at, sound) in [
        ("leave", trip.legs.first.start, Sounds.dispatch),
        ("queue", stay.joined + .25, Sounds.packet),
        ("send", stay.sent, Sounds.dispatch),
      ]) {
        yield* ref.waitUntil(() => ref.read(pathFlow) >= at);
        if (ref.read(_traveller) != id) return;
        yield* ref.beat(name, 100.ms, Choreographer.wait, sounds: [sound]);
      }
    }, times: 1);
  }

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("follow_packet", (ref) sync* {
      ref.plan(const Duration(seconds: 10));
      ref.say("So let's follow a packet from that house.");
      // The view pulls back from exactly where scene 2's drift left it.
      ref
        ..set(pathEntry, ref.read(flightTime))
        ..set(pathTime, ref.read(flightTime))
        ..set(pathApproach, ref.read(flightApproach))
        ..set(flightTime.speed, 0.0)
        ..set(pathTime.speed, 1.0)
        ..set(pathFlow.speed, 1.0);

      yield* ref.beat(
        "open_path",
        2400.ms,
        (time) => pathOpen(1, time, curve: Curves.easeInOutCubic),
        marks: const {"fastest": .5},
        sounds: [Sounds.whoosh.at("fastest")],
      );
    });

    yield* ref.stage("upload", (ref) sync* {
      ref.plan(const Duration(seconds: 17));
      ref.say(
        "When you upload something, your packet leaves the laptop and first waits in a queue inside the dish. Only then does it go up.",
      );

      ref.set(
        _traveller,
        ((ref.read(pathFlow) - trafficStart) / uploadSpacing).ceil(),
      );
      yield _follow(ref, downloading: false);
      yield* ref.beat(
        "trace_upload",
        900.ms,
        (time) => [
          pathUpload(1, time, curve: Curves.easeOut),
          _dimmed(1, time, curve: Curves.easeOut),
        ].all(),
        marks: const {"fastest": .15},
        sounds: [Sounds.swish.at("fastest")],
      );
    });

    yield* ref.stage("download", (ref) sync* {
      ref.plan(const Duration(seconds: 17));
      ref.say(
        "And when you download, it's the other way round. The packet leaves the server, waits in a queue on the satellite, and then comes down to you.",
      );

      ref.set(
        _traveller,
        ((ref.read(pathFlow) - trafficStart) / downloadSpacing).ceil(),
      );
      yield _follow(ref, downloading: true);
      yield* ref.beat(
        "trace_download",
        900.ms,
        (time) => pathDownload(1, time, curve: Curves.easeOut),
        marks: const {"fastest": .15},
        sounds: [Sounds.swish.at("fastest")],
      );
    });

    yield* ref.stage("two_queues", (ref) sync* {
      ref.plan(const Duration(seconds: 14));
      ref.say(
        "So there are two places where your packets wait. And that's where this whole talk happens.",
      );

      ref.set(_traveller, -1);
      yield* ref.beat(
        "highlight_queues",
        800.ms,
        (time) => [
          pathFocus(1, time, curve: Curves.easeInOut),
          _dimmed(0, time * .5, curve: Curves.easeOut),
          [
            pathPulse(1, time * .375, curve: Curves.easeOut),
            pathPulse(0, time * .625, curve: Curves.easeIn),
          ].sequence(),
        ].all(),
        marks: {"pulse": .375},
        sounds: [Sounds.pulse.at("pulse")],
      );
    });
  }

  @override
  Widget build(BuildContext context) => const PacketPathView();
}

/// Scene 3's world as it stands: the path and its queues.
///
/// A later scene shows it on its way out: [sink] from 0 to 1 lowers the
/// world out of view and fades it.
class PacketPathView extends ConsumerWidget {
  const PacketPathView({super.key, this.sink = 0});

  final double sink;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final slide = context.slide;
    return CustomPaint(
      size: Size.infinite,
      painter: _PathPainter(
        look: SkyLook.of(context),
        label: slide.label.copyWith(
          color: slide.shape(0),
          letterSpacing: 1.6,
          fontWeight: FontWeight.w700,
        ),
        body: slide.body.copyWith(fontWeight: FontWeight.w700),
        head: slide.shape(1),
        time: ref.watch(pathTime),
        flow: ref.watch(pathFlow),
        traveller: ref.watch(_traveller),
        dimmed: ref.watch(_dimmed),
        entry: ref.watch(pathEntry),
        approach: ref.watch(pathApproach),
        open: ref.watch(pathOpen),
        upload: ref.watch(pathUpload),
        download: ref.watch(pathDownload),
        focus: ref.watch(pathFocus),
        pulse: ref.watch(pathPulse),
        sink: sink,
      ),
    );
  }
}

class _PathPainter extends CustomPainter {
  _PathPainter({
    required this.look,
    required this.label,
    required this.body,
    required this.head,
    required this.time,
    required this.flow,
    required this.traveller,
    required this.dimmed,
    required this.entry,
    required this.approach,
    required this.open,
    required this.upload,
    required this.download,
    required this.focus,
    required this.pulse,
    required this.sink,
  });

  final SkyLook look;
  final TextStyle label;
  final TextStyle body;
  final Color head;
  final double time;

  /// Traffic time, see [pathFlow].
  final double flow;
  final int traveller;

  /// How far the packets around the followed one are dimmed, from 0 to 1.
  final double dimmed;

  double brightness({required bool lead}) => lead ? 1 : 1 - .5 * dimmed;

  /// Whether the packet to follow is one of the download.
  bool get returning => download > 0;

  bool follows(int id, {required bool downloading}) =>
      id == traveller && downloading == returning;

  void beacon(Canvas canvas, Offset at, Color color, double alpha) {
    canvas
      ..drawCircle(
        at,
        24,
        Paint()..color = color.withValues(alpha: .24 * alpha),
      )
      ..drawCircle(
        at,
        18,
        Paint()
          ..color = look.ink.withValues(alpha: alpha)
          ..strokeWidth = 2.5
          ..style = PaintingStyle.stroke,
      );
  }

  /// Where scene 2 left off, see [pathEntry] and [pathApproach].
  final double entry;
  final double approach;
  final double open;
  final double upload;
  final double download;
  final double focus;
  final double pulse;

  /// How far the world has sunk away; see [PacketPathView].
  final double sink;

  /// How far the world sinks, in canvas units.
  static const _sinkDepth = 640.0;

  @override
  void paint(Canvas canvas, Size size) {
    final screen = size.width / skyCanvas.width;
    canvas
      ..save()
      ..scale(screen)
      ..drawSky(Offset.zero & skyCanvas, look);
    if (sink < 1) _world(canvas, screen);
    canvas.restore();
  }

  /// The ground, the path and its queues, sunk by [sink].
  void _world(Canvas canvas, double screen) {
    final sunk = Curves.easeInCubic.transform(sink);
    canvas
      ..saveLayer(
        null,
        Paint()
          ..color = Colors.black.withValues(
            alpha: 1 - (sink * 1.4).clamp(0.0, 1.0),
          ),
      )
      ..translate(0, _sinkDepth * sunk);
    // The view pulls back from where scene 2 ended, near the house.
    final (centre, scale) = cameraAt(1, approach * (1 - open));
    Offset toScreen(Offset point) =>
        (point - centre) * scale +
        Offset(skyCanvas.width / 2, skyCanvas.height / 2);
    canvas
      ..save()
      ..translate(skyCanvas.width / 2, skyCanvas.height / 2)
      ..scale(scale)
      ..translate(-centre.dx, -centre.dy);
    final view = Rect.fromCenter(
      center: centre,
      width: skyCanvas.width / scale,
      height: skyCanvas.height / scale,
    );
    final art = FlightArt(look, time: time, screen: screen)
      ..clouds(canvas, view)
      ..earth(canvas, view);
    final traffic = PathTraffic(ticks: const [], now: flow);
    final path = _Path(this, canvas, art)..draw(traffic);
    canvas.restore();
    _Callouts(this, canvas, art, traffic, path, toScreen).draw();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PathPainter old) =>
      old.time != time ||
      old.flow != flow ||
      old.traveller != traveller ||
      old.dimmed != dimmed ||
      old.entry != entry ||
      old.approach != approach ||
      old.open != open ||
      old.upload != upload ||
      old.download != download ||
      old.focus != focus ||
      old.pulse != pulse ||
      old.sink != sink ||
      old.look != look;
}

/// One frame of the path: the ground, the satellites, the links that carry
/// the route and the packets on it.
class _Path {
  _Path(this.scene, this.canvas, this.art);

  final _PathPainter scene;
  final Canvas canvas;
  final FlightArt art;
  final PathRoute route = routeAfter(0);

  SkyLook get look => scene.look;
  double get time => scene.time;
  double get open => scene.open;

  /// How visible everything but the queues stays once they are in focus.
  double get rest => 1 - 0.7 * scene.focus;

  /// Where [node] stands now: scene 2's satellites start where it left
  /// them and glide home as the view opens.
  Offset at(PathNode node) {
    final left = 1 - Curves.easeInOutCubic.transform(open);
    return node.at(time) + (node.sceneTwoSpot(scene.entry) - node.spot) * left;
  }

  /// The dish's satellite, which the download queue's pointer follows.
  Offset get servingPointer => at(route.servingNode);

  void draw(PathTraffic traffic) {
    _sceneTwo();
    art
      ..standing(canvas, stationTurn, rest, art.station)
      ..standing(canvas, houseTurn, rest, art.house)
      ..standing(canvas, laptopTurn, open * rest, art.laptop)
      ..standing(canvas, serverTurn, open * rest, art.server);
    _dotted(laptopTop, houseDish, open * rest);
    _dotted(stationDish, Offset.lerp(internetCloud, serverTop, open)!, rest);
    art.internet(canvas, 1, 1 - open, scene.body);
    _links();
    _satellites();
    _packets(traffic.uploads, look.shapes[4], scene.upload, downloading: false);
    _packets(
      traffic.downloads,
      look.shapes[0],
      scene.download,
      downloading: true,
    );
  }

  /// What is left of scene 2 fades away as the view pulls back: the plane,
  /// the ship, the office, their links, and the ring round the house.
  void _sceneTwo() {
    final faded = 0.25 * (1 - open);
    if (faded <= 0) return;
    final (planeCentre, tilt) = planeAt(1, time);
    final (_, right) = fleetAt(1, time);
    final dish = planeDish(planeCentre, tilt);
    final (serving, relay) = (at(PathNode.serving0), at(PathNode.relay0));
    art
      ..standing(canvas, officeTurn, faded, art.office)
      ..standing(
        canvas,
        shipTurn,
        faded,
        art.ship,
        bob: math.sin(time * 1.4) * 3,
      )
      ..beam(canvas, dish, relay, 1, faded)
      ..beam(canvas, right, stationDish, 1, faded)
      ..beam(canvas, shipDish, serving, 1, faded)
      ..beam(canvas, officeDish, relay, 1, faded)
      ..satellite(canvas, right, faded)
      ..plane(
        canvas,
        planeCentre,
        tilt,
        dish,
        alpha: faded,
        glow: 1,
        arrival: 1,
        label: scene.label,
      );
    canvas.drawCircle(
      houseDish,
      40,
      Paint()
        ..color = look.shapes[3].withValues(alpha: 1 - open)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6,
    );
  }

  /// The route's links.
  void _links() {
    final hops = route.hops;
    for (var index = 1; index < hops.length; index++) {
      _link(hops[index - 1], hops[index]);
    }
  }

  /// The link between [a] and [b]: a fine ink line between two satellites,
  /// a dotted beam to the ground.
  void _link(PathNode a, PathNode b) {
    final (from, to) = (at(a), at(b));
    if (a.inSpace && b.inSpace) {
      canvas.drawLine(
        from,
        to,
        Paint()
          ..color = look.ink.withValues(alpha: 0.25 * rest)
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round,
      );
    } else {
      art.beam(canvas, from, to, 1, rest);
    }
  }

  /// The four satellites: lit while they carry the route, quiet otherwise.
  void _satellites() {
    for (final node in [
      PathNode.serving0,
      PathNode.serving1,
      PathNode.relay0,
      PathNode.relay1,
    ]) {
      // The second satellites are new to this scene and fade in with it.
      final first = node == PathNode.serving0 || node == PathNode.relay0;
      final idle = first ? 0.4 : 0.4 * open;
      final lit = route.hops.contains(node) ? 1.0 : 0.0;
      art.satellite(canvas, at(node), rest * (idle + (1 - idle) * lit));
    }
  }

  /// Every packet in flight or waiting at a node, on its own side of each
  /// link. Packets inside a queue show in its callout instead.
  void _packets(
    List<Trip> trips,
    Color color,
    double shown, {
    required bool downloading,
  }) {
    if (shown <= 0) return;
    final stacks = <PathNode, int>{};
    for (final (id, trip) in trips.indexed) {
      final leg = trip.legAt(scene.flow);
      if (leg == null) continue;
      final stack = leg.waiting ? stacks[leg.from] ?? 0 : 0;
      if (leg.waiting) stacks[leg.from] = stack + 1;
      final at = legPosition(
        leg,
        scene.flow,
        lane: 13,
        stack: stack,
        swayAt: time,
      );
      final lead = scene.follows(id, downloading: downloading);
      if (lead) scene.beacon(canvas, at, color, shown);
      canvas.drawTile(
        at,
        lead ? 25 : 20,
        color.withValues(
          alpha:
              shown *
              rest *
              trip.alphaAt(scene.flow) *
              scene.brightness(lead: lead),
        ),
        round: 0.3,
      );
    }
  }

  void _dotted(Offset from, Offset to, double alpha) {
    if (alpha <= 0) return;
    canvas.drawBeam(
      from,
      to,
      time,
      look.ink.withValues(alpha: 0.45 * alpha),
      width: 4,
    );
  }
}

/// The two queues, each a card in the open sky with a pointer to where it
/// lives: the upload queue in the dish, the download queue on the dish's
/// satellite. Packets join at the back, slide forward and leave past the
/// head.
class _Callouts {
  _Callouts(
    this.scene,
    this.canvas,
    this.art,
    this.traffic,
    this.path,
    this.toScreen,
  );

  final _PathPainter scene;
  final Canvas canvas;
  final FlightArt art;
  final PathTraffic traffic;
  final _Path path;
  final Offset Function(Offset point) toScreen;

  SkyLook get look => scene.look;

  static const _slots = 6;
  static const _pitch = 46.0;
  static const _width = _slots * _pitch + 72;
  static const _height = 132.0;

  void draw() {
    final grow = 1 + 0.06 * scene.pulse;
    _card(
      centre: const Offset(350, 430),
      device: toScreen(houseDish),
      title: "Upload queue",
      color: look.shapes[4],
      queue: traffic.uploadQueue,
      downloading: false,
      alpha: scene.upload,
      grow: grow,
    );
    _card(
      centre: const Offset(1080, 430),
      device: toScreen(path.servingPointer),
      title: "Download queue",
      color: look.shapes[0],
      queue: traffic.downloadQueue,
      downloading: true,
      alpha: scene.download,
      grow: grow,
    );
  }

  void _card({
    required Offset centre,
    required Offset device,
    required String title,
    required Color color,
    required List<Stay> queue,
    required bool downloading,
    required double alpha,
    required double grow,
  }) {
    if (alpha <= 0) return;
    final card = Rect.fromCenter(
      center: centre,
      width: _width * grow,
      height: _height * grow,
    );
    final rounded = RRect.fromRectAndRadius(card, const Radius.circular(24));
    final surface = look.dark
        ? Color.lerp(look.skyTop, Colors.white, 0.08)!
        : Colors.white;
    final pointer = Paint()
      ..color = look.ink.withValues(alpha: 0.4 * alpha)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    final edge = Offset(
      device.dx.clamp(card.left + 30, card.right - 30),
      device.dy < card.top ? card.top : card.bottom,
    );
    canvas
      ..drawLine(edge, device, pointer)
      ..drawCircle(device, 8, Paint()..color = surface.withValues(alpha: alpha))
      ..drawCircle(
        device,
        8,
        Paint()
          ..color = pointer.color
          ..strokeWidth = 3
          ..style = PaintingStyle.stroke,
      )
      ..drawRRect(
        rounded.shift(const Offset(0, 6)),
        Paint()
          ..color = Colors.black.withValues(alpha: 0.12 * alpha)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
      )
      ..drawRRect(rounded, Paint()..color = surface.withValues(alpha: alpha));
    final heading = scene.body.copyWith(
      color: look.ink.withValues(alpha: alpha),
      fontSize: 26,
    );
    art.text(
      canvas,
      title,
      heading,
      Offset(card.left + 26, card.top + 34),
      anchor: Alignment.centerLeft,
    );
    art.text(
      canvas,
      "${waitingAt(queue, scene.flow)} waiting",
      heading.copyWith(
        color: look.ink.withValues(alpha: 0.5 * alpha),
        fontSize: 21,
      ),
      Offset(card.right - 26, card.top + 34),
      anchor: Alignment.centerRight,
    );

    // The track: slots with the head at the right, where packets leave.
    final track = Rect.fromLTWH(
      card.left + 22,
      card.top + 62,
      _slots * _pitch,
      54,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(track, const Radius.circular(16)),
      Paint()..color = look.ink.withValues(alpha: 0.07 * alpha),
    );
    final divider = Paint()
      ..color = look.ink.withValues(alpha: 0.14 * alpha)
      ..strokeWidth = 2;
    for (var slot = 1; slot < _slots; slot++) {
      final x = track.left + slot * _pitch;
      canvas.drawLine(
        Offset(x, track.top + 12),
        Offset(x, track.bottom - 12),
        divider,
      );
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(track.right + 16, track.center.dy),
          width: 22,
          height: 62,
        ),
        const Radius.circular(11),
      ),
      Paint()..color = scene.head.withValues(alpha: alpha),
    );
    canvas
      ..save()
      ..clipRect(
        Rect.fromLTRB(
          track.left - 4,
          track.top - 8,
          card.right,
          track.bottom + 8,
        ),
      );
    for (final packet in slotsAt(queue, scene.flow, slots: _slots)) {
      final x = track.right - (packet.slot + 0.5) * _pitch;
      if (x < track.left - _pitch) continue;
      final at = Offset(x, track.center.dy);
      final lead = scene.follows(packet.id, downloading: downloading);
      final shown = alpha * packet.alpha;
      canvas.drawTile(
        at,
        _pitch - 10,
        color.withValues(alpha: shown * scene.brightness(lead: lead)),
        round: 0.26,
      );
      if (!lead) continue;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: at, width: _pitch - 7, height: _pitch - 7),
          const Radius.circular(11),
        ),
        Paint()
          ..color = look.ink.withValues(alpha: shown)
          ..strokeWidth = 4
          ..style = PaintingStyle.stroke,
      );
    }
    canvas.restore();
  }
}
