import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";
import "package:starlink/queue/question_chips.dart";
import "package:starlink/queue/queue_actor.dart";
import "package:starlink/queue/queue_director.dart";
import "package:starlink/queue/queue_state.dart";
import "package:starlink/queue/reconfig_cast.dart";
import "package:starlink/queue/shared_cast.dart";
import "package:starlink/queue/sky_cast.dart";
import "package:starlink/starlink.dart";

/// The talk up to scene 11, so the stage holds everything earlier scenes
/// left on it, and a scene after it.
final _deck = <Slide>[...starlinkDeck.slides.take(11), const _Waits()];

/// Where scene 10, scene 11 and the scene after it are in [_deck].
const _scene10 = 9;
const _scene11 = 10;
const _next = 11;

/// Scene 10's last step.
const _scene10End = PresentationPosition(_scene10, 6);

Presentor _present(PresentationPosition start) {
  final presentor = Presentor(signals: Signals(), slides: _deck, start: start);
  addTearDown(presentor.dispose);
  return presentor..tick(Duration.zero);
}

/// Scene 11 as it starts to play on the stage scene 10 leaves.
Presentor _scene() {
  final presentor = _present(_scene10End)..nextStage();
  expect(presentor.position.value, const PresentationPosition(_scene11));
  return presentor;
}

/// A scene that leaves the stage as it finds it.
class _Waits extends Slide {
  const _Waits();

  @override
  String get id => "_Waits";

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("wait", (ref) sync* {});
  }
}

final _down = reconfigQueue;
final _up = sharedUpQueue;

extension on Presentor {
  /// Plays on to presentation time [time] in 10 ms frames.
  void playTo(Duration time) {
    while (elapsed < time) {
      final next = elapsed + 10.ms;
      tick(next < time ? next : time);
    }
  }

  /// Clicks through the first [clicks] steps, one every twenty seconds.
  void clickThrough(int clicks) {
    for (var click = 1; click <= clicks; click++) {
      playTo(Duration(seconds: click * 20));
      nextStage();
    }
  }

  double read(Signal<double> signal) => signals.read(signal);

  bool onStage(Actor actor) => signals.read(Cast.onStage).contains(actor);

  QueueState queueOf(QueueActor queue) => signals.read(queue.stage.queue);

  /// The flows of the packet tiles showing on [queue].
  Set<int> shownFlows(QueueActor queue) => {
    for (final sprite in queue.stage.sprites)
      if (signals.read(sprite.packet) != 0 &&
          signals.read(sprite.opacity) > 0.5)
        signals.read(sprite.flow),
  };

  /// The flows of every packet [queue] drops between now and [until].
  Set<int> droppedUntil(QueueActor queue, Duration until) {
    final seen = <int>{};
    while (elapsed < until) {
      tick(elapsed + 20.ms);
      for (final sprite in queue.stage.sprites) {
        if (signals.read(sprite.packet) != 0 &&
            signals.read(sprite.opacity) > 0 &&
            signals.read(sprite.grey) > 0.5) {
          seen.add(signals.read(sprite.flow));
        }
      }
    }
    return seen;
  }

  /// How far tiles of [queue] rise off the rail at their highest, seen
  /// between now and [until].
  double highestHop(QueueActor queue, Duration until) {
    var highest = 0.0;
    while (elapsed < until) {
      tick(elapsed + 20.ms);
      for (final sprite in queue.stage.sprites) {
        if (signals.read(sprite.opacity) < 0.99) continue;
        final y = signals.read(sprite.y);
        if (y < highest) highest = y;
      }
    }
    return -highest;
  }

  /// Who is on stage and where, what the queues get and how they look,
  /// without the packets on the rails.
  Map<String, Object?> get stage => {
    "cast": [
      for (final actor in signals.read(Cast.onStage).actors)
        if (actor is! SlidePage) actor.name,
    ],
    for (final actor in [
      skyCard,
      sharedTurnNames,
      sharedFlowNames,
      sharedUpNames,
      sharedPlane,
    ])
      actor.name: signals.read(actor.place),
    "satellite": signals.read(satellite.place),
    "label": signals.read(cardLabel.place),
    "upload label": signals.read(uploadLabel.place),
    "down": signals.read(_down.place),
    "up": signals.read(_up.place),
    "down traffic": signals.read(_down.traffic),
    "up traffic": signals.read(_up.traffic),
    "down colours": signals.read(_down.colours),
    "down shown": read(_down.presence),
    "tap": read(reconfigTap.rate),
    "owner": read(reconfigTap.owner),
    "delays": read(sharedDelays),
    "streams shown": read(sharedSeatStreams.presence),
    "question": read(questionSharing),
    "answered": read(questionSharingAnswered),
  };
}

/// What the seat streams connect in [signals], on the sky canvas: the end
/// of the download link, and the windows of the front and the back seat.
List<Offset> _streamEnds(Signals signals) {
  final card = (signals.read(skyCard.place) as RectPlace).rect;
  final rail = signals.read(_down.place);
  final plane = (signals.read(sharedPlane.place) as RectPlace).rect;
  final scale = sharedPlaneScaleIn(plane.size);
  final centre =
      plane.center +
      sharedPlaneBobAt(
            signals.read(sharedPlaneSway),
            signals.read(sharedPlaneBob),
          ) *
          scale;
  return [
    card.topLeft + Offset(rail.box(8).right, rail.head.dy),
    centre + const Offset(-105, -14) * scale,
    centre + const Offset(135, -14) * scale,
  ];
}

Rect _including(Rect rect, Offset point) =>
    rect.expandToInclude(Rect.fromPoints(point, point));

void main() {
  group("a queue shared by two flows", () {
    /// A head drop queue after one arrival of each of [flows], in order.
    QueueState after(List<int> flows) => flows.fold(
      const QueueState().withPolicy(DropPolicy.head),
      (queue, flow) => queue.arrive(flow: flow).$1,
    );

    test("lets the call skip ahead to the front", () {
      final (queue, change as Skipped) = after([
        bigFlow,
        bigFlow,
        callFlow,
      ]).skipAhead(callFlow);
      expect(change.from, 2);
      expect(queue.packets.map((packet) => packet.id), [3, 1, 2]);
      final (same, again) = queue.skipAhead(callFlow);
      expect(again, isA<Unchanged>());
      expect(same, queue);
    });

    test("keeps each flow in its own order", () {
      final (sent, _) = after([callFlow, bigFlow, callFlow]).send();
      final (queue, change as Skipped) = sent.skipAhead(callFlow);
      expect(change.from, 1);
      expect(queue.packets.map((packet) => packet.id), [3, 2]);
    });

    test("drops the front packet whoever owns it", () {
      final (queue, _) = after([
        for (var packet = 0; packet < 7; packet++) bigFlow,
        callFlow,
      ]).skipAhead(callFlow);
      final (_, change as Pushed) = queue.arrive();
      expect(change.dropped.flow, callFlow);
    });
  });

  test("opens on scene 10's last picture: the full queue at rest beside "
      "the clock and the chart", () {
    final played = _present(_scene10End)..playTo(30.seconds);
    final before = played.queueOf(_down);
    final presentor = played
      ..nextStage()
      ..tick(played.elapsed + 10.ms);

    expect(presentor.queueOf(_down), before);
    for (final actor in [_down, reconfigClock, reconfigChart, cornerChart]) {
      expect(presentor.onStage(actor), isTrue, reason: "$actor stays");
    }
    expect(presentor.read(questionSharing), lessThan(0.05));
  });

  test("the second question takes over before the chart and clock fade and "
      "the stage zooms in", () {
    final presentor = _scene();
    final card = presentor.signals.read(skyCard.place);
    while (presentor.read(questionSharing) < 1) {
      expect(presentor.read(reconfigChart.presence), 1);
      expect(presentor.read(reconfigClock.presence), 1);
      expect(presentor.signals.read(skyCard.place), card);
      presentor.playTo(presentor.elapsed + 10.ms);
    }
  });

  test("the smaller flow is a colour of its own, not a shade of the big "
      "flow's", () {
    final colours = sharedDownColours.flows;
    expect(colours[callFlow]!.shape, isNot(colours[bigFlow]!.shape));
  });

  test("the first step makes room for the second question, and two "
      "connections take turns on the wide tap", () {
    final presentor = _scene();
    final start = presentor.elapsed;
    presentor.playTo(start + 3.seconds);
    for (final gone in [reconfigClock, reconfigChart, cornerChart]) {
      expect(presentor.onStage(gone), isFalse, reason: "$gone leaves");
    }
    expect(presentor.read(questionSharing), 1);
    expect(
      presentor.signals.read(skyCard.place),
      sharedZoomed.standings[1].place,
    );
    final seen = <int>{};
    while (presentor.elapsed < start + 19.seconds) {
      presentor.playTo(presentor.elapsed + 100.ms);
      seen.addAll(presentor.shownFlows(_down));
      expect(presentor.read(reconfigTap.rate), closeTo(340, 0.5));
    }
    expect(seen, {bigFlow, callFlow});
    expect(presentor.read(sharedTurnNames.presence), 1);
  });

  test("the second step shows the dish owns the tap", () {
    final presentor = _scene();
    final start = presentor.elapsed;
    presentor
      ..clickThrough(1)
      ..playTo(start + 38.seconds);
    expect(presentor.read(reconfigTap.owner), 1);
    expect(presentor.read(reconfigTap.rate), closeTo(340, 0.5));
  });

  test("the third step shows both flows on a short line with no hops", () {
    final presentor = _scene();
    final start = presentor.elapsed;
    presentor
      ..clickThrough(2)
      ..playTo(start + 48.seconds);
    expect(presentor.read(sharedFlowNames.presence), 1);
    expect(presentor.onStage(sharedTurnNames), isFalse);
    expect(presentor.queueOf(_down).packets.length, lessThanOrEqualTo(2));
    expect(presentor.highestHop(_down, start + 58.seconds), lessThan(0.1));
  });

  test("the fourth step lets the smaller flow hop ahead with no drops", () {
    final presentor = _scene();
    final start = presentor.elapsed;
    presentor.clickThrough(3);
    final dropped = presentor.queueOf(_down).dropped;
    expect(presentor.highestHop(_down, start + 66.seconds), greaterThan(0.5));
    expect(presentor.queueOf(_down).dropped, dropped);
    expect(presentor.read(sharedDelays), 1);
  });

  test("the fourth step always shows more of the download than of the "
      "smaller flow, and cues every hop", () {
    final hops = <Duration>[];
    final presentor = _scene()..clickThrough(3);
    presentor.listen((event) {
      if (event is! PresentationCue) return;
      final cue = event.cue;
      if (cue.key.endsWith("/hop")) hops.add(cue.at);
    });
    final end = presentor.elapsed + 14.seconds;
    var seen = 0;
    var high = false;
    while (presentor.elapsed < end) {
      presentor.tick(presentor.elapsed + 20.ms);
      final rises = _down.stage.sprites.any(
        (sprite) =>
            presentor.signals.read(sprite.opacity) > 0.5 &&
            presentor.signals.read(sprite.y) < -0.05,
      );
      if (rises && !high) seen++;
      high = rises;
      final packets = presentor.queueOf(_down).packets;
      if (packets.length < 5) continue;
      final small = packets.where((packet) => packet.flow == callFlow).length;
      expect(
        small,
        lessThan(packets.length - small),
        reason: "the smaller flow should have fewer packets in $packets",
      );
    }
    expect(seen, greaterThan(3), reason: "the step should go on hopping");
    expect(
      hops,
      hasLength(seen),
      reason: "every hop on screen should have its beat, not only the first",
    );
  });

  test("the fifth step drops packets of both flows", () {
    final presentor = _scene();
    final start = presentor.elapsed;
    presentor.clickThrough(4);
    expect(presentor.droppedUntil(_down, start + 96.seconds), {
      bigFlow,
      callFlow,
    });
  });

  test("the sixth step drops only the big flow's upload packets", () {
    final presentor = _scene();
    final start = presentor.elapsed;
    presentor
      ..clickThrough(5)
      ..playTo(start + 102.seconds);
    for (final actor in [_up, uploadLabel, sharedUpNames]) {
      expect(presentor.read(actor.presence), 1, reason: "$actor came in");
    }
    expect(presentor.onStage(sharedFlowNames), isFalse);
    expect(presentor.read(_down.presence), closeTo(dimmedOpacity, 1e-9));
    expect(
      presentor.signals.read(skyCard.place),
      sharedLowOfTwo.standings[1].place,
      reason: "The stage zoomed back out and grew for the second queue",
    );
    final fallen = presentor.droppedUntil(_up, start + 119.seconds);
    expect(fallen, {bigFlow});
  });

  test("the last step lands on the plane, every packet in its seat's "
      "colour, and ticks the second question", () {
    final presentor = _scene();
    final start = presentor.elapsed;
    presentor
      ..clickThrough(6)
      ..playTo(start + 132.seconds);
    expect(presentor.onStage(_up), isFalse);
    expect(presentor.read(_down.presence), 1);
    expect(presentor.read(sharedPlane.presence), 1);
    expect(presentor.read(sharedSeatStreams.presence), 1);
    expect(presentor.read(questionSharingAnswered), 1);
    expect(presentor.signals.read(_down.colours), PacketColours.numbered);
    final fills = {
      for (var frame = 0; frame < 50; frame++)
        (presentor..tick(presentor.elapsed + 20.ms))
            .queueOf(_down)
            .packets
            .length,
    };
    expect(fills, {
      7,
      8,
    }, reason: "the queue should fill up again after every packet it sends");
    expect(presentor.read(sharedSeatFlow.speed), 1);
  });

  testWidgets("the seat streams run from the end of the download link to "
      "the plane's windows in every frame, while the card and the plane "
      "move", (tester) async {
    final take = await tester.take(starlinkDeck, _scene11);
    var seen = 0;
    for (var time = Duration.zero; time <= 4.seconds; time += 50.ms) {
      await take.seek(stage: 6, time: time);
      // A frame leaves out shapes too faint to see, and the streams are
      // drawn faint to begin with.
      if (take.read(sharedSeatStreams.presence) < 0.2) continue;
      seen++;
      final [link, front, back] = _streamEnds(take.signals);
      final shapes = take.frame().shapes;
      Rect stream(int seat) => shapes
          .singleWhere((shape) => shape.label == "seat $seat stream")
          .drawn;
      final first = stream(0);
      final last = stream(12);
      // A stroke reaches half its width past where its path runs.
      bool ends(Rect stream, Offset end) => stream.inflate(2).contains(end);
      final at = "at stage 7 +${time.inMilliseconds}ms";
      expect(ends(first, link), isTrue, reason: "$link in $first $at");
      expect(ends(first, front), isTrue, reason: "$front in $first $at");
      expect(ends(last, back), isTrue, reason: "$back in $last $at");
      // The streams reach no further than what they connect, and the link
      // bends at most a little past its end.
      final connected = [
        front,
        back,
      ].fold(Rect.fromPoints(link, link), _including);
      final streams = first.expandToInclude(last);
      expect(streams.left, greaterThan(connected.left - 8), reason: at);
      expect(streams.right, lessThan(connected.right + 80), reason: at);
      expect(streams.bottom, lessThan(connected.bottom + 8), reason: at);
    }
    expect(seen, greaterThan(20), reason: "the streams came in mid move");
  });

  test("going back from any step and playing on lands where the step "
      "starts", () {
    final presentor = _scene()..clickThrough(6);
    var time = presentor.elapsed + 10.seconds;
    for (var stage = 6; stage > 0; stage--) {
      presentor
        ..playTo(time)
        ..previousStage();
      time += 2345.ms;
    }
    presentor.playTo(time + 6.seconds);
    expect(presentor.position.value, const PresentationPosition(_scene11));
    expect(presentor.read(reconfigTap.owner), 0);
    expect(presentor.read(sharedDelays), 0);
    expect(presentor.onStage(_up), isFalse);
    expect(presentor.onStage(sharedPlane), isFalse);
    expect(
      presentor.signals.read(skyCard.place),
      sharedZoomed.standings[1].place,
    );
  });

  test("jumping to any step shows what playing to it shows", () {
    final played = _scene();
    for (var step = 0; step < 7; step++) {
      if (step > 0) played.nextStage();
      final start = played.elapsed;
      played.playTo(start + 14.seconds);
      final jumped = _present(PresentationPosition(_scene11, step))
        ..playTo(14.seconds);
      expect(jumped.stage, played.stage, reason: "step ${step + 1}");
    }
  });

  test("going back to scene 10 shows that scene as it ended", () {
    final before = _present(_scene10End)..playTo(1.seconds);
    final presentor = _scene()
      ..clickThrough(4)
      ..playTo(95.seconds)
      ..previousSlide()
      ..playTo(96.seconds);

    expect(presentor.position.value, _scene10End);
    expect(presentor.queueOf(_down), before.queueOf(_down));
    expect(
      presentor.signals.read(skyCard.place),
      before.signals.read(skyCard.place),
    );
    for (final actor in [reconfigClock, reconfigChart, cornerChart]) {
      expect(presentor.onStage(actor), isTrue, reason: "$actor is back");
    }
    expect(presentor.onStage(sharedFlowNames), isFalse);
    expect(presentor.read(questionSharing), 0);
  });

  test("its queue and plane stay on stage in the next scene with what the "
      "scene left them, and play what they are given there", () {
    final presentor = _scene()..clickThrough(6);
    presentor
      ..playTo(presentor.elapsed + 15.seconds)
      ..nextStage();
    expect(presentor.position.value.slide, _next);
    presentor.playTo(presentor.elapsed + 2.seconds);

    for (final actor in [
      _down,
      sharedPlane,
      sharedSeatStreams,
      skyCard,
      questionRow,
    ]) {
      expect(presentor.onStage(actor), isTrue, reason: "$actor stays");
    }
    expect(presentor.signals.read(_down.traffic), isA<Flooding>());
    final sent = presentor.queueOf(_down).sent;
    final time = presentor.read(sharedSeatFlow);
    presentor.playTo(presentor.elapsed + 4.seconds);
    expect(presentor.queueOf(_down).sent, greaterThan(sent));
    expect(presentor.read(sharedSeatFlow), closeTo(time + 4, 0.05));

    presentor.signals.set(_down.traffic, const Draining());
    presentor.playTo(presentor.elapsed + 8.seconds);
    expect(presentor.queueOf(_down).packets, isEmpty);
  });

  test("a presenter who clicks on every half second reaches the next "
      "scene", () {
    final presentor = _scene();
    for (var click = 0; click < 30; click++) {
      if (presentor.position.value.slide == _next) break;
      presentor
        ..nextStage()
        ..playTo(presentor.elapsed + 480.ms);
    }
    expect(presentor.position.value.slide, _next);
    presentor.playTo(presentor.elapsed + 5.seconds);
    expect(presentor.onStage(sharedPlane), isTrue);
    expect(presentor.queueOf(_down).isFull, isTrue);
  });
}
