/// Scene 3's world: the path from the house in scene 2 to a server, and
/// Starlink's 15 second clock that rewires it.
///
/// The scene is set in scene 2's world and picks it up at [pathStart]
/// seconds, so the satellites stand where scene 2 left them. Satellites
/// never move here beyond their sway: a reconfiguration only changes which
/// links carry the path. Everything is a pure function a painter can draw
/// and a test can check.
library;

import "dart:math" as math;
import "dart:ui";

import "package:starlink/sky/flight.dart";

/// The scene 2 time this scene picks up at.
const pathStart = 30.0;

/// The laptop beside the house, and the point packets leave it from.
const laptopTurn = -0.27;
final laptopTop = onEarth(laptopTurn, const Offset(0, -64));

/// The server that stands where scene 2's Internet cloud floated, and the
/// point packets reach it at.
const serverTurn = internetTurn;
final serverTop = onEarth(serverTurn, const Offset(0, -150));

/// The satellites that can serve the dish: scene 2's left satellite, and
/// the one a handover moves the dish to. They stand right of the house, so
/// the route and its queues fill the middle of the sky.
const servingSpots = [Offset(575, 182), Offset(260, 250)];

/// The satellites the laser can reach the ground station through: scene
/// 2's main satellite, and one further right.
const relaySpots = [Offset(1500, 166), Offset(1960, 150)];

/// The places a packet passes on its way between the laptop and the
/// server.
enum PathNode {
  laptop,
  dish,
  serving0,
  serving1,
  relay0,
  relay1,
  station,
  server;

  bool get inSpace => switch (this) {
    serving0 || serving1 || relay0 || relay1 => true,
    laptop || dish || station || server => false,
  };

  /// Where this node stands, without its sway.
  Offset get spot => switch (this) {
    laptop => laptopTop,
    dish => houseDish,
    serving0 => servingSpots[0],
    serving1 => servingSpots[1],
    relay0 => relaySpots[0],
    relay1 => relaySpots[1],
    station => stationDish,
    server => serverTop,
  };

  /// Where this node stands at scene [time], satellites swaying.
  Offset at(double time) => switch (this) {
    serving0 => spot + sway(time, 2.1),
    serving1 => spot + sway(time, 5.2),
    relay0 => spot + sway(time, 0),
    relay1 => spot + sway(time, 4.3),
    _ => spot,
  };

  /// Where scene 2 had this node at its scene [time], without sway. The
  /// scene opens from there and the node glides home to [spot]; a node new
  /// to this scene is home from the start.
  Offset sceneTwoSpot(double time) => switch (this) {
    serving0 => fleetAt(1, time).$1 - sway(time, 2.1),
    relay0 => satelliteAt(1, time) - sway(time, 0),
    _ => spot,
  };
}

/// Which satellites carry the path: the one serving the dish and the one
/// the laser reaches the ground station through.
typedef PathRoute = ({int serving, int relay});

extension PathRouteNodes on PathRoute {
  PathNode get servingNode => serving == 0 ? .serving0 : .serving1;
  PathNode get relayNode => relay == 0 ? .relay0 : .relay1;

  /// The nodes of the space part of the route, from the dish down to the
  /// ground station.
  List<PathNode> get hops => [.dish, servingNode, relayNode, .station];

  /// Whether the route has a link straight between [a] and [b].
  bool links(PathNode a, PathNode b) {
    final nodes = hops;
    for (var index = 1; index < nodes.length; index++) {
      final (from, to) = (nodes[index - 1], nodes[index]);
      if ((from == a && to == b) || (from == b && to == a)) return true;
    }
    return false;
  }
}

/// The route after [ticks] reconfigurations. Each one changes a single
/// satellite, so the laser is redrawn every time: odd ones route the laser
/// through the other relay, even ones hand the dish over to the other
/// satellite.
PathRoute routeAfter(int ticks) =>
    (serving: (ticks ~/ 2) % 2, relay: ((ticks + 1) ~/ 2) % 2);

/// The second of each minute when Starlink reconfigures its network.
const reconfigurations = [12, 27, 42, 57];

/// How many reconfigurations a clock showing [seconds] has passed, counted
/// from its start at second 0.
int ticksAt(double seconds) {
  var ticks = 0;
  for (var minute = 0.0; minute <= seconds; minute += 60) {
    for (final mark in reconfigurations) {
      if (minute + mark <= seconds) ticks++;
    }
  }
  return ticks;
}

/// The first reconfiguration strictly after [seconds] on the clock.
double nextTickAfter(double seconds) {
  final minute = (seconds / 60).floor() * 60.0;
  for (final base in [minute, minute + 60]) {
    for (final mark in reconfigurations) {
      if (base + mark > seconds) return base + mark;
    }
  }
  return minute + 120 + reconfigurations.first;
}

/// The angle on the clock's dial for [seconds] past the minute: a full
/// turn a minute, starting at the top.
double dialAngle(double seconds) =>
    -math.pi / 2 + (seconds % 60) / 60 * math.pi * 2;

/// How a reconfiguration plays out on screen, in seconds after its tick.
///
/// The real break is about 50 ms (the paper's §4.4); the scene stretches
/// it so the eye can follow. The old links pull back, the sky stays empty
/// for a moment, and the new links shoot out and lock on.
abstract final class Rewire {
  /// The old links pull back into the satellites they still reach.
  static const pullBack = 0.3;

  /// The new links shoot out.
  static const shootFrom = 0.5;
  static const shootTo = 0.85;

  /// The link is up again: queues send and waiting packets move on.
  static const linkDown = 1.0;

  /// A ring blinks on the satellite the new link locks onto.
  static const lockTo = 1.15;

  /// Every satellite pulses at once at the tick.
  static const pulse = 0.6;
}

double ease(double t) {
  final x = t.clamp(0.0, 1.0);
  return x < 0.5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;
}
