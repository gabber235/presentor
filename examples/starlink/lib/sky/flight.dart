/// Scene 2's world: a plane over the edge of the tile planet, a satellite
/// above it, and the ground below with land for a house, an office and a
/// ground station, and ocean for a ship.
///
/// Everything is laid out on the 1920 by 1080 sky canvas, as pure functions
/// a painter can draw and a test can check.
library;

import "dart:math" as math;
import "dart:ui";

const earthCenter = Offset(960, 3800);
const earthRadius = 2940.0;

/// The side of one mosaic tile of the ground.
const earthTile = 24.0;

/// Where things stand on the ground, in radians right of the top.
const houseTurn = -0.205;
const shipTurn = -0.09;
const officeTurn = 0.035;
const stationTurn = 0.115;
const internetTurn = 0.248;

/// The point [local] of something standing upright on the ground at
/// [turn]: x along the ground, negative y up into the sky.
Offset onEarth(double turn, [Offset local = Offset.zero]) {
  final up = Offset(math.sin(turn), -math.cos(turn));
  final along = Offset(math.cos(turn), math.sin(turn));
  return earthCenter + up * (earthRadius - local.dy) + along * local.dx;
}

/// How far right of the top [point] lies, in radians.
double turnOf(Offset point) =>
    math.atan2(point.dx - earthCenter.dx, earthCenter.dy - point.dy);

/// How much the ground at [point] is sea: above 0.5 it is. A bay holds the
/// ship, and further seas lie off either side and below.
double seaness(Offset point) {
  double blob(double x, double y, double rx, double ry) => math.exp(
    -math.pow((point.dx - x) / rx, 2) - math.pow((point.dy - y) / ry, 2),
  );
  final wobble =
      0.12 * math.sin(point.dx * 0.021 + point.dy * 0.013) +
      0.08 * math.cos(point.dx * 0.009 - point.dy * 0.027);
  return blob(690, 1010, 290, 210) +
      blob(-330, 1120, 330, 260) +
      blob(2260, 1080, 360, 230) +
      blob(1500, 1330, 260, 160) +
      wobble;
}

/// Whether the ground at [point] is land.
bool isGroundLand(Offset point) => seaness(point) < 0.5;

/// How high the land at [point] is, from 0 to 1: rolling hills that sink
/// towards the coast.
double elevation(Offset point) {
  final roll =
      0.5 +
      0.3 * math.sin(point.dx * 0.0062 + point.dy * 0.0034) +
      0.24 * math.cos(point.dx * 0.0029 - point.dy * 0.0081);
  final inland = ((1 - seaness(point)) / 0.4).clamp(0.0, 1.0);
  final shore = inland * inland * (3 - 2 * inland);
  return roll.clamp(0.0, 1.0) * shore;
}

/// Where the dish on each thing sits, up where it can see the sky.
final houseDish = onEarth(houseTurn, const Offset(34, -112));
final shipDish = onEarth(shipTurn, const Offset(-80, -82));
final officeDish = onEarth(officeTurn, const Offset(30, -164));
final stationDish = onEarth(stationTurn, const Offset(0, -146));
final internetCloud = onEarth(internetTurn, const Offset(0, -190));

/// Where the plane rests once it has glided in.
const planeRest = Offset(880, 470);

/// The plane at [arrival] of its glide in, from 0 off the left edge to 1
/// at rest, on a gentle arc, bobbing with [time]: its centre and tilt.
(Offset, double) planeAt(double arrival, double time) {
  const start = Offset(-280, 660);
  const bend = Offset(300, 360);
  final t = arrival;
  Offset at(double t) =>
      start * ((1 - t) * (1 - t)) +
      bend * (2 * (1 - t) * t) +
      planeRest * (t * t);
  final heading = at(math.min(t + 0.01, 1)) - at(math.max(t - 0.01, 0));
  final bob = Offset(0, math.sin(time * 1.9) * 6 * t);
  final tilt = heading.distance == 0 ? 0.0 : heading.direction * (1 - t);
  return (at(t) + bob, tilt);
}

/// The dish on the plane's roof, for a plane at [center] tilted by [tilt].
Offset planeDish(Offset center, double tilt) =>
    center +
    Offset(
      40 * math.cos(tilt) + 30 * math.sin(tilt),
      40 * math.sin(tilt) - 30 * math.cos(tilt),
    );

/// The satellite at [arrival] of drifting in from the right, from 0 off
/// screen to 1 in place, drifting slowly left with [time].
Offset satelliteAt(double arrival, double time) {
  final drift = Offset(1320 - time * 4, 180 + time * 0.4);
  return drift + const Offset(820, -60) * (1 - arrival) + sway(time, 0);
}

/// The two satellites that come into view as the view pulls back, at
/// [arrival] of drifting down into place, drifting slowly with [time]:
/// one over the house and the ship, one beyond the ground station.
(Offset, Offset) fleetAt(double arrival, double time) {
  final drift = Offset(-time * 4, time * 0.4);
  final away = const Offset(0, -480) * (1 - arrival);
  return (
    const Offset(360, 170) + drift + away + sway(time, 2.1),
    const Offset(1900, 130) + drift + away + sway(time, 4.3),
  );
}

/// A slow, slight wander every way, different for every [phase], so the
/// satellites never sit perfectly still.
Offset sway(double time, double phase) => Offset(
  7 * math.sin(time * 0.61 + phase) + 3 * math.sin(time * 1.37 + phase * 2),
  6 * math.cos(time * 0.47 + phase * 1.3) + 2 * math.sin(time * 1.13 + phase),
);

/// The view at [zoom] out and [approach] towards the house: the canvas
/// point at the centre of the screen and how much the world is scaled.
(Offset, double) cameraAt(double zoom, double approach) {
  const centre = Offset(960, 540);
  final wide = Offset.lerp(centre, const Offset(960, 600), zoom)!;
  final scale = 1 - 0.22 * zoom;
  return (
    Offset.lerp(wide, houseDish + const Offset(0, 40), approach)!,
    scale + (1.6 - scale) * approach,
  );
}
