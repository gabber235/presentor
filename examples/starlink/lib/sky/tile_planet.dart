/// The tile planet behind the title: a mosaic Earth with rings of
/// satellites, a dish that always links to the nearest one, and tile stars
/// that drift and step aside for passing satellites.
///
/// Everything is a pure function of the sky's time in seconds and is laid
/// out on a [skyCanvas] of 1920 by 1080, so a painter can draw any moment and
/// a test can check it.
library;

import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/style.dart";

/// The space the planet is laid out in.
const skyCanvas = Size(1920, 1080);

/// The right edge of the title text, which nothing that moves may cross.
const textRight = 1020.0;

/// Where satellites, rings and stars fade in, left to right; they are
/// invisible left of the start, which lies right of [textRight].
const fadeStart = 1080.0;
const fadeEnd = 1320.0;

const planetCenter = Offset(1596, 1296);
const planetRadius = 564.0;
const _center = planetCenter;

/// The tile Earth the satellites circle.
const planet = TilePlanet(center: planetCenter, radius: planetRadius);

/// The dish on the planet that links up to a satellite.
final dish = _onSurface(-0.46);

/// The ground station on the far side, where the traffic comes down.
final gateway = _onSurface(0.36);

/// A point on the planet's surface, [turn] radians right of the top.
Offset _onSurface(double turn) => planet.onSurface(turn, inset: 22);

/// How long a new link takes to reach its satellite.
const handover = 0.35;

class Ring {
  const Ring(this.radius, this.color, this.count, this.speed);

  final double radius;

  /// Which accent of the slide palette the ring uses.
  final int color;
  final int count;

  /// Radians per second; negative turns the other way.
  final double speed;
}

const rings = [
  Ring(720, 3, 11, 0.075),
  Ring(888, 1, 14, -0.045),
  Ring(1056, 4, 16, 0.033),
];

class Satellite {
  const Satellite(this.id, this.ring, this.slot, this.position, this.angle);

  final int id;
  final Ring ring;

  /// Which of its ring's evenly spaced places it started in.
  final int slot;
  final Offset position;

  /// Where it is on its ring, in radians; also how it is turned.
  final double angle;

  /// Where this satellite is at [time], above the horizon or not.
  Offset positionAt(double time) => _onRing(ring, slot, time).$1;
}

(Offset, double) _onRing(Ring ring, int slot, double time) {
  final angle =
      math.pi * 1.5 + slot / ring.count * math.pi * 2 + time * ring.speed;
  return (
    _center + Offset(math.cos(angle), math.sin(angle)) * ring.radius,
    angle,
  );
}

/// How visible something at horizontal position [x] is.
double fade(double x) {
  final t = ((x - fadeStart) / (fadeEnd - fadeStart)).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

/// Every satellite above the planet's horizon at [time].
List<Satellite> satellitesAt(double time) => [
  for (final (index, ring) in rings.indexed)
    for (var k = 0; k < ring.count; k++) ?_satellite(index, ring, k, time),
];

Satellite? _satellite(int index, Ring ring, int slot, double time) {
  final (position, angle) = _onRing(ring, slot, time);
  if (position.dy > _center.dy - planetRadius * 0.2) return null;
  return Satellite(index * 100 + slot, ring, slot, position, angle);
}

/// The satellites that take part in links: those clearly visible.
List<Satellite> linkableAt(double time) => [
  for (final satellite in satellitesAt(time))
    if (fade(satellite.position.dx) >= 0.6) satellite,
];

/// The satellite [ground] links to at [time]: the nearest one above it
/// that is clearly visible, or null when there is none.
Satellite? uplinkAt(Offset ground, double time) {
  Satellite? best;
  var nearest = double.infinity;
  for (final satellite in linkableAt(time)) {
    if (satellite.position.dy > ground.dy - 60) continue;
    final distance = (satellite.position - ground).distance;
    if (distance < nearest) {
      nearest = distance;
      best = satellite;
    }
  }
  return best;
}

/// The satellite the dish links to at [time].
Satellite? linkAt(double time) => uplinkAt(dish, time);

/// How far apart two satellites may be and still reach each other with
/// a laser link.
const laserRange = 390.0;

/// Every laser link between two clearly visible satellites at [time],
/// across rings as well as along them.
List<(Satellite, Satellite)> lasersAt(double time) {
  final satellites = linkableAt(time);
  return [
    for (final (index, a) in satellites.indexed)
      for (final b in satellites.skip(index + 1))
        if ((a.position - b.position).distance <= laserRange) (a, b),
  ];
}

/// The satellites traffic from the dish hops over at [time]: the
/// dish's satellite, the shortest chain of laser links, and the gateway's
/// satellite; null while no chain connects them.
List<Satellite>? hopsAt(double time) {
  final from = uplinkAt(dish, time);
  final to = uplinkAt(gateway, time);
  if (from == null || to == null) return null;
  final satellites = linkableAt(time);
  final distance = {for (final s in satellites) s.id: double.infinity};
  final previous = <int, Satellite>{};
  final open = {...satellites};
  distance[from.id] = 0;
  while (open.isNotEmpty) {
    final here = open.reduce(
      (a, b) => distance[a.id]! <= distance[b.id]! ? a : b,
    );
    if (distance[here.id] == double.infinity || here.id == to.id) break;
    open.remove(here);
    for (final next in open) {
      final hop = (next.position - here.position).distance;
      if (hop > laserRange) continue;
      final through = distance[here.id]! + hop;
      if (through < distance[next.id]!) {
        distance[next.id] = through;
        previous[next.id] = here;
      }
    }
  }
  if (distance[to.id] == double.infinity) return null;
  final chain = [to];
  while (chain.last.id != from.id) {
    chain.add(previous[chain.last.id]!);
  }
  return chain.reversed.toList();
}

/// The path traffic takes at [time]: up from the dish, over its hops, and
/// down to the gateway.
List<Offset>? routeAt(double time) => switch (hopsAt(time)) {
  final hops? => [dish, for (final hop in hops) hop.position, gateway],
  null => null,
};

/// How long a new route takes to draw in while the old one fades out.
const reroute = 0.6;

/// The latest route change around [time]: the route before it, over the
/// same satellites as they stand at [time], and how far the new route has
/// grown, from 0 just after the change to 1. The route before is null once
/// the change has finished or when there was none.
({List<Offset>? before, double growth}) rerouteAt(double time) {
  final now = _ids(hopsAt(time));
  for (var back = 0.02; back <= reroute; back += 0.02) {
    final hops = hopsAt(time - back);
    if (_ids(hops) == now) continue;
    return (
      before: switch (hops) {
        final hops? => [
          dish,
          for (final hop in hops) hop.positionAt(time),
          gateway,
        ],
        null => null,
      },
      growth: back / reroute,
    );
  }
  return (before: null, growth: 1);
}

String _ids(List<Satellite>? hops) =>
    hops?.map((hop) => hop.id).join(",") ?? "";

/// How far the link at [time] has grown towards its satellite, from 0 just
/// after a handover to 1.
double linkGrowth(double time) {
  final id = linkAt(time)?.id;
  for (var back = 0.02; back <= handover; back += 0.02) {
    if (linkAt(time - back)?.id != id) return back / handover;
  }
  return 1;
}

/// The stars, placed once: off the planet and off the rings, turning
/// with the sky round the planet's centre.
final stars = TileStars.scatter(
  center: planetCenter,
  area: const Rect.fromLTWH(fadeStart - 200, 0, 1040, 680),
  avoid: (point) {
    final distance = (point - planetCenter).distance;
    return distance < planetRadius + 48 ||
        rings.any((ring) => (distance - ring.radius).abs() < 40);
  },
);
