/// The cast of scene 13, back on the plane: the stage raised into the
/// room the questions leave, the video call on board, and scene 2's world
/// that the view pulls back out to, with the constellation over it and the
/// credit.
///
/// The view pulls back as one move of every actor in it: scene 2's world
/// shrinks from around the stage's plane to the whole slide while the
/// plane shrinks to where scene 2's flight rests.
///
/// ```dart
/// yield* ref(closingRaised(1400.ms));
/// yield* ref(closingPullBack(3200.ms));
/// ```
library;

import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/style.dart";
import "package:starlink/burst/rail_zoom.dart";
import "package:starlink/queue/reconfig_cast.dart";
import "package:starlink/queue/reconfiguration.dart";
import "package:starlink/queue/shared_cast.dart";
import "package:starlink/queue/sky_cast.dart";
import "package:starlink/queue/sky_stage.dart";
import "package:starlink/queue/tcp_cast.dart";
import "package:starlink/sky/flight.dart";
import "package:starlink/sky/flight_art.dart";
import "package:starlink/sky/laser_links.dart";
import "package:starlink/sky/tile_planet.dart";
import "package:starlink/sky/video_call.dart";

/// Where the scene's parts sit, in sky canvas units.
abstract final class ClosingAt {
  /// How far the stage moves up once the questions have left.
  static const raise = Offset(0, -150);

  /// How far the plane moves aside to make room for the video call: just
  /// enough to clear the call, so it stays near the middle.
  static const aside = Offset(-100, 0);

  /// The video call, right of the plane's nose below the raised card: its
  /// window at nine tenths, so it clears the nose.
  static const call = Rect.fromLTWH(1410, 540, 468, 324);

  /// The credit, in the open sky above the plane and its cloud.
  static const credit = Rect.fromLTWH(134, 84, 700, 250);
}

/// The stage raised into the room the questions leave: the card narrowed
/// back to scene 11's, its queue on the same line, and scene 12's lesson
/// moving up with it as it goes.
final closingRaised = Pose([
  satellite.at(SkyStage.satellite + ClosingAt.raise),
  skyCard.at(Place.rect(SharedAt.card.shift(ClosingAt.raise))),
  cardLabel.at(const LabelPlace(SkyStage.label).on(SharedAt.card)),
  reconfigQueue.at(RailPlace.ofBox(SharedAt.queue, 8).on(SharedAt.card)),
  tcpLesson.at(const Place.rect(TcpAt.lesson).shift(ClosingAt.raise)),
]);

/// The plane's box under the raised card, and its place; and its place
/// moved aside for the video call, where it stands until the view pulls
/// back.
final _planeBox = sharedPlaneBox.shift(ClosingAt.raise);
final closingPlaneAt = Place.rect(_planeBox);
final closingPlaneAside = Place.rect(_planeBox.shift(ClosingAt.aside));

/// The view pulled back as far as [out], from 0 at the stage to 1 at scene
/// 2's flight: how many sky units one unit of scene 2's world takes, and
/// where scene 2's resting plane lands. At 0 that is the stage's plane
/// under the raised card, moved aside for the call.
(double, Offset) closingView(double out) => (
  SharedAt.planeScale + (1 - SharedAt.planeScale) * out,
  Offset.lerp(_planeBox.center + ClosingAt.aside, planeRest, out)!,
);

/// Where scene 2's world, a sky canvas of it, lands with the view pulled
/// back as far as [out]. Both ends of a move between two of these are a
/// view, and so is every rect on the way.
Rect closingWorldAt(double out) {
  final (scale, rest) = closingView(out);
  return (rest - planeRest * scale) & (skyCanvas * scale);
}

/// Where the plane stands with the view pulled back as far as [out]: at
/// 1, the size and place of scene 2's resting plane.
Place closingPlaneOut(double out) {
  final (scale, rest) = closingView(out);
  return Place.rect(
    Rect.fromCenter(
      center: rest,
      width: _planeBox.width * scale / SharedAt.planeScale,
      height: _planeBox.height * scale / SharedAt.planeScale,
    ),
  );
}

/// Seconds of the world's time, which its clouds and the constellation
/// follow. [closingWorld] is its one writer.
final closingTime = ClockSignal(debugLabel: "cl_time");

/// Scene 2's world seen through the view: its earth and clouds, its ground
/// station and its line on to the Internet. Its place is where a sky
/// canvas of the world lands ([closingWorldAt]); the plane is its own
/// actor, moved to match.
final closingWorld = BoxActor(
  "flight world",
  Place.rect(closingWorldAt(0)),
  (context) => const _World(),
  order: SkyLayer.world,
  clocks: [closingTime],
  behaviour: (ref) sync* {
    ref.set(closingTime.speed, 1.0);
  },
);

/// How often the constellation reconfigures while the questions go on:
/// faster than Starlink's 15 seconds, so it shows during every question.
const closingRelink = Duration(seconds: 6);

/// The satellite of the constellation the plane's dish links to (see
/// [closingSatelliteAt]), and the one it linked to before the last
/// reconfiguration; null for none.
final closingLinked = Signal<int?>.constant(null, debugLabel: "cl_linked");
final closingUnlinked = Signal<int?>.constant(null, debugLabel: "cl_unlinked");

/// The satellite that passes the plane's packets down to the ground
/// station, and the one that did before the last reconfiguration; null
/// for none. Between it and [closingLinked] the packets hop over laser
/// links (see [closingRouteAt]).
final closingLanded = Signal<int?>.constant(null, debugLabel: "cl_landed");
final closingUnlanded = Signal<int?>.constant(null, debugLabel: "cl_unlanded");

/// How far the link to [closingLinked] has grown, how far the link to
/// [closingUnlinked] has dropped, and how brightly every laser link of
/// the constellation flashes, as on scene 10's planet.
final closingBeam = Signal.constant(0.0, debugLabel: "cl_beam");
final closingDrop = Signal.constant(0.0, debugLabel: "cl_drop");
final closingFlash = Signal.constant(0.0, debugLabel: "cl_flash");

/// The second of [closingTime] at which the constellation next
/// reconfigures.
final closingRelinkAt = Signal.constant(
  double.infinity,
  debugLabel: "cl_relink_at",
);

/// Scene 10's constellation over scene 2's world, with its laser links
/// and the route of the plane's packets from the plane's dish over them
/// down to the ground station. Its place is how far above its orbits it
/// stands, in the world's units, so it drifts down into them.
///
/// Guarantees:
///
/// * While it is on stage it reconfigures at [closingRelinkAt] and every
///   [closingRelink] after: every laser link flashes, the link to the
///   plane's satellite drops, and a new one grows to another.
/// * It plays from [closingTime] and its own signals alone, so a jump or a
///   step back reconfigures at the same moments.
final closingConstellation = _Constellation();

class _Constellation extends PlacedActor<Offset> {
  _Constellation() : super("constellation", Offset.zero);

  /// It fills the closing world.
  @override
  Place box(DerivedSignals signals) => Place.fill.inside(closingWorld);

  @override
  Widget build(BuildContext context) => const _ConstellationView();

  @override
  Iterable<Performer> behaviour(AnimationRef ref) sync* {
    while (true) {
      yield* ref.waitUntil(
        () => ref.read(closingTime) >= ref.read(closingRelinkAt),
      );
      final time = ref.read(closingTime);
      ref.set(
        closingRelinkAt,
        ref.read(closingRelinkAt) + closingRelink.inMicroseconds / 1e6,
      );
      final from = ref.read(closingLinked);
      final to = closingUplinkAt(time, from);
      if (to == null) continue;
      ref
        ..set(closingUnlinked, from)
        ..set(closingLinked, to)
        ..set(closingUnlanded, ref.read(closingLanded))
        ..set(closingLanded, closingDownlinkAt(time, to))
        ..set(closingDrop, 0.0)
        ..set(closingBeam, 0.0);
      yield* ref(
        [
          closingFlash(1, 250.ms, curve: Curves.easeOut),
          closingDrop(1, 350.ms, curve: Curves.easeIn),
          closingBeam(1, 600.ms, curve: Curves.easeOut).delayed(450.ms),
        ].all(),
      );
      yield* ref(closingFlash(0, 1000.ms, curve: Curves.easeInOut));
    }
  }
}

/// How far above its orbits the constellation starts its drift down.
const closingConstellationAbove = Offset(0, -520);

/// Seconds of the video call's picture that have played, and of the
/// call's own clock. [closingCall] is their one writer.
final closingVideo = ClockSignal(debugLabel: "cl_video");
final closingCallTime = ClockSignal(debugLabel: "cl_call_time");

/// The video call on board, beside the plane's nose. Its picture plays as
/// far as the link carries it, so it stutters and stops while the link
/// breaks ([closingFrozen]).
///
/// Guarantees:
///
/// * It is the one writer of [closingVideo] and [closingCallTime]: the
///   picture plays at one less how frozen the call is at the second
///   Starlink's clock shows, read every 50 ms, and the call's clock runs.
final closingCall = BoxActor(
  "video call",
  const Place.rect(ClosingAt.call),
  (context) => const _VideoCall(),
  fit: BoxFit.contain,
  clocks: [closingVideo, closingCallTime],
  behaviour: (ref) sync* {
    ref.set(closingCallTime.speed, 1.0);
    while (true) {
      ref.set(closingVideo.speed, 1 - closingFrozen(ref.read(reconfigTime)));
      yield* ref.waitFor(50.ms);
    }
  },
);

/// What the slides were made with and where to find it.
final closingCredit = BoxActor(
  "credit",
  const Place.rect(ClosingAt.credit),
  (context) => const _Credit(),
);

/// The black the talk ends on, over the whole canvas and everything on it.
final closingBlack = BoxActor(
  "black",
  Place.rect(Offset.zero & skyCanvas),
  (context) => const ColoredBox(color: Colors.black),
  order: 1000,
  opaque: true,
);

/// The view pulls back out to scene 2's flight in [duration]: everything
/// of the stage but the sky and the plane fades and leaves, so nothing of
/// it plays on unseen, the world comes in around it and shrinks to the slide, the plane
/// shrinks to where scene 2's flight rests and starts to bob, and its
/// seat streams fade early on.
Choreographer closingPullBack(Duration duration) => [
  closingWorld.to(Place.rect(closingWorldAt(0)), Duration.zero),
  [
    [
      sky,
      sharedPlane,
      sharedSeatStreams,
      closingWorld,
      closingConstellation,
      closingCredit,
    ].leaveOthers(duration: duration),
    closingWorld.fadeIn(duration: duration),
    closingWorld.to(Place.rect(closingWorldAt(1)), duration),
    sharedPlane.to(closingPlaneOut(1), duration),
    sharedPlaneBob(1, duration, curve: Curves.easeInOutCubic),
    // The streams are gone by the time the view is 0.4 of the way out.
    sharedSeatStreams.leave(
      duration: duration,
      curve: const _Then(Curves.easeInOutCubic, Interval(0, 0.4)),
    ),
  ].all(),
].sequence();

/// The constellation drifts down into its orbits in [duration], fading in
/// as one picture with its links.
Choreographer closingConstellationIn(Duration duration) => [
  closingConstellation.to(closingConstellationAbove, Duration.zero),
  [
    closingConstellation.fadeIn(duration: duration, curve: Curves.easeOutCubic),
    closingConstellation.to(Offset.zero, duration, curve: Curves.easeOutCubic),
  ].all(),
].sequence();

/// [inner] and then [outer], as one curve.
class _Then extends Curve {
  const _Then(this.inner, this.outer);

  final Curve inner;
  final Curve outer;

  @override
  double transformInternal(double t) => outer.transform(inner.transform(t));
}

/// The rate that reaches the plane at clock second [at], in Mbps.
double _received(double at) =>
    reconfiguredLink.received(at - 1, at).valueAt(at);

/// How far the video call has frozen at clock second [at]: fully while
/// the connection is broken, easing off as the rate climbs back.
double closingFrozen(double at) {
  final settled = reconfiguredLink.settledAt(at);
  return (1 - _received(at) / (0.8 * settled)).clamp(0.0, 1.0);
}

/// A ring of satellites round the earth's centre, as the title's rings
/// run round its planet: [gap] radians apart, turning [speed] radians a
/// second (negative to the left), their panels in accent [color].
class _Orbit {
  const _Orbit(this.radius, this.gap, this.speed, this.color);

  final double radius;
  final double gap;
  final double speed;
  final int color;
}

/// The constellation over the credit: a low ring drifting left and a high
/// one drifting right, so four or five satellites are always in view.
const _orbits = [_Orbit(3600, 0.135, -0.0045, 3), _Orbit(3730, 0.16, 0.003, 1)];

/// One satellite of the constellation where it is at a moment: its [id],
/// which stays the same as it moves, and how far it shows, [alpha].
typedef ClosingSatellite = ({int id, Offset at, double alpha, int color});

/// Where satellite [id] of the constellation is at world time [time]:
/// [id] is its orbit plus twice its place on that orbit.
Offset closingSatelliteAt(int id, double time) {
  final index = id % _orbits.length;
  final orbit = _orbits[index];
  final slot = (id - index) ~/ _orbits.length;
  final angle = -math.pi / 2 + slot * orbit.gap + time * orbit.speed;
  return earthCenter + Offset(math.cos(angle), math.sin(angle)) * orbit.radius;
}

/// How far a satellite at horizontal position [x] shows: it fades out
/// left of the plane, so the credit stays clear.
double _fade(double x) {
  final t = ((x - 700) / 200).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

/// Every satellite of the constellation that shows at world time [time].
List<ClosingSatellite> closingConstellationAt(double time) => [
  for (final (index, orbit) in _orbits.indexed)
    for (
      var slot = ((-0.4 - time * orbit.speed) / orbit.gap).ceil();
      slot * orbit.gap + time * orbit.speed <= 0.4;
      slot++
    )
      if (closingSatelliteAt(slot * _orbits.length + index, time) case final at
          when at.dx < skyCanvas.width + 80 && _fade(at.dx) > 0)
        (
          id: slot * _orbits.length + index,
          at: at,
          alpha: _fade(at.dx),
          color: orbit.color,
        ),
];

/// How far apart two satellites of the constellation may be and still
/// reach each other with a laser link.
const _laserRange = 640.0;

/// Every laser link between two clearly visible satellites at [time].
List<(Offset, Offset)> closingLasersAt(double time) {
  final linkable = [
    for (final satellite in closingConstellationAt(time))
      if (satellite.alpha >= 0.6) satellite.at,
  ];
  return [
    for (final (index, a) in linkable.indexed)
      for (final b in linkable.skip(index + 1))
        if ((a - b).distance <= _laserRange) (a, b),
  ];
}

/// The satellite the plane's dish links to at a reconfiguration at world
/// time [time], away from [from]: the nearest other one clearly in view
/// above the plane, or null when there is none.
int? closingUplinkAt(double time, int? from) {
  final dish = planeDish(planeRest, 0);
  int? best;
  var nearest = double.infinity;
  for (final satellite in closingConstellationAt(time)) {
    if (satellite.id == from) continue;
    if (satellite.at.dx < 880 || satellite.at.dx > 1700) continue;
    final distance = (satellite.at - dish).distance;
    if (distance < nearest) {
      nearest = distance;
      best = satellite.id;
    }
  }
  return best;
}

/// The satellites, nearest first, that packets hop along over laser links
/// at world time [time] from satellite [from] to satellite [to], by the
/// fewest hops; null when no chain of laser links joins them.
List<int>? closingRouteAt(double time, int from, int to) {
  final shown = {
    for (final satellite in closingConstellationAt(time))
      if (satellite.alpha >= 0.6) satellite.id: satellite.at,
  };
  if (!shown.containsKey(from) || !shown.containsKey(to)) return null;
  final before = <int, int>{from: from};
  final waiting = [from];
  while (waiting.isNotEmpty) {
    final id = waiting.removeAt(0);
    if (id == to) {
      final route = [to];
      while (route.last != from) {
        route.add(before[route.last]!);
      }
      return route.reversed.toList();
    }
    for (final MapEntry(key: next, value: at) in shown.entries) {
      if (before.containsKey(next)) continue;
      if ((at - shown[id]!).distance > _laserRange) continue;
      before[next] = id;
      waiting.add(next);
    }
  }
  return null;
}

/// The satellite that passes packets from satellite [up] down to the
/// ground station at world time [time]: the one nearest above the station
/// that laser links join to [up], or null when there is none.
int? closingDownlinkAt(double time, int up) {
  int? best;
  var nearest = double.infinity;
  for (final satellite in closingConstellationAt(time)) {
    if (satellite.alpha < 0.6) continue;
    if (closingRouteAt(time, up, satellite.id) == null) continue;
    final distance = (satellite.at - stationDish).distance;
    if (distance < nearest) {
      nearest = distance;
      best = satellite.id;
    }
  }
  return best;
}

/// The picture of [closingWorld], drawn in the world's units scaled to
/// its box.
class _World extends ConsumerWidget {
  const _World();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final look = SkyLook.of(context);
    final body = context.slide.caption.copyWith(fontWeight: FontWeight.w700);
    final time = ref.watch(closingTime);
    return ActorsPaint((canvas, size, rectOf) {
      final scale = size.width / skyCanvas.width;
      // The part of the world the slide shows, in the world's units: the
      // sky canvas, which [sky] fills, or the whole world without it.
      final view = switch (rectOf(sky)) {
        final shown? => (shown.topLeft / scale) & (skyCanvas / scale),
        null => Offset.zero & skyCanvas,
      };
      final art = FlightArt(look, time: time, screen: scale);
      canvas
        ..save()
        ..scale(scale);
      art
        ..clouds(canvas, view)
        ..earth(canvas, view)
        // Scene 2's ground station, where the plane's packets come down,
        // and its line on to the Internet.
        ..standing(canvas, stationTurn, 1, art.station)
        ..internet(canvas, 1, 1, body);
      canvas.restore();
    });
  }
}

/// The picture of [closingConstellation], in the world's units scaled to
/// the world's box.
class _ConstellationView extends ConsumerWidget {
  const _ConstellationView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final look = SkyLook.of(context);
    final bob = sharedPlaneBobAt(
      ref.watch(sharedPlaneSway),
      ref.watch(sharedPlaneBob),
    );
    final time = ref.watch(closingTime);
    final away = ref.watch(closingConstellation.place);
    final linked = ref.watch(closingLinked);
    final unlinked = ref.watch(closingUnlinked);
    final landed = ref.watch(closingLanded);
    final unlanded = ref.watch(closingUnlanded);
    final beam = ref.watch(closingBeam);
    final drop = ref.watch(closingDrop);
    final flash = ref.watch(closingFlash);
    // It fills the world, so its box is the world's, and the plane's box
    // comes in the coordinates of the world's box.
    return ActorsPaint((canvas, size, rectOf) {
      final scale = size.width / skyCanvas.width;
      // The plane in the world's units, bobbing as its picture does.
      final plane = rectOf(sharedPlane);
      final dish = plane == null
          ? null
          : planeDish(plane.center / scale + bob, 0);
      _ConstellationPicture(
        look: look,
        scale: scale,
        time: time,
        away: away,
        dish: dish,
        linked: linked,
        unlinked: unlinked,
        landed: landed,
        unlanded: unlanded,
        beam: beam,
        drop: drop,
        flash: flash,
      ).paint(canvas);
    });
  }
}

/// The picture of the constellation in one frame.
class _ConstellationPicture {
  _ConstellationPicture({
    required this.look,
    required this.scale,
    required this.time,
    required this.away,
    required this.dish,
    required this.linked,
    required this.unlinked,
    required this.landed,
    required this.unlanded,
    required this.beam,
    required this.drop,
    required this.flash,
  });

  final SkyLook look;

  /// Sky units of one unit of the world.
  final double scale;
  final double time;

  /// How far above its orbits the constellation stands.
  final Offset away;

  /// The plane's dish, in the world's units, or null while the plane is
  /// not drawn, so no packets leave it.
  final Offset? dish;
  final int? linked;
  final int? unlinked;
  final int? landed;
  final int? unlanded;
  final double beam;
  final double drop;
  final double flash;

  /// Its laser links, lit by [flash] as on scene 10's planet, the link to
  /// the satellite before the last reconfiguration dropping, the link to
  /// the new one growing, and the satellites.
  void paint(Canvas canvas) {
    final art = FlightArt(look, time: time, screen: scale);
    final satellites = closingConstellationAt(time);
    final lasers = [
      for (final (a, b) in closingLasersAt(time)) (a + away, b + away),
    ];
    canvas
      ..save()
      ..scale(scale)
      ..drawLasers(lasers, look)
      ..drawLinkFlash(
        lasers,
        [
          for (final it in satellites)
            if (it.alpha >= 0.6) it.at + away,
        ],
        look,
        flash,
        halo: 30,
        swell: 20,
      );
    _route(canvas, art, unlinked, unlanded, 1 - drop);
    _route(canvas, art, linked, landed, beam);
    for (final it in satellites) {
      canvas.inspectAs("satellite ${it.id}");
      art.satellite(canvas, it.at + away, it.alpha, it.color);
    }
    canvas.restore();
  }

  /// The plane's packets on their way, grown to [growth]: up from the
  /// plane's dish to satellite [up], over laser links to satellite
  /// [down], and down to the ground station.
  void _route(Canvas canvas, FlightArt art, int? up, int? down, double growth) {
    final dish = this.dish;
    if (dish == null || up == null || growth <= 0) return;
    Offset at(int id) => closingSatelliteAt(id, time) + away;
    art.beam(canvas, dish, at(up), growth, 1);
    if (down == null) return;
    final route = closingRouteAt(time, up, down) ?? [up, down];
    for (var hop = 1; hop < route.length; hop++) {
      art.beam(canvas, at(route[hop - 1]), at(route[hop]), growth, 1);
    }
    art.beam(canvas, at(down), stationDish, growth, 1);
  }
}

/// The picture of [closingCall].
class _VideoCall extends ConsumerWidget {
  const _VideoCall();

  /// The call has been running a while when the scene looks in.
  static const _callStart = 12 * 60.0 + 4;

  @override
  Widget build(BuildContext context, WidgetRef ref) => VideoCallWindow(
    videoTime: ref.watch(closingVideo),
    frozen: closingFrozen(ref.watch(reconfigTime)),
    clock: _callStart + ref.watch(closingCallTime),
  );
}

/// The picture of [closingCredit].
class _Credit extends StatelessWidget {
  const _Credit();

  @override
  Widget build(BuildContext context) {
    final slide = context.slide;
    return Align(
      alignment: Alignment.topLeft,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "These slides were made with",
            style: slide.body.copyWith(
              fontSize: 44,
              fontWeight: FontWeight.w500,
              color: slide.ink,
            ),
          ),
          Text(
            "Presentor",
            style: slide.body.copyWith(
              fontSize: 96,
              fontWeight: FontWeight.w700,
              color: slide.ink,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            "github.com/gabber235/presentor",
            style: slide.body.copyWith(
              fontSize: 36,
              fontWeight: FontWeight.w600,
              color: slide.shape(0),
            ),
          ),
        ],
      ),
    );
  }
}
