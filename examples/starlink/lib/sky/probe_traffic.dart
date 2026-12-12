/// The packets of scene 5's measurement: a stream from the computer behind
/// the dish, through Starlink, to the server, as the paper's tool sees it.
///
/// Inside Starlink every packet waits in one first in, first out queue.
/// The queue serves slower and faster in turns, so it swells and drains;
/// a lost packet waits like any other and is dropped when it reaches the
/// head, the paper's head drop (§4.1). Everything is computed afresh from
/// the stream time, so any moment can be drawn without history.
library;

import "dart:math" as math;

import "package:starlink/sky/path_traffic.dart";

/// The time between two packets leaving the computer.
const probeGap = 0.26;

/// How long a packet takes from the computer to Starlink, and from
/// Starlink to the server.
const probeTravel = 0.74;

/// How long the head of the queue takes to send a packet at stream time
/// [time]. Every [_stallPeriod] seconds the link stalls for a few seconds,
/// and the queue climbs fast to around 10, never past 12; between stalls
/// it serves faster than packets come in and drains. A quick wobble keeps
/// every climb, peak and fall uneven.
double probeService(double time) {
  final stall = math.max(0.0, math.sin(2 * math.pi * time / _stallPeriod));
  final wobble = 1 + 0.45 * math.sin(time * 7.3) * math.sin(time * 2.9 + 1.3);
  return probeGap * (0.6 + 5.5 * stall * stall) * wobble;
}

/// Seconds from one stall of the link to the next.
const _stallPeriod = 8.0;

/// How long dropping a lost packet from the head takes.
const _dropTime = 0.04;

/// Whether packet [id] is lost.
bool probeLost(int id) => id % 11 == 7 || id % 17 == 3;

/// One packet: when it leaves the computer, joins the queue, leaves the
/// queue (sent on, or dropped when [lost]) and reaches the server.
typedef Probe = ({
  int id,
  double send,
  double enter,
  double exit,
  double arrive,
  bool lost,
});

/// Every packet sent up to stream time [until].
List<Probe> probesUntil(double until) {
  final probes = <Probe>[];
  var free = double.negativeInfinity;
  for (var id = 0; id * probeGap <= until; id++) {
    final send = id * probeGap;
    final enter = send + probeTravel;
    final start = math.max(enter, free);
    final lost = probeLost(id);
    final exit = start + (lost ? _dropTime : probeService(start));
    free = exit;
    probes.add((
      id: id,
      send: send,
      enter: enter,
      exit: exit,
      arrive: exit + probeTravel,
      lost: lost,
    ));
  }
  return probes;
}

/// The queue's stays, for [slotsAt] and [waitingAt].
List<Stay> probeQueue(List<Probe> probes) => [
  for (final probe in probes)
    (id: probe.id, joined: probe.enter, sent: probe.exit),
];
