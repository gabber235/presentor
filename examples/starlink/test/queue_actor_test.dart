import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:starlink/burst/rail_zoom.dart";
import "package:starlink/queue/queue_actor.dart";
import "package:starlink/queue/queue_director.dart";
import "package:starlink/queue/queue_state.dart";
import "package:starlink/queue/tap.dart";

final _stage = QueueStage("actor_test");
final _queue = QueueActor(
  "test queue",
  _stage,
  const RailPlace(Offset(1000, 200), 100),
);

final _tappedStage = QueueStage("tapped_test");
final _tap = Tap("tapped_test");
final _tapped = QueueActor(
  "tapped queue",
  _tappedStage,
  const RailPlace(Offset(1000, 500), 100),
  tap: _tap,
);

class _Chapter extends Slide {
  const _Chapter(this.generator, {this.id = "_Chapter"});

  @override
  final String id;

  final AnimationGenerator generator;

  @override
  Iterable<Performer> animation(AnimationRef ref) => generator(ref);
}

/// Brings the queue on stage and waits; a test names its traffic.
Iterable<Performer> _enters(AnimationRef ref) sync* {
  yield* ref.stage("enter", (ref) sync* {
    yield* ref(_queue.fadeIn(duration: Duration.zero));
  });
}

/// Brings the queue on stage under a sender that floods it.
Iterable<Performer> _floods(AnimationRef ref) sync* {
  yield* ref.stage("flood", (ref) sync* {
    yield* ref(_queue.fadeIn(duration: Duration.zero));
    ref.set(_queue.traffic, const Flooding());
    yield* ref.waitFor(2.seconds);
  });
}

Iterable<Performer> _waits(AnimationRef ref) sync* {
  yield* ref.stage("wait", (ref) sync* {});
}

extension on Presentor {
  /// Plays on for [time] in 10 ms frames.
  void play(Duration time) {
    final until = elapsed + time;
    while (elapsed < until) {
      tick(elapsed + 10.ms);
    }
  }

  QueueState get queue => signals.read(_stage.queue);

  /// Where the tile of packet [id] is, in slots, or null without one.
  double? tileOf(int id) {
    for (final tile in _stage.sprites) {
      if (signals.read(tile.packet) == id) return signals.read(tile.x);
    }
    return null;
  }

  /// Whether every tile stands still in the slot of its packet.
  bool get atRest {
    final slots = {
      for (final (slot, packet) in queue.packets.indexed) packet.id: slot,
    };
    return _stage.sprites.every((tile) {
      final id = signals.read(tile.packet);
      return id == 0 ||
          (signals.read(tile.x) == slots[id] &&
              signals.read(tile.opacity) == 1 &&
              signals.read(tile.stretchX) == 1);
    });
  }

  set traffic(Traffic traffic) => signals.set(_queue.traffic, traffic);
}

void main() {
  Presentor present(
    List<Slide> deck, {
    PresentationPosition start = PresentationPosition.start,
  }) {
    final presentor = Presentor(signals: Signals(), slides: deck, start: start);
    addTearDown(presentor.dispose);
    return presentor..tick(Duration.zero);
  }

  test("a queue at rest does nothing", () {
    final presentor = present(const [_Chapter(_enters)])..play(3.seconds);

    expect(presentor.queue.nextId, 1);
    expect(presentor.queue.sent, 0);
  });

  test("a trickle sends each packet straight on and rests in between", () {
    final presentor = present(const [_Chapter(_enters)])
      ..traffic = const Trickling()
      ..play(3.seconds);

    expect(presentor.queue.sent, 1, reason: "The first packet went through");
    expect(presentor.queue.packets, isEmpty);
    expect(
      presentor.queue.nextId,
      2,
      reason: "The rail should stay empty for the pause before the next",
    );
    presentor.play(3.seconds);
    expect(presentor.queue.nextId, greaterThan(2));
  });

  test("a change of traffic lets the round in flight play to its end before "
      "the next traffic starts", () {
    final presentor = present(const [_Chapter(_enters)])
      ..traffic = const Trickling()
      ..play(500.ms);
    var at = presentor.tileOf(1)!;
    expect(at, greaterThan(1), reason: "Setup: packet 1 is still gliding in");
    expect(presentor.signals.read(_queue.moving), isTrue);

    presentor.traffic = const Flooding();

    while (presentor.queue.sent == 0) {
      expect(
        presentor.queue.nextId,
        2,
        reason: "The flood should wait for the round in flight to end",
      );
      final now = presentor.tileOf(1);
      if (now != null) {
        expect(now, lessThanOrEqualTo(at), reason: "No move should be cut");
        at = now;
      }
      presentor.play(10.ms);
    }
    expect(
      at,
      lessThan(0.5),
      reason: "Packet 1 glided all the way to the front slot before it left",
    );

    presentor.play(6.seconds);
    expect(
      presentor.queue.sent,
      greaterThan(0),
      reason: "The flood should have filled the queue and started sending",
    );
    expect(presentor.queue.packets.length, inInclusiveRange(7, 8));
  });

  test("a rest between two moves ends at once when the traffic changes", () {
    final presentor = present(const [_Chapter(_enters)])
      ..traffic = const Trickling()
      ..play(3.seconds);
    expect(presentor.queue.nextId, 2, reason: "Setup: the trickle rests");

    presentor
      ..traffic = const Flooding()
      ..play(100.ms);

    expect(presentor.queue.nextId, greaterThan(2));
  });

  test("a flooded rail swells until the sender stops, then lets go and "
      "drains", () {
    final presentor = present(const [_Chapter(_enters)])
      ..traffic = const Flooding()
      ..play(6.seconds);
    expect(presentor.queue.packets.length, inInclusiveRange(7, 8));
    expect(presentor.signals.read(_stage.railPressure), greaterThan(0));

    presentor
      ..traffic = const Draining()
      ..play(4.seconds);

    expect(presentor.queue.packets, isEmpty);
    expect(presentor.atRest, isTrue);
    expect(presentor.signals.read(_stage.railPressure), 0);
  });

  test("a flooded queue sends nothing while its tap's connection is down, "
      "and sends again once it is back", () {
    final presentor = present([
      _Chapter((ref) sync* {
        yield* ref.stage("full_tap", (ref) sync* {
          yield* ref(_tapped.fadeIn(duration: Duration.zero));
          ref.set(_tapped.traffic, const Flooding());
          yield* ref.waitUntil(() => _tapped.isFull(ref));
          ref.set(_tap.down, 1.0);
        });
      }),
    ])..play(6.seconds);
    QueueState queue() => presentor.signals.read(_tappedStage.queue);
    final sent = queue().sent;

    presentor.play(3.seconds);
    expect(queue().sent, sent);
    expect(queue().isFull, isTrue);

    presentor.signals.set(_tap.down, 0.0);
    presentor.play(3.seconds);
    expect(queue().sent, greaterThan(sent));
    expect(queue().isFull || presentor.signals.read(_tapped.moving), isTrue);
  });

  test("a flood without pressure leaves the rail as it is", () {
    final presentor = present(const [_Chapter(_enters)])
      ..traffic = const Flooding(pressure: 0)
      ..play(6.seconds);

    expect(presentor.queue.isFull || presentor.queue.sent > 0, isTrue);
    expect(presentor.signals.read(_stage.railPressure), 0);
  });

  test("a queue carries its traffic into the next slide, and first brings "
      "the moves the slide's end cut off to rest", () {
    const deck = [
      _Chapter(_enters, id: "enters"),
      _Chapter(_waits, id: "waits"),
    ];
    final presentor = present(deck)
      ..traffic = const Flooding()
      ..play(1.seconds);
    expect(presentor.atRest, isFalse, reason: "Setup: packets are pouring in");

    presentor
      ..nextStage()
      ..play(200.ms);
    expect(presentor.position.value, const PresentationPosition(1));
    final poured = presentor.queue.nextId;
    presentor.play(6.seconds);

    expect(
      presentor.queue.nextId,
      greaterThan(poured),
      reason: "The next slide names no traffic, the flood should play on",
    );
    expect(presentor.queue.sent, greaterThan(0));
    final shown = _stage.sprites
        .where((tile) => presentor.signals.read(tile.packet) != 0)
        .length;
    expect(
      shown,
      inInclusiveRange(7, 9),
      reason: "No tile of a cut move should be left behind",
    );
  });

  test("jumping to a slide shows the queue where playing to it shows it", () {
    const deck = [
      _Chapter(_floods, id: "floods"),
      _Chapter(_waits, id: "waits"),
    ];
    final played = present(deck)
      ..play(2.seconds)
      ..nextStage()
      ..play(3.seconds);
    final playedQueue = played.queue;
    final playedTraffic = played.signals.read(_queue.traffic);
    final jumped = present(deck, start: const PresentationPosition(1))
      ..play(3.seconds);

    expect(jumped.signals.read(_queue.traffic), playedTraffic);
    expect(jumped.signals.read(Cast.onStage).contains(_queue), isTrue);
    expect(
      jumped.queue.nextId,
      closeTo(playedQueue.nextId, 1),
      reason: "Both floods ran for five seconds",
    );
    expect(jumped.queue.packets.length, inInclusiveRange(7, 8));
  });

  test("going back puts the queue back and its traffic plays on from "
      "there", () {
    const deck = [
      _Chapter(_floods, id: "floods"),
      _Chapter(_waits, id: "waits"),
    ];
    final presentor = present(deck, start: const PresentationPosition(1))
      ..play(4.seconds)
      ..previousSlide();
    final back = presentor.queue.nextId;

    expect(presentor.position.value, PresentationPosition.start);
    expect(presentor.signals.read(_queue.traffic), const Flooding());
    expect(presentor.signals.read(Cast.onStage).contains(_queue), isTrue);
    presentor.play(3.seconds);
    expect(presentor.queue.nextId, greaterThan(back));
  });

  test("a growing queue takes four packets for every one it sends, and "
      "holds still once it has what it grows to", () {
    final presentor = present(const [_Chapter(_enters)])
      ..traffic = const Growing(until: 6, tempo: 4)
      ..play(250.ms);
    expect(
      presentor.queue.sent,
      0,
      reason: "The first four are still arriving",
    );

    presentor.play(4.seconds);
    expect(presentor.queue.packets.length, 6);
    expect(presentor.queue.sent, 1, reason: "Four in, one out, three more in");
    expect(presentor.queue.nextId, 8);
    expect(presentor.signals.read(_queue.moving), isFalse);
    expect(presentor.atRest, isTrue);

    presentor.play(3.seconds);
    expect(presentor.queue.nextId, 8, reason: "Nothing arrives any more");
  });

  test("a managed queue fills up to its low mark with a stray drop, then "
      "breathes between its marks while packets drop from the front", () {
    final presentor = present(const [_Chapter(_enters)])
      ..traffic = const Managed(low: 3, high: 6, tempo: 4);
    final lengths = <int>[];
    for (var frame = 0; frame < 300; frame++) {
      presentor.play(100.ms);
      lengths.add(presentor.queue.packets.length);
    }
    final drops = presentor.queue.history.where((sample) => sample.isDrop);

    expect(lengths.skip(50), everyElement(inInclusiveRange(2, 8)));
    expect(lengths.skip(50).reduce((a, b) => a > b ? a : b), greaterThan(5));
    expect(lengths.skip(50).reduce((a, b) => a < b ? a : b), lessThan(5));
    expect(drops.length, greaterThan(10));
    expect(
      presentor.queue.sent,
      greaterThan(drops.length ~/ 3),
      reason: "The link sends on while the queue management drops",
    );
  });

  test("a managed queue sheds from its high mark until it is back at its "
      "low mark, and drops nothing there", () {
    const managed = Managed(low: 4, high: 16);
    expect(managed.drops(4, shedding: false, odd: true), 0);
    expect(managed.drops(10, shedding: false, odd: false), 0);
    expect(managed.drops(10, shedding: false, odd: true), 1);
    expect(managed.drops(10, shedding: true, odd: false), 2);
    expect(
      managed.drops(40, shedding: true, odd: false),
      8,
      reason: "Far above its range it drops the more the further above",
    );

    final presentor = present(const [_Chapter(_enters)])
      ..traffic = const Managed(low: 3, high: 6, tempo: 4);
    final shedding = <(int, bool)>[];
    for (var frame = 0; frame < 3000; frame++) {
      presentor.play(10.ms);
      shedding.add((
        presentor.queue.packets.length,
        presentor.signals.read(_queue.shedding),
      ));
    }
    expect(shedding.any((at) => at.$2), isTrue);
    expect(shedding.any((at) => !at.$2), isTrue);
    expect(
      shedding.where((at) => at.$2).map((at) => at.$1),
      everyElement(greaterThan(2)),
      reason: "Shedding ends at the low mark",
    );
  });

  test("a steady queue sends one and takes one, so it keeps its length and "
      "drops nothing", () {
    final presentor = present(const [_Chapter(_floods)])
      ..play(6.seconds)
      ..traffic = const Steady(gap: Duration(milliseconds: 300))
      ..play(2.seconds);
    final sent = presentor.queue.sent;
    final lengths = <int>[];
    for (var frame = 0; frame < 60; frame++) {
      presentor.play(100.ms);
      lengths.add(presentor.queue.packets.length);
    }

    expect(lengths, everyElement(inInclusiveRange(7, 8)));
    expect(presentor.queue.sent, greaterThan(sent + 1));
    expect(presentor.queue.history.where((sample) => sample.isDrop), isEmpty);
  });

  test("an overflowing queue under tail drop fills up, then turns one "
      "newcomer away for every packet the link sends", () {
    final presentor = present(const [_Chapter(_enters)])
      ..traffic = const Overflowing(
        DropPolicy.tail,
        tempo: 4,
        hold: Duration(milliseconds: 200),
        lull: Duration(milliseconds: 200),
      )
      ..play(900.ms);
    expect(presentor.queue.isFull, isTrue, reason: "Its first round pours");
    presentor.play(600.ms);
    expect(presentor.signals.read(_stage.railPressure), greaterThan(0));

    final lengths = <int>[];
    for (var frame = 0; frame < 60; frame++) {
      presentor.play(100.ms);
      lengths.add(presentor.queue.packets.length);
    }
    final queue = presentor.queue;

    expect(lengths, everyElement(inInclusiveRange(7, 8)));
    expect(queue.dropped, greaterThan(3));
    expect(queue.sent, inInclusiveRange(queue.dropped - 1, queue.dropped));
    expect(
      [for (var id = 1; id <= 8; id++) queue.fateOf(id)],
      everyElement(isNot(Fate.dropped)),
      reason: "Tail drop never loses a packet that got in",
    );
    expect(
      queue.packets.last.id,
      lessThan(queue.nextId - 1),
      reason: "The newest packet was turned away",
    );
  });

  test("an overflowing queue under head drop lets every newcomer in and "
      "throws its oldest packet out", () {
    final presentor = present(const [_Chapter(_enters)])
      ..traffic = const Overflowing(
        DropPolicy.head,
        tempo: 4,
        hold: Duration(milliseconds: 200),
        lull: Duration(milliseconds: 200),
      )
      ..play(1500.ms);
    final lengths = <int>[];
    for (var frame = 0; frame < 60; frame++) {
      presentor.play(100.ms);
      lengths.add(presentor.queue.packets.length);
    }
    final queue = presentor.queue;

    expect(lengths, everyElement(inInclusiveRange(7, 8)));
    expect(queue.fateOf(1), Fate.dropped, reason: "The oldest goes first");
    expect(queue.dropped, greaterThan(3));
    expect(queue.sent, inInclusiveRange(queue.dropped - 1, queue.dropped));
    expect(
      queue.fateOf(queue.nextId - 1),
      Fate.queued,
      reason: "The newest packet always gets in",
    );
  });

  test("the rests of an overflowing round give way at once when the "
      "traffic changes, its moves play to their end", () {
    final presentor = present(const [_Chapter(_enters)])
      ..traffic = const Overflowing(
        DropPolicy.head,
        tempo: 4,
        hold: Duration(seconds: 30),
      );
    while (!(presentor.queue.dropped == 1 &&
        !presentor.signals.read(_queue.moving))) {
      presentor.play(10.ms);
    }
    presentor.play(500.ms);
    expect(presentor.queue.sent, 0, reason: "Setup: the queue holds");

    // The swollen rail lets go first, which takes 400 ms.
    presentor
      ..traffic = const Draining()
      ..play(700.ms);
    expect(presentor.queue.sent, greaterThan(0));
    presentor.play(4.seconds);
    expect(presentor.queue.packets, isEmpty);
    expect(presentor.atRest, isTrue);
    expect(presentor.signals.read(_stage.railPressure), 0);
  });

  test("a burst pours in while the link sends nothing, pushes the oldest "
      "out for every packet beyond what the queue holds, and then stays as "
      "it is", () {
    final presentor = present(const [_Chapter(_enters)])
      ..traffic = const Bursting(packets: 20, tempo: 8)
      ..play(6.seconds);
    final queue = presentor.queue;

    expect(queue.nextId, 21);
    expect(queue.sent, 0);
    expect(queue.dropped, 12);
    expect(
      [for (final packet in queue.packets) packet.id],
      [for (var id = 13; id <= 20; id++) id],
    );
    expect(presentor.signals.read(_queue.moving), isFalse);
    expect(presentor.atRest, isTrue);

    presentor.play(3.seconds);
    expect(presentor.queue, queue, reason: "Nothing arrives any more");
  });

  test("a burst smaller than the queue only pours in", () {
    final presentor = present(const [_Chapter(_enters)])
      ..traffic = const Bursting(packets: 5, tempo: 8)
      ..play(3.seconds);

    expect(presentor.queue.nextId, 6);
    expect(presentor.queue.packets, hasLength(5));
    expect(presentor.queue.dropped, 0);
    expect(presentor.atRest, isTrue);
  });

  test("a queue tells when it has dropped, taken and cleared", () {
    final presentor = present(const [_Chapter(_enters)])
      ..traffic = const Bursting(packets: 10, tempo: 8)
      ..play(4.seconds);
    final ref = AnimationRef(
      scope: "",
      presentor: presentor,
      signals: presentor.signals,
      animator: Animator((ref) => const []),
    );
    expect(_queue.hasTaken(ref, 10), isTrue);
    expect(_queue.hasTaken(ref, 11), isFalse);
    expect(_queue.hasDropped(ref, 2), isTrue);
    expect(_queue.hasDropped(ref, 3), isFalse);
    expect(_queue.isClear(ref), isFalse);

    presentor
      ..traffic = const Draining()
      ..play(4.seconds);
    expect(_queue.isClear(ref), isTrue);
  });

  group("flows", () {
    /// The flow of packet [id] when every packet came from [flows] in turn.
    int flowOf(int id, List<int> flows) => flows[(id - 1) % flows.length];

    /// The flows of every packet [queue] dropped.
    Set<int> dropped(QueueState queue, List<int> flows) => {
      for (final sample in queue.history)
        if (sample.isDrop) flowOf(sample.packet, flows),
    };

    /// The mean wait of the packets of [flow] the link sent.
    double meanWait(QueueState queue, List<int> flows, int flow) {
      final waits = [
        for (final sample in queue.history)
          if (!sample.isDrop && flowOf(sample.packet, flows) == flow)
            sample.delay!,
      ];
      return waits.reduce((a, b) => a + b) / waits.length;
    }

    test("a flood takes its packets from its flows in turn", () {
      const flows = [0, 0, 1];
      final presentor = present(const [_Chapter(_enters)])
        ..traffic = const Flooding(tempo: 4, flows: flows)
        ..play(6.seconds);

      expect(presentor.queue.isFull, isTrue);
      expect(presentor.queue.sent, greaterThan(2));
      for (final packet in presentor.queue.packets) {
        expect(packet.flow, flowOf(packet.id, flows), reason: "$packet");
      }
      for (final tile in _stage.sprites) {
        final id = presentor.signals.read(tile.packet);
        if (id == 0) continue;
        expect(presentor.signals.read(tile.flow), flowOf(id, flows));
      }
    });

    test("a shared queue fills up to its line, then keeps it without a "
        "drop", () {
      final presentor = present(const [_Chapter(_enters)])
        ..traffic = const Sharing(flows: [0, 1], line: 3, tempo: 4)
        ..play(3.seconds);
      expect(presentor.queue.packets.length, inInclusiveRange(3, 4));
      final sent = presentor.queue.sent;

      presentor.play(6.seconds);
      expect(presentor.queue.sent, greaterThan(sent));
      expect(presentor.queue.packets.length, inInclusiveRange(3, 4));
      expect(presentor.queue.dropped, 0);
    });

    test("with flow queuing the hopping flow's packets skip ahead and wait "
        "far less", () {
      const flows = [1, 0, 0, 0];
      final presentor = present(const [_Chapter(_enters)])
        ..traffic = const Sharing(flows: flows, line: 5, hops: 1, tempo: 4)
        ..play(20.seconds);

      final queue = presentor.queue;
      expect(queue.dropped, 0);
      expect(meanWait(queue, flows, 1), lessThan(meanWait(queue, flows, 0)));
    });

    test("a shared buffer that is pushed drops its front packet, whoever "
        "owns it", () {
      const flows = [1, 0, 0];
      final presentor = present(const [_Chapter(_enters)])
        ..traffic = const Sharing(
          flows: flows,
          line: 7,
          surplus: 1,
          hops: 1,
          tempo: 4,
        )
        ..play(20.seconds);

      expect(presentor.queue.policy, DropPolicy.head);
      expect(dropped(presentor.queue, flows), {0, 1});
    });

    test("drops per flow keep the line and spare the protected flow", () {
      const flows = [0, 1, 0];
      final presentor = present(const [_Chapter(_enters)])
        ..traffic = const Sharing(
          flows: flows,
          line: 3,
          surplus: 1,
          hops: 1,
          protects: 1,
          tempo: 4,
        )
        ..play(4.seconds);
      for (var check = 0; check < 40; check++) {
        presentor.play(400.ms);
        expect(presentor.queue.packets.length, lessThanOrEqualTo(6));
      }

      expect(presentor.queue.dropped, greaterThan(3));
      expect(dropped(presentor.queue, flows), {0});
    });

    test("drops per flow keep the line even when the protected flow alone "
        "outpaces the link", () {
      // Two in three of the two packets a round belong to flow 1: more
      // than the one packet a round the link sends.
      const flows = [1, 1, 0];
      final presentor = present(const [_Chapter(_enters)])
        ..traffic = const Sharing(
          flows: flows,
          line: 3,
          surplus: 1,
          protects: 1,
          tempo: 4,
        )
        ..play(4.seconds);
      for (var check = 0; check < 60; check++) {
        presentor.play(400.ms);
        expect(presentor.queue.packets.length, lessThanOrEqualTo(5));
      }

      expect(presentor.queue.dropped, greaterThan(10));
      expect(dropped(presentor.queue, flows), {0, 1});
    });

    test("a queue shows each flow in its colour, and blends to new "
        "colours", () {
      final slide = SlideTheme.fallback(ThemeData.light());
      const blue = PacketTint(0);
      const pale = PacketTint(0, shade: 0.45);
      const colours = PacketColours({0: blue, 1: pale});

      expect(colours.of(slide, flow: 1, packet: 3), pale.of(slide));
      expect(
        colours.of(slide, flow: 2, packet: 3),
        slide.shape(2),
        reason: "A flow without a tint shows the colour of its number",
      );
      expect(
        const PacketColours.all(blue).of(slide, flow: 7, packet: 3),
        blue.of(slide),
      );
      expect(colours, const PacketColours({0: blue, 1: pale}));

      final half = PacketColours.tween(
        colours,
        PacketColours.numbered,
      ).transform(0.5);
      expect(
        half.of(slide, flow: 1, packet: 3),
        Color.lerp(pale.of(slide), slide.shape(2), 0.5),
      );
      expect(
        PacketColours.tween(colours, PacketColours.numbered).transform(1),
        PacketColours.numbered,
      );
    });
  });

  test("a queue runs its stopwatch while it is on stage", () {
    final presentor = present(const [_Chapter(_enters)])..play(2.seconds);

    expect(presentor.signals.read(_stage.stopwatch.speed), 1);
    expect(presentor.signals.read(_stage.stopwatch), closeTo(2, 0.05));
  });

  test("a queue's rail is cut off where its place says", () {
    const place = RailPlace(Offset(1000, 200), 100);
    expect(place.showing(8).cut, place.railLeft(8));
    expect(
      place.showing(8).on(const Rect.fromLTWH(100, 50, 10, 10)).cut,
      place.railLeft(8) - 100,
    );
    final half = place.showing(8).towards(place.cutAt(0), 0.5);
    expect(half.cut, place.railLeft(8) / 2);
    expect(half.head, place.head);
  });
}
