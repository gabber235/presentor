/// The packets on scene 3's path: where each one is, which queue it waits
/// in, and what a reconfiguration does to it.
///
/// The model follows the paper's §4.4. While the network rewires, the
/// queues send nothing, so they grow. Upload packets already in space ride
/// the link they were on back to the end that stays and wait there; download
/// packets on the half of a link next to the satellite that goes away are
/// lost, the download burst loss the paper measures, and the rest wait like
/// upload packets. Everything is computed afresh from the list of tick
/// times, so any moment can be drawn without history, forwards or back.
library;

import "dart:math" as math;
import "dart:ui";

import "package:starlink/sky/packet_path.dart";

/// How fast packets travel, in canvas units a second.
const packetSpeed = 420.0;

/// The time between two packets leaving the laptop, and the server.
const uploadSpacing = 0.62;
const downloadSpacing = 0.58;

/// How long a queue takes to send its head packet: slowly while short,
/// so a few packets always wait, and quickly once it has backed up.
double sendGap(int waiting) => waiting > 4 ? 0.22 : 0.9;

/// The time between two packets leaving a node they waited at.
const releaseGap = 0.15;

/// When the traffic starts, early enough to have settled by the time the
/// scene shows it.
const trafficStart = pathStart - 12;

/// A stretch of a packet's trip: from [from] towards [to] between [start]
/// and [end], covering the fraction of the link from [enter] to [leave].
/// A stretch where [from] equals [to] is the packet waiting at a node,
/// having come from [back].
class Leg {
  const Leg(
    this.from,
    this.to,
    this.start,
    this.end, {
    this.enter = 0,
    this.leave = 1,
    this.eased = false,
    this.back,
  });

  const Leg.wait(PathNode node, this.start, this.end, {required this.back})
    : from = node,
      to = node,
      enter = 0,
      leave = 0,
      eased = false;

  final PathNode from;
  final PathNode to;
  final double start;
  final double end;
  final double enter;
  final double leave;
  final bool eased;
  final PathNode? back;

  bool get waiting => from == to;

  /// How far along the link from [from] to [to] the packet is at [time].
  double fraction(double time) {
    final t = ((time - start) / (end - start)).clamp(0.0, 1.0);
    return enter + (leave - enter) * (eased ? ease(t) : t);
  }
}

/// One packet's trip, and when it was lost, if it was.
class Trip {
  Trip(this.legs, {this.lostAt = double.infinity});

  final List<Leg> legs;
  final double lostAt;

  /// How long a lost packet takes to fade out.
  static const fade = 0.3;

  double get end => math.min(legs.last.end, lostAt + fade);

  Leg? legAt(double time) {
    if (time < legs.first.start || time >= end) return null;
    for (final leg in legs) {
      // Between two legs the packet is inside a queue, shown by its
      // callout rather than on the path.
      if (time < leg.start) return null;
      if (time < leg.end) return leg;
    }
    return null;
  }

  double alphaAt(double time) =>
      time < lostAt ? 1 : 1 - ((time - lostAt) / fade).clamp(0.0, 1.0);
}

/// One packet's time in a queue: it joins at [joined] and is sent at
/// [sent].
typedef Stay = ({int id, double joined, double sent});

/// A packet as a queue's callout shows it: its slot counted from the head,
/// and how visible it is.
typedef Slot = ({int id, double slot, double alpha});

/// The packets of scene 3 up to a moment, given the scene times of the
/// reconfigurations so far.
class PathTraffic {
  PathTraffic({required List<double> ticks, required this.now})
    : _ticks = ticks {
    _upload();
    _download();
  }

  final List<double> _ticks;
  final double now;

  final List<Trip> uploads = [];
  final List<Trip> downloads = [];
  final List<Stay> uploadQueue = [];
  final List<Stay> downloadQueue = [];

  /// When the last packet waiting at each node left it.
  final Map<PathNode, double> _released = {};

  int _ticksBy(double time) {
    var count = 0;
    for (final tick in _ticks) {
      if (tick <= time) count++;
    }
    return count;
  }

  PathRoute _routeAt(double time) => routeAfter(_ticksBy(time));

  /// The tick whose link break [time] falls in, if any.
  double? _breakAt(double time) {
    for (final tick in _ticks) {
      if (time >= tick && time < tick + Rewire.linkDown) return tick;
    }
    return null;
  }

  /// The first tick strictly inside the span from [from] to [to].
  double? _tickWithin(double from, double to) {
    for (final tick in _ticks) {
      if (tick > from && tick < to) return tick;
    }
    return null;
  }

  static double _duration(PathNode from, PathNode to) =>
      (to.spot - from.spot).distance / packetSpeed;

  /// The trip of a packet from position [from] to position [to] of the
  /// route [nodes] picks, leaving at [time]. On a link a reconfiguration
  /// takes away, the packet rides to the end that stays and waits there for
  /// the new link, unless it is [lossy] and nearer the end that goes.
  (List<Leg>, double time, double lost) _travel(
    List<PathNode> Function(PathRoute route) nodes,
    int from,
    int to,
    double leaving, {
    required bool lossy,
  }) {
    final legs = <Leg>[];
    var time = leaving;
    var index = from;
    var node = nodes(_routeAt(time))[index];
    var back = node;
    while (index < to) {
      final next = nodes(_routeAt(time))[index + 1];
      final space = node.inSpace || next.inSpace;
      if (space) {
        if (_breakAt(time) case final tick?) {
          // Packets waiting at a node leave it one after another.
          final until = math.max(
            tick + Rewire.linkDown,
            (_released[node] ?? double.negativeInfinity) + releaseGap,
          );
          _released[node] = until;
          legs.add(Leg.wait(node, time, until, back: back));
          time = until;
          continue;
        }
      }
      final duration = _duration(node, next);
      final tick = space ? _tickWithin(time, time + duration) : null;
      if (tick != null && !routeAfter(_ticksBy(tick)).links(node, next)) {
        final at = (tick - time) / duration;
        final forward = _stays(next, tick);
        // A lossy packet on the half of the link next to the satellite
        // that goes away is lost with it.
        final nearGone = forward ? at < 0.5 : at >= 0.5;
        if (lossy && nearGone) {
          legs.add(Leg(node, next, time, time + duration));
          return (legs, time + duration, tick);
        }
        legs.add(Leg(node, next, time, tick, leave: at));
        legs.add(
          Leg(
            node,
            next,
            tick,
            tick + Rewire.pullBack,
            enter: at,
            leave: forward ? 1 : 0,
            eased: true,
          ),
        );
        if (forward) {
          back = node;
          node = next;
          index++;
        }
        time = tick + Rewire.pullBack;
        continue;
      }
      legs.add(Leg(node, next, time, time + duration));
      time += duration;
      back = node;
      node = next;
      index++;
    }
    return (legs, time, double.infinity);
  }

  /// Whether [node] is still on the route after the tick at [tick].
  bool _stays(PathNode node, double tick) =>
      !node.inSpace || routeAfter(_ticksBy(tick)).hops.contains(node);

  /// When a queue sends each packet that [joins] it, in the order they
  /// join: never while a link is down.
  List<double> _sendTimes(List<double> joins) {
    final sends = <double>[];
    var last = double.negativeInfinity;
    var joined = 0;
    for (var index = 0; index < joins.length; index++) {
      while (joined < joins.length && joins[joined] <= last) {
        joined++;
      }
      final waiting = math.max(0, joined - index);
      var send = math.max(joins[index], last + sendGap(waiting));
      if (_breakAt(send) case final tick?) send = tick + Rewire.linkDown;
      sends.add(send);
      last = send;
    }
    return sends;
  }

  void _upload() {
    final joins = <double>[];
    final before = <List<Leg>>[];
    for (var start = trafficStart; start <= now; start += uploadSpacing) {
      final arrive = start + _duration(.laptop, .dish);
      before.add([Leg(.laptop, .dish, start, arrive)]);
      joins.add(arrive);
    }
    final sends = _sendTimes(joins);
    for (var id = 0; id < joins.length; id++) {
      uploadQueue.add((id: id, joined: joins[id], sent: sends[id]));
      final (legs, _, _) = _travel(
        (route) => [...route.hops, .server],
        0,
        4,
        sends[id],
        lossy: false,
      );
      uploads.add(Trip([...before[id], ...legs]));
    }
  }

  void _download() {
    final arrivals = <(double, List<Leg>)>[];
    for (var start = trafficStart; start <= now; start += downloadSpacing) {
      final (legs, arrive, lost) = _travel(
        (route) => [.server, ...route.hops.reversed.take(3)],
        0,
        3,
        start,
        lossy: true,
      );
      if (lost.isFinite) {
        downloads.add(Trip(legs, lostAt: lost));
      } else {
        arrivals.add((arrive, legs));
      }
    }
    arrivals.sort((a, b) => a.$1.compareTo(b.$1));
    final sends = _sendTimes([for (final (arrive, _) in arrivals) arrive]);
    for (final (id, (arrive, legs)) in arrivals.indexed) {
      downloadQueue.add((id: id, joined: arrive, sent: sends[id]));
      final (after, _, lost) = _travel(
        (route) => [route.servingNode, .dish, .laptop],
        0,
        2,
        sends[id],
        lossy: true,
      );
      downloads.add(Trip([...legs, ...after], lostAt: lost));
    }
  }
}

/// How long a packet takes to slide one slot forward, into the queue, and
/// out of it.
const _shift = 0.25;
const _enter = 0.3;
const _leave = 0.35;

/// The packets a queue holds at [time], as its callout draws them.
List<Slot> slotsAt(List<Stay> queue, double time, {required int slots}) {
  final shown = <Slot>[];
  var ahead = 0.0;
  for (final stay in queue) {
    if (stay.joined > time) break;
    if (time >= stay.sent + _leave) continue;
    if (time >= stay.sent) {
      final out = ((time - stay.sent) / _leave).clamp(0.0, 1.0);
      shown.add((id: stay.id, slot: -1.2 * ease(out), alpha: 1 - out));
      ahead += 1 - ((time - stay.sent) / _shift).clamp(0.0, 1.0);
      continue;
    }
    final settled = ahead;
    final entering = ((time - stay.joined) / _enter).clamp(0.0, 1.0);
    final from = math.max(settled, slots.toDouble());
    shown.add((
      id: stay.id,
      slot: from + (settled - from) * ease(entering),
      alpha: entering,
    ));
    ahead += 1;
  }
  return shown;
}

/// How many packets a queue holds at [time].
int waitingAt(List<Stay> queue, double time) =>
    queue.where((stay) => stay.joined <= time && time < stay.sent).length;

/// Where a packet on [leg] is at traffic [time], [lane] units to the left
/// of its link so traffic each way keeps its own side, or [stack] places
/// behind a node it waits at. The nodes sway with scene time [swayAt].
Offset legPosition(
  Leg leg,
  double time, {
  required double lane,
  required int stack,
  required double swayAt,
}) {
  final from = leg.from.at(swayAt);
  if (leg.waiting) {
    final back = (leg.back ?? leg.from).at(swayAt) - from;
    final away = back.distance == 0 ? Offset.zero : back / back.distance;
    return from + away * (34.0 + 24 * stack);
  }
  final to = leg.to.at(swayAt);
  final along = to - from;
  final normal = along.distance == 0
      ? Offset.zero
      : Offset(along.dy, -along.dx) / along.distance;
  return Offset.lerp(from, to, leg.fraction(time))! + normal * lane;
}
