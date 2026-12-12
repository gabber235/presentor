import "package:flutter_test/flutter_test.dart";
import "package:starlink/queue/queue_state.dart";

extension on QueueState {
  List<int> get ids => [for (final packet in packets) packet.id];

  /// The queue after [count] more arrivals.
  QueueState arrived([int count = 1]) {
    var queue = this;
    for (var packet = 0; packet < count; packet++) {
      queue = queue.arrive().$1;
    }
    return queue;
  }

  /// The queue after [count] more sends.
  QueueState sending([int count = 1]) {
    var queue = this;
    for (var packet = 0; packet < count; packet++) {
      queue = queue.send().$1;
    }
    return queue;
  }

  QueueState drained() => sending(packets.length);

  QueueState filled() => arrived(capacity - packets.length);
}

QueueState _full(DropPolicy policy) =>
    const QueueState(capacity: 4).arrived(4).withPolicy(policy);

void main() {
  test("packets join the back and leave from the front", () {
    final (queue, sent) = const QueueState(capacity: 4).arrived(2).send();

    expect(
      (sent as Sent).packet.id,
      equals(1),
      reason: "The packet that arrived first should be sent first",
    );
    expect(queue.ids, equals([2]), reason: "The rest should move up");
  });

  test("a full queue without a drop policy refuses the next packet", () {
    final queue = const QueueState(capacity: 4).arrived(4);

    expect(
      queue.arrive,
      throwsStateError,
      reason: "The scene must pick tail or head drop before overfilling",
    );
  });

  test("tail drop turns away the newcomer and keeps the queue", () {
    final (queue, change) = _full(DropPolicy.tail).arrive();

    expect(change, isA<Bounced>(), reason: "The newcomer should bounce");
    expect(queue.ids, equals([1, 2, 3, 4]), reason: "The queue is unchanged");
    expect(
      queue.history.last.isDrop,
      isTrue,
      reason: "The chart should count the drop",
    );
  });

  test("head drop lets the newcomer in and drops the front", () {
    final (queue, change as Pushed) = _full(DropPolicy.head).arrive();

    expect(change.dropped.id, equals(1), reason: "The oldest should drop");
    expect(queue.ids, equals([2, 3, 4, 5]), reason: "The newcomer is in");
    expect(change.slot, equals(3), reason: "It joins at the back");
  });

  test("packets arrive a gap apart and are sent a service time apart", () {
    final queue = const QueueState(arrivalGap: 0.5, serviceTime: 1).arrived(3);

    expect(
      [for (final packet in queue.packets) packet.arrivedAt],
      equals([0, 0.5, 1]),
      reason: "Arrivals should be stamped one gap apart",
    );
    expect(
      [for (final sample in queue.sending(2).history) sample.at],
      equals([1, 2]),
      reason:
          "Sends applied after the last arrival come after it, one service "
          "time apart",
    );
  });

  test("draining an overfed queue shows each packet waiting longer", () {
    final queue = const QueueState(
      arrivalGap: 0.5,
      serviceTime: 1,
    ).arrived(8).drained();
    final delays = [for (final sample in queue.history) sample.delay!];

    expect(
      delays,
      orderedEquals([...delays]..sort()),
      reason:
          "Packets that arrive faster than they leave wait longer and longer",
    );
    expect(
      delays.last,
      greaterThan(delays.first),
      reason: "The last packet should have waited longest",
    );
  });

  test(
    "draining after the whole scene ramps the delay up and the loss down",
    () {
      var queue = const QueueState(arrivalGap: 0.9).arrived(3);
      for (var round = 0; round < 3; round++) {
        queue = queue.arrived().sending().arrived(2).sending(2);
      }
      queue = queue.withArrivalGap(0.5).filled();
      for (var round = 0; round < 4; round++) {
        queue = queue.sending().arrived();
      }
      queue = queue.withPolicy(DropPolicy.tail).arrived();
      for (var round = 0; round < 4; round++) {
        queue = queue.sending().arrived(2);
      }
      queue = queue.withPolicy(DropPolicy.head).filled().arrived();
      for (var round = 0; round < 6; round++) {
        queue = queue.arrived().sending().arrived();
      }
      final drainFrom = queue.history.length;
      final lastDrop = queue.history.lastWhere((sample) => sample.isDrop).at;
      final drained = queue.drained().history.sublist(drainFrom);
      final delays = [for (final sample in drained) sample.delay!];

      expect(
        delays,
        orderedEquals([...delays]..sort()),
        reason: "Without arrivals each packet should have waited longer",
      );
      expect(
        drained.last.at - lastDrop,
        greaterThan(4),
        reason:
            "The queue clock should run on past the last drop while draining",
      );
    },
  );

  test("an event never happens before the one applied before it", () {
    final queue = const QueueState(
      arrivalGap: 0.5,
      serviceTime: 1,
    ).arrived(4).sending().arrived();
    final times = [
      for (final packet in queue.packets) packet.arrivedAt,
      for (final sample in queue.history) sample.at,
    ];

    expect(
      queue.history.single.at,
      greaterThanOrEqualTo(1.5),
      reason: "A send applied after the fourth arrival comes after it",
    );
    expect(
      queue.packets.last.arrivedAt,
      greaterThanOrEqualTo(queue.history.single.at),
      reason: "An arrival applied after the send comes after it",
    );
    expect(times, isNotEmpty, reason: "Setup: there should be events");
  });

  test("a discard that spares a flow drops the oldest packet of another "
      "flow, and its own front only when no other waits", () {
    var queue = const QueueState(capacity: 4);
    for (final flow in [1, 0, 1, 0]) {
      queue = queue.arrive(flow: flow).$1;
    }

    final (spared, change) = queue.discard(sparing: 1);
    expect((change as Discarded).packet.id, 2);
    expect(change.slot, 1);
    expect(spared.ids, [1, 3, 4]);

    final (alone, last) = spared.discard(sparing: 1).$1.discard(sparing: 1);
    expect(
      (last as Discarded).packet.id,
      1,
      reason: "With only flow 1 left, its front packet goes",
    );
    expect(alone.ids, [3]);
  });

  test("an operation leaves the queue it was applied to as it was", () {
    final before = _full(DropPolicy.head);
    final same = _full(DropPolicy.head);
    before
      ..arrive()
      ..send()
      ..discard()
      ..skipAhead(0);

    expect(
      before,
      equals(same),
      reason: "A queue is a value, so an operation should not change it",
    );
    expect(before.ids, equals([1, 2, 3, 4]));
    expect(before.history, isEmpty);
  });

  test("the same operations give equal queues", () {
    QueueState played() =>
        _full(DropPolicy.head).arrived(2).sending().discard().$1.arrived();

    expect(played(), equals(played()));
    expect(played().hashCode, equals(played().hashCode));
    expect(
      played().arrived(),
      isNot(equals(played())),
      reason: "One more arrival should make a different queue",
    );
    expect(
      played().withArrivalGap(0.5),
      isNot(equals(played())),
      reason: "A different gap should make a different queue",
    );
  });

  test("the queue knows what became of every packet, by its number", () {
    // 1 is pushed out by 5, 2 is sent, 3 is discarded, 4 and 5 wait.
    final head = _full(DropPolicy.head).arrived().sending().discard().$1;
    expect(
      [for (var id = 1; id <= 6; id++) head.fateOf(id)],
      [
        Fate.dropped,
        Fate.sent,
        Fate.dropped,
        Fate.queued,
        Fate.queued,
        Fate.waiting,
      ],
    );
    expect(head.dropped, 2);
    expect(head.sent, 1);

    // Under tail drop it is the newcomer, 5, that is gone.
    final tail = _full(DropPolicy.tail).arrived().sending();
    expect(
      [for (var id = 1; id <= 5; id++) tail.fateOf(id)],
      [Fate.sent, Fate.queued, Fate.queued, Fate.queued, Fate.dropped],
    );
  });

  test("each sent packet carries the share dropped since the one before", () {
    // 1 is pushed out and 2 sent; 6 fills the gap, 7 and 8 push out 3
    // and 4, and 5 is sent; then 6 goes with nothing dropped.
    final queue = _full(
      DropPolicy.head,
    ).arrived().sending().arrived(3).sending(2);
    expect(queue.lossShares, [0.5, 2 / 3, 0.0]);
  });

  test("a send or a discard on an empty queue changes nothing", () {
    const queue = QueueState();

    for (final (after, change) in [queue.send(), queue.discard()]) {
      expect(after, equals(queue));
      expect(change, isA<Unchanged>());
    }
  });
}
