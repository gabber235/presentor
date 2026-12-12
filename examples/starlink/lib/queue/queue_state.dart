/// The bookkeeping of a router queue, without any animation.
///
/// A [QueueState] is a value: every operation returns the queue after it
/// and reports what happened as a [Change]; the slide decides how and when
/// each change is shown.
library;

import "dart:math" as math;

import "package:flutter/foundation.dart";

/// What a full queue does with the next packet that arrives.
enum DropPolicy {
  /// The packet that arrives is turned away.
  tail,

  /// The packet that arrives gets in and the oldest queued one is dropped.
  head,
}

@immutable
class Packet {
  const Packet(this.id, this.arrivedAt, {this.flow = 0});

  /// Counts up from 1 in order of arrival.
  final int id;

  /// The queue time at which the packet arrived.
  final double arrivedAt;

  /// The flow the packet belongs to, for a queue shared by several; a
  /// queue of one flow leaves it at 0.
  final int flow;

  @override
  bool operator ==(Object other) =>
      other is Packet &&
      other.id == id &&
      other.arrivedAt == arrivedAt &&
      other.flow == flow;

  @override
  int get hashCode => Object.hash(id, arrivedAt, flow);

  @override
  String toString() => "Packet($id)";
}

/// What one operation did to the queue.
sealed class Change {
  const Change();
}

/// Nothing happened: there was nothing to send, or nothing to move.
class Unchanged extends Change {
  const Unchanged();
}

/// [packet] joined the back of the queue at [slot] (0 is the front).
class Joined extends Change {
  const Joined(this.packet, this.slot);

  final Packet packet;
  final int slot;
}

/// Tail drop turned [packet] away.
class Bounced extends Change {
  const Bounced(this.packet);

  final Packet packet;
}

/// Head drop let [packet] in at [slot] and dropped [dropped] from the
/// front.
class Pushed extends Change {
  const Pushed(this.packet, this.slot, this.dropped);

  final Packet packet;
  final int slot;
  final Packet dropped;
}

/// The front packet was taken off to be sent and the line moved up.
class Sent extends Change {
  const Sent(this.packet);

  final Packet packet;
}

/// Active queue management threw [packet] away from [slot] (0 is the
/// front), before the queue was full; the packets behind it moved up as
/// after a send, but nothing went out, so it cost the link no time.
class Discarded extends Change {
  const Discarded(this.packet, this.slot);

  final Packet packet;
  final int slot;
}

/// Flow queuing moved [packet] from slot [from] to the front, ahead of the
/// other flows' packets, which each moved back one.
class Skipped extends Change {
  const Skipped(this.packet, this.from);

  final Packet packet;
  final int from;
}

/// How one packet left the queue, which the live chart plots: sent after
/// waiting [delay] seconds, or dropped when [delay] is null.
@immutable
class Sample {
  const Sample.sent(this.packet, this.at, double this.delay);

  const Sample.dropped(this.packet, this.at) : delay = null;

  /// The number of the packet.
  final int packet;
  final double at;
  final double? delay;

  bool get isDrop => delay == null;

  @override
  bool operator ==(Object other) =>
      other is Sample &&
      other.packet == packet &&
      other.at == at &&
      other.delay == delay;

  @override
  int get hashCode => Object.hash(packet, at, delay);
}

/// What became of a packet, by its number.
enum Fate {
  /// It has not arrived yet.
  waiting,

  /// It waits in the queue.
  queued,

  /// The queue dropped it.
  dropped,

  /// The link sent it.
  sent,
}

/// A queue of [capacity] slots at one moment: who waits in it, what it has
/// sent and dropped so far, and its clock.
///
/// It is a value. [arrive], [send], [discard] and [skipAhead] leave it as
/// it is and return the queue after the operation with the [Change] that
/// happened, so the same operations on equal queues always give equal
/// queues, and a queue kept in a signal comes back whole with a jump or a
/// step back.
///
/// The queue keeps its own clock in seconds, independent of how long the
/// choreography takes: packets arrive [arrivalGap] apart and the link sends
/// one every [serviceTime], and no operation happens before the one applied
/// before it. Waiting times and the live chart follow that clock, so a
/// replay gives the same numbers and a queue that is fed faster than it
/// sends shows growing delays once arrivals stop.
///
/// A packet arriving at a full queue is handled by [policy]; until the
/// scene picks one, that arrival is a mistake in the script and throws.
@immutable
class QueueState {
  /// An empty queue on which nothing has happened yet.
  const QueueState({
    this.capacity = 8,
    this.arrivalGap = 1,
    this.serviceTime = 1,
    this.policy,
  }) : packets = const [],
       history = const [],
       nextId = 1,
       lastArrival = null,
       lastSend = null,
       now = 0;

  const QueueState._({
    required this.capacity,
    required this.arrivalGap,
    required this.serviceTime,
    required this.policy,
    required this.packets,
    required this.history,
    required this.nextId,
    required this.lastArrival,
    required this.lastSend,
    required this.now,
  });

  final int capacity;

  /// Queue seconds between two arrivals.
  final double arrivalGap;

  /// Queue seconds the link takes to send one packet.
  final double serviceTime;

  /// What a full queue does with a newcomer, once the scene has said.
  final DropPolicy? policy;

  /// The queued packets, front first.
  final List<Packet> packets;

  /// Every packet sent or dropped so far, oldest first.
  final List<Sample> history;

  /// The number the next packet to arrive gets.
  final int nextId;

  /// The queue time of the latest arrival, null before the first.
  final double? lastArrival;

  /// The queue time of the latest send, null before the first.
  final double? lastSend;

  /// Queue time in seconds: the moment of the latest arrival or send.
  final double now;

  bool get isFull => packets.length >= capacity;

  /// How long [packet] has waited so far.
  double ageOf(Packet packet) => now - packet.arrivedAt;

  /// How many packets the link has sent so far.
  int get sent => history.where((sample) => !sample.isDrop).length;

  /// How many packets the queue has dropped so far.
  int get dropped => history.where((sample) => sample.isDrop).length;

  /// For each packet the link sent, in order, the share of the packets
  /// that left with it that the queue dropped: those dropped since the
  /// packet sent before it, out of them and itself. A queue that drops
  /// every other packet gives 0.5; one that only sends gives 0.
  List<double> get lossShares {
    final shares = <double>[];
    var drops = 0;
    for (final sample in history) {
      if (sample.isDrop) {
        drops++;
      } else {
        shares.add(drops / (drops + 1));
        drops = 0;
      }
    }
    return shares;
  }

  /// The flow the next packet belongs to when the packets arriving belong
  /// to [flows] in turn, by their number: each flow gets the share of the
  /// arrivals it has places in [flows].
  int flowIn(List<int> flows) => flows[(nextId - 1) % flows.length];

  /// What became of the packet numbered [id].
  Fate fateOf(int id) {
    if (id >= nextId) return Fate.waiting;
    if (packets.any((packet) => packet.id == id)) return Fate.queued;
    return history.any((sample) => sample.packet == id && sample.isDrop)
        ? Fate.dropped
        : Fate.sent;
  }

  /// This queue with [policy] for the arrivals at a full queue from now on.
  QueueState withPolicy(DropPolicy policy) => _with(policy: policy);

  /// This queue with packets arriving [arrivalGap] apart from now on.
  QueueState withArrivalGap(double arrivalGap) => _with(arrivalGap: arrivalGap);

  /// A new packet of [flow] arrives.
  ///
  /// Throws a [StateError] when the queue is full and no [policy] says
  /// what to do with it.
  (QueueState, Change) arrive({int flow = 0}) {
    final policy = this.policy;
    if (isFull && policy == null) {
      throw StateError(
        "Packet $nextId arrives at a full queue before a drop policy is set",
      );
    }
    final last = lastArrival;
    final at = _notBeforeNow(last == null ? now : last + arrivalGap);
    final packet = Packet(nextId, at, flow: flow);
    final arrived = _with(nextId: nextId + 1, lastArrival: at, now: at);
    if (!isFull) {
      return (
        arrived._with(packets: [...packets, packet])._checked(),
        Joined(packet, packets.length),
      );
    }
    switch (policy!) {
      case DropPolicy.tail:
        return (
          arrived
              ._with(history: [...history, Sample.dropped(packet.id, at)])
              ._checked(),
          Bounced(packet),
        );
      case DropPolicy.head:
        return (
          arrived
              ._with(
                packets: [...packets.skip(1), packet],
                history: [...history, Sample.dropped(packets.first.id, at)],
              )
              ._checked(),
          Pushed(packet, packets.length - 1, packets.first),
        );
    }
  }

  /// Takes the front packet off the queue to send it.
  (QueueState, Change) send() {
    if (packets.isEmpty) return (this, const Unchanged());
    final packet = packets.first;
    final last = lastSend;
    final at = _notBeforeNow(last == null ? now : last + serviceTime);
    return (
      _with(
        packets: packets.sublist(1),
        history: [
          ...history,
          Sample.sent(packet.id, at, at - packet.arrivedAt),
        ],
        lastSend: at,
        now: at,
      )._checked(),
      Sent(packet),
    );
  }

  /// Active queue management drops a packet, if there is one, at the
  /// current queue time: the front packet, or with [sparing] the oldest
  /// packet of another flow than that one. Drops per flow spare a flow
  /// only while another has a packet waiting; when every queued packet
  /// belongs to the spared flow, its front packet goes.
  (QueueState, Change) discard({int? sparing}) {
    if (packets.isEmpty) return (this, const Unchanged());
    final slot = math.max(
      0,
      packets.indexWhere((packet) => packet.flow != sparing),
    );
    final packet = packets[slot];
    return (
      _with(
        packets: [...packets.take(slot), ...packets.skip(slot + 1)],
        history: [...history, Sample.dropped(packet.id, now)],
      )._checked(),
      Discarded(packet, slot),
    );
  }

  /// Flow queuing moves the oldest queued packet of [flow] to the front,
  /// ahead of the other flows' packets, so it is the next to leave. Nothing
  /// changes when that packet is already at the front or the flow has none
  /// queued.
  ///
  /// The front is still the packet a head drop takes, whichever flow it
  /// belongs to (§4.5).
  (QueueState, Change) skipAhead(int flow) {
    final slot = packets.indexWhere((packet) => packet.flow == flow);
    if (slot <= 0) return (this, const Unchanged());
    final packet = packets[slot];
    return (
      _with(
        packets: [packet, ...packets.take(slot), ...packets.skip(slot + 1)],
      )._checked(),
      Skipped(packet, slot),
    );
  }

  /// Operations happen in the order they are applied, so none happens
  /// before the queue clock.
  double _notBeforeNow(double at) => at < now ? now : at;

  QueueState _with({
    double? arrivalGap,
    DropPolicy? policy,
    List<Packet>? packets,
    List<Sample>? history,
    int? nextId,
    double? lastArrival,
    double? lastSend,
    double? now,
  }) => QueueState._(
    capacity: capacity,
    arrivalGap: arrivalGap ?? this.arrivalGap,
    serviceTime: serviceTime,
    policy: policy ?? this.policy,
    packets: packets == null ? this.packets : List.unmodifiable(packets),
    history: history == null ? this.history : List.unmodifiable(history),
    nextId: nextId ?? this.nextId,
    lastArrival: lastArrival ?? this.lastArrival,
    lastSend: lastSend ?? this.lastSend,
    now: now ?? this.now,
  );

  /// Fails fast when the bookkeeping itself went wrong, so a broken scene
  /// throws instead of animating nonsense.
  QueueState _checked() {
    if (packets.length > capacity) {
      throw StateError(
        "The queue holds ${packets.length} packets in $capacity slots",
      );
    }
    // Flows may pass each other, but each flow keeps its own order.
    final lastOfFlow = <int, Packet>{};
    for (final after in packets) {
      final before = lastOfFlow[after.flow];
      lastOfFlow[after.flow] = after;
      if (before == null) continue;
      if (after.id <= before.id || after.arrivedAt < before.arrivedAt) {
        throw StateError("$after is queued behind $before out of order");
      }
    }
    if (history.length >= 2 &&
        history.last.at < history[history.length - 2].at) {
      throw StateError("The chart went back in time");
    }
    return this;
  }

  @override
  bool operator ==(Object other) =>
      other is QueueState &&
      other.nextId == nextId &&
      other.now == now &&
      other.lastArrival == lastArrival &&
      other.lastSend == lastSend &&
      other.capacity == capacity &&
      other.arrivalGap == arrivalGap &&
      other.serviceTime == serviceTime &&
      other.policy == policy &&
      listEquals(other.packets, packets) &&
      listEquals(other.history, history);

  @override
  int get hashCode => Object.hash(
    capacity,
    arrivalGap,
    serviceTime,
    policy,
    Object.hashAll(packets),
    Object.hashAll(history),
    nextId,
    lastArrival,
    lastSend,
    now,
  );

  @override
  String toString() =>
      "QueueState(${packets.map((packet) => packet.id).join(" ")} "
      "in $capacity slots, now $now)";
}
