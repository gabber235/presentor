import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";
import "package:starlink/burst/burst_view.dart";
import "package:starlink/queue/aqm_charts.dart";
import "package:starlink/queue/corner_chart.dart";
import "package:starlink/queue/far_queues.dart";
import "package:starlink/queue/queue_actor.dart";
import "package:starlink/queue/queue_director.dart";
import "package:starlink/queue/queue_state.dart";
import "package:starlink/queue/sky_cast.dart";
import "package:starlink/queue/sky_stage.dart";
import "package:starlink/slides/aqm_slide.dart";
import "package:starlink/slides/head_drop_slide.dart";
import "package:starlink/starlink.dart";

const _deck = <Slide>[AqmSlide(), HeadDropSlide(), _Waits()];

Presentor _present(PresentationPosition start) {
  final presentor = Presentor(signals: Signals(), slides: _deck, start: start);
  addTearDown(presentor.dispose);
  return presentor..tick(Duration.zero);
}

/// Scene 9 as it starts to play on the stage scene 8 leaves at rest.
Presentor _scene() {
  final presentor = _present(const PresentationPosition(0, 6))..nextStage();
  expect(presentor.position.value, const PresentationPosition(1));
  return presentor;
}

/// A scene that leaves the stage as it finds it.
class _Waits extends Slide {
  const _Waits();

  @override
  String get id => "_Waits";

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("wait", (ref) sync* {});
  }
}

extension on Presentor {
  /// The packet numbers resting in rail slots, front first.
  List<int> get onRail {
    final resting = <(double, int)>[];
    for (final sprite in headDropQueue.sprites) {
      final packet = signals.read(sprite.packet);
      final x = signals.read(sprite.x);
      final rests =
          packet != 0 &&
          signals.read(sprite.opacity) > 0.99 &&
          signals.read(sprite.y).abs() < 0.01 &&
          x > -0.01 &&
          x < 7.01 &&
          (x - x.round()).abs() < 0.01;
      if (rests) resting.add((x, packet));
    }
    resting.sort((a, b) => a.$1.compareTo(b.$1));
    return [for (final (_, packet) in resting) packet];
  }

  /// How many upright packets are inside the rail, settled or gliding.
  int get inRail => headDropQueue.sprites.where((sprite) {
    final x = signals.read(sprite.x);
    return signals.read(sprite.packet) != 0 &&
        signals.read(sprite.opacity) > 0.99 &&
        signals.read(sprite.y).abs() < 0.05 &&
        signals.read(sprite.turn).abs() < 0.05 &&
        x > -0.5 &&
        x < 7.5;
  }).length;

  /// Plays on to presentation time [time] in 10 ms frames.
  void playTo(Duration time) {
    while (elapsed < time) {
      final next = elapsed + 10.ms;
      tick(next < time ? next : time);
    }
  }

  void nextAt(Duration time) {
    playTo(time);
    nextStage();
  }

  double read(Signal<double> signal) => signals.read(signal);

  bool onStage(Actor actor) => signals.read(Cast.onStage).contains(actor);

  QueueState get queue => signals.read(headDropQueue.queue);

  /// How many tiles show on [stage], resting or moving.
  int shown(QueueStage stage) => stage.sprites
      .where((sprite) => signals.read(sprite.opacity) > 0.99)
      .length;

  /// Clicks through the first [clicks] steps, one every ten seconds.
  void clickThrough(int clicks) {
    for (var click = 1; click <= clicks; click++) {
      nextAt(Duration(seconds: click * 10));
    }
  }

  /// Where the stage stands and what its queues get.
  Map<String, Object?> get stage => {
    "cast": [
      for (final actor in signals.read(Cast.onStage).actors)
        if (actor is! SlidePage) actor.name,
    ],
    "card": signals.read(skyCard.place),
    "satellite": signals.read(satellite.place),
    "label": signals.read(cardLabel.place),
    "queue": signals.read(headDropDownQueue.place),
    "traffic": signals.read(headDropDownQueue.traffic),
    "burst": signals.read(headDropBurstQueue.place),
    "burst traffic": signals.read(headDropBurstQueue.traffic),
    "far down traffic": signals.read(farDownQueue.traffic),
    "tap": signals.read(headDropTap.rate),
    "lanes": signals.read(headDropLaneTime),
  };
}

void main() {
  test("scene 8's uplink and charts leave, and the stage zooms in on its "
      "downlink, which turns out to be eight numbered slots", () {
    final presentor = _scene();
    expect(presentor.onStage(farDownQueue), isTrue);
    expect(presentor.onStage(headDropDownQueue), isFalse);
    expect(presentor.read(cornerChartChecks[1]), 1);
    expect(presentor.read(cornerChartChecks[2]), 0);

    presentor.playTo(3500.ms);
    for (final gone in [
      farUpQueue,
      farDownQueue,
      uploadLabel,
      aqmQueueChart,
      aqmUpHill,
      aqmDownHill,
      aqmLabel,
      aqmUpRate,
      aqmDownRate,
    ]) {
      expect(presentor.onStage(gone), isFalse, reason: "$gone should leave");
    }
    expect(presentor.onStage(headDropDownQueue), isTrue);
    expect(presentor.signals.read(farDownlink.queue).packets, isEmpty);
    expect(
      presentor.signals.read(skyCard.place),
      const Place.rect(SkyZoom.card),
    );
    expect(presentor.signals.read(satellite.place), SkyZoom.satellite);
    expect(
      presentor.signals.read(cardLabel.place),
      const LabelPlace(SkyZoom.label, size: SkyZoom.labelSize).on(SkyZoom.card),
    );
    expect(presentor.read(farDownTap.rate), 100);
    expect(presentor.read(headDropTap.rate), 100);
    expect(presentor.read(headDropTap.shown), 1);
  });

  test("tail drop fills every slot and turns the newcomers away", () {
    final presentor = _scene()..playTo(7.seconds);
    final counts = <int>{};
    var bounced = false;
    for (var frame = 0; frame < 30; frame++) {
      presentor.playTo(7.seconds + 100.ms * frame);
      counts.add(presentor.inRail);
      bounced |= headDropQueue.sprites.any(
        (sprite) =>
            presentor.signals.read(sprite.grey) > 0 &&
            presentor.signals.read(sprite.x) > 7.5,
      );
    }

    expect(counts, contains(8), reason: "The rail should be seen full");
    expect(counts, everyElement(inInclusiveRange(7, 8)));
    expect(
      bounced,
      isTrue,
      reason: "A newcomer should fall off the back of the full rail",
    );
  });

  test("head drop keeps the rail full", () {
    final presentor = _scene()
      ..clickThrough(1)
      ..playTo(14.seconds);
    final counts = <int>{};
    for (var frame = 0; frame < 60; frame++) {
      presentor.playTo(14.seconds + 100.ms * frame);
      counts.add(presentor.inRail);
    }

    expect(
      counts,
      everyElement(inInclusiveRange(7, 8)),
      reason:
          "Under head drop a newcomer always takes a slot, so at most the "
          "one packet on its way in or out is missing from the rail",
    );
    expect(counts, contains(8), reason: "The rail should be seen full");
    expect(
      presentor.signals.read(headDropDownQueue.traffic),
      const Overflowing(DropPolicy.head, tempo: 1.25),
    );
  });

  test("going back a stage starts that step again with a full rail", () {
    final presentor = _scene()
      ..clickThrough(2)
      ..playTo(22.seconds);
    presentor.previousStage();

    expect(
      presentor.onRail.length,
      equals(8),
      reason: "The replayed head drop step should open on a full rail",
    );
    expect(
      presentor.signals.read(headDropQueue.waitLabels),
      equals(0),
      reason: "The waiting time labels belong to the next step",
    );
  });

  test("the receiver's lanes play out once while the queue rests", () {
    final presentor = _scene()
      ..clickThrough(3)
      ..playTo(33.seconds);
    final held = presentor.onRail;
    expect(held, hasLength(8));
    expect(presentor.read(headDropQueue.waitLabels), 0);
    expect(
      presentor.signals.read(skyCard.place),
      const Place.rect(SkyStage.card),
    );
    presentor.playTo(41.seconds);
    expect(presentor.onRail, equals(held));
    expect(presentor.read(headDropLanes.presence), 1);
    expect(presentor.read(headDropLaneTime), greaterThan(7));
    expect(
      presentor.read(headDropLaneTime.speed),
      0,
      reason: "The lanes stop once the arrow has drawn",
    );
    final played = presentor.read(headDropLaneTime);
    presentor
      ..nextStage()
      ..playTo(42.seconds);
    expect(presentor.onStage(headDropLanes), isFalse);
    expect(presentor.read(headDropLaneTime), played);
  });

  test("the burst leaves only its last packets for the receiver", () {
    final presentor = _scene()
      ..clickThrough(4)
      ..playTo(49.seconds);
    expect(presentor.onStage(headDropBurstQueue), isTrue);
    expect(presentor.onStage(headDropDownQueue), isFalse);
    expect(presentor.onStage(headDropBurstRow), isTrue);
    expect(presentor.onRail, isEmpty);
    expect(
      presentor.signals.read(skyCard.place),
      Place.rect(SkyStage.card.shift(stageLowered(1))),
    );
    final survivors = [
      for (final sprite in headDropBurst.sprites)
        if (presentor.signals.read(sprite.opacity) > 0.99)
          presentor.signals.read(sprite.packet),
    ]..sort();

    expect(
      survivors,
      orderedEquals([for (var tile = 16; tile <= 30; tile++) tile]),
      reason:
          "After 30 tiles into 15 slots under head drop, the last 15 should "
          "be left once the burst has poured in",
    );
    final cells = presentor.signals.read(headDropBurstRow.cells);
    expect(cells.sublist(0, 15), everyElement(BurstCell.dropped));
    expect(cells.sublist(15), everyElement(BurstCell.queued));
  });

  test("the burst row shows the survivors start one queue from the end", () {
    final presentor = _scene()
      ..clickThrough(5)
      ..playTo(59.seconds);
    final cells = presentor.signals.read(headDropBurstRow.cells);
    final survivors = cells.lastIndexWhere(
      (cell) => cell != BurstCell.received,
    );

    expect(
      cells.length - 1 - survivors,
      equals(headDropBurst.capacity),
      reason: "Exactly one queue of tiles should reach the receiver",
    );
    expect(
      cells.sublist(0, survivors + 1),
      everyElement(BurstCell.dropped),
      reason: "Every tile before the survivors should have been dropped",
    );
  });

  test("the queue sizes show both queues, the uplink one eighth full", () {
    final presentor = _scene()
      ..clickThrough(6)
      ..playTo(75.seconds);
    expect(presentor.read(headDropBurstRow.fit), 1);
    expect(presentor.read(headDropBurstRow.size), 1);
    expect(presentor.read(headDropUpQueue.presence), 1);
    expect(presentor.read(headDropUpName.presence), 1);
    expect(presentor.read(headDropUpSize.presence), 1);
    expect(presentor.read(headDropEighth.presence), 1);
    expect(presentor.shown(headDropUplink), headDropUplink.capacity ~/ 8);
    expect(
      (presentor.signals.read(skyCard.place) as RectPlace).rect.height,
      SkyStage.card.height + 0.9 * SkyStage.second,
    );
  });

  test("the last step drains the queue and ends on the empty card", () {
    // The sizes step plays for eleven seconds before its last label shows.
    final presentor = _scene()
      ..clickThrough(6)
      ..nextAt(75.seconds)
      ..playTo(93.seconds);

    expect(
      presentor.onRail,
      isEmpty,
      reason: "Without arrivals every packet should leave",
    );
    expect(presentor.shown(headDropQueue), 0);
    expect(presentor.queue.packets, isEmpty);
    expect(presentor.read(cornerChartChecks[2]), 1);
    expect(presentor.onStage(headDropDownQueue), isTrue);
    for (final gone in [
      headDropBurstQueue,
      headDropBurstRow,
      headDropUpQueue,
      headDropUpName,
      headDropUpSize,
      headDropEighth,
      headDropLanes,
    ]) {
      expect(presentor.onStage(gone), isFalse, reason: "$gone should leave");
    }
    expect(
      presentor.signals.read(skyCard.place),
      Place.rect(SkyStage.card.shift(stageLowered(1))),
    );
    expect(
      presentor.signals.read(satellite.place),
      SkyStage.satellite + stageLowered(1),
    );
    expect(presentor.read(headDropTap.shown), 1);
    expect(presentor.read(headDropTap.label), 0);
    expect(presentor.read(headDropTap.rate), headDropTap.base);
  });

  test("the link's band has faded in before the numbered queue takes over "
      "from the far downlink", () {
    final presentor = _scene();
    while (!presentor.onStage(headDropDownQueue)) {
      expect(presentor.read(headDropTap.shown), 0);
      presentor.playTo(presentor.elapsed + 10.ms);
    }
    expect(presentor.read(farDownTap.shown), 1);
    expect(presentor.read(headDropTap.shown), 1);
  });

  test("the numbered queue empties while it zooms out to the burst", () {
    final presentor = _scene()..clickThrough(4);
    final rest = presentor.signals.read(headDropDownQueue.place);
    while (presentor.signals.read(headDropDownQueue.place) == rest) {
      presentor.playTo(presentor.elapsed + 10.ms);
    }
    expect(
      presentor.queue.packets,
      isNotEmpty,
      reason: "The zoom should start while packets still wait",
    );
  });

  test("in the last step the numbered queue takes over where the burst "
      "queue stands", () {
    final presentor = _scene()
      ..clickThrough(6)
      ..nextAt(75.seconds);
    while (!presentor.onStage(headDropDownQueue)) {
      presentor.playTo(presentor.elapsed + 10.ms);
    }
    // The numbered queue stands uncut, so only head and pitch match.
    final taken = presentor.signals.read(headDropDownQueue.place);
    final left = presentor.signals.read(headDropBurstQueue.place);
    expect((taken.head, taken.pitch), (left.head, left.pitch));
  });

  test("the card shrinks back only once the uplink has gone", () {
    final presentor = _scene()
      ..clickThrough(6)
      ..nextAt(75.seconds);
    final grown = SkyStage.card.height + 0.9 * SkyStage.second;
    while (presentor.elapsed < 78.seconds) {
      final card = (presentor.signals.read(skyCard.place) as RectPlace).rect;
      if (card.height < grown) {
        expect(presentor.read(headDropUpQueue.presence), 0);
      }
      presentor.playTo(presentor.elapsed + 10.ms);
    }
  });

  test("the waiting time chart climbs as the queue drains in order", () {
    final presentor = _scene()
      ..clickThrough(6)
      ..nextAt(75.seconds)
      ..playTo(93.seconds);
    expect(presentor.onStage(headDropWaits), isTrue);
    final waits = presentor.signals
        .read(headDropQueue.pickedUp)
        .sublist(presentor.signals.read(headDropDrainFrom));
    expect(waits, hasLength(headDropQueue.capacity));
    for (var index = 1; index < waits.length; index++) {
      expect(waits[index], greaterThan(waits[index - 1] - 0.1));
    }
    expect(waits.last, greaterThan(waits.first * 1.5));
  });

  test("loss falls to nothing as the queue drains: only the first packet "
      "left with the last push's drop", () {
    final presentor = _scene()
      ..clickThrough(6)
      ..nextAt(75.seconds)
      ..playTo(93.seconds);
    final losses = presentor.queue.lossShares.sublist(
      presentor.signals.read(headDropDrainFrom),
    );
    expect(losses, [0.5, for (var index = 1; index < 8; index++) 0.0]);
  });

  test("going back from any step and playing on keeps tiles and model in "
      "step", () {
    final presentor = _scene()
      ..clickThrough(6)
      ..nextAt(75.seconds);
    var time = 95.seconds;
    for (var stage = 7; stage > 0; stage--) {
      presentor
        ..playTo(time)
        ..previousStage();
      time += 2345.ms;
    }
    final rested = presentor..playTo(time + 8.seconds);

    expect(
      rested.onRail,
      isNotEmpty,
      reason:
          "The director throws when tiles and model disagree, so reaching "
          "the first step again with packets on the rail means none did",
    );
  });

  test("jumping to the scene shows the stage that playing to it shows", () {
    final played = _scene()..playTo(9.seconds);
    final jumped = _present(const PresentationPosition(1))..playTo(2.seconds);

    expect(jumped.stage, played.stage);
    expect(jumped.signals.read(headDropDownQueue.traffic), isA<Overflowing>());
    for (final presentor in [played, jumped]) {
      expect(presentor.queue.packets.length, inInclusiveRange(7, 8));
      expect(presentor.queue.dropped, greaterThan(0));
    }
  });

  test("going back to scene 8 shows that scene as it ended", () {
    final presentor = _scene()
      ..clickThrough(4)
      ..playTo(45.seconds)
      ..previousSlide()
      ..playTo(46.seconds);

    expect(presentor.position.value.slide, 0);
    expect(presentor.onStage(farUpQueue), isTrue);
    expect(presentor.onStage(farDownQueue), isTrue);
    expect(presentor.onStage(aqmQueueChart), isTrue);
    expect(presentor.onStage(headDropDownQueue), isFalse);
    expect(presentor.onStage(headDropBurstQueue), isFalse);
    expect(
      (presentor.signals.read(skyCard.place) as RectPlace).rect.height,
      SkyStage.card.height + SkyStage.second,
    );
    expect(
      presentor.signals.read(cardLabel.place),
      const LabelPlace(FarPlaces.downLabel, heading: 0).on(SkyStage.card),
    );
    expect(
      presentor.signals.read(farDownQueue.traffic),
      const Steady(tempo: 3),
    );
    expect(presentor.queue, const QueueState(arrivalGap: 0.9));
    expect(presentor.signals.read(headDropBurst.queue).nextId, 1);
  });

  test("its queue stays on stage in the next scene, with the traffic the "
      "scene left it, and plays what it is given there", () {
    final presentor = _scene()
      ..clickThrough(6)
      ..nextAt(75.seconds)
      ..nextAt(95.seconds);
    expect(presentor.position.value.slide, 2);
    presentor.playTo(97.seconds);

    expect(presentor.onStage(headDropDownQueue), isTrue);
    expect(
      presentor.signals.read(headDropDownQueue.traffic),
      const Draining(tempo: 1.25, every: Duration(milliseconds: 350)),
    );
    expect(presentor.queue.packets, isEmpty);
    expect(presentor.read(headDropQueue.stopwatch.speed), 1);

    presentor.signals.set(
      headDropDownQueue.traffic,
      const Overflowing(DropPolicy.head, tempo: 1.25),
    );
    final dropped = presentor.queue.dropped;
    presentor.playTo(105.seconds);
    expect(presentor.queue.isFull || presentor.queue.sent > 8, isTrue);
    expect(
      presentor.queue.dropped,
      greaterThan(dropped),
      reason: "The next scene names no traffic, the queue plays what it has",
    );
  });

  testWidgets("no part of the uplink is cut off while the card grows to "
      "hold it", (tester) async {
    final take = await tester.take(starlinkDeck, 8);
    for (var ms = 5400; ms <= 8000; ms += 20) {
      await take.seek(stage: 6, time: Duration(milliseconds: ms));
      final cut = take
          .frame()
          .within(headDropUpQueue.name)
          .where((shape) => shape.isCut);
      expect(cut, isEmpty, reason: "At stage 7 +${ms}ms");
    }
  });

  testWidgets("no queue's rail or packet is cut off at its window while "
      "a queue resizes, at any stage", (tester) async {
    final take = await tester.take(starlinkDeck, 8);
    final queues = [
      farDownQueue.name,
      headDropDownQueue.name,
      headDropBurstQueue.name,
      headDropUpQueue.name,
    ];
    final cuts = <String>[];
    for (var stage = 0; stage < 8; stage++) {
      for (var ms = 0; ms <= 14000; ms += 50) {
        await take.seek(
          stage: stage,
          time: Duration(milliseconds: ms),
        );
        for (final shape in take.frame().shapes) {
          if (!queues.any(shape.within.contains)) continue;
          // A rail is never cut; a packet is cut only where it rides into
          // the head or falls off the card after a drop, never at the left
          // end of the rail.
          final rail = shape.label?.endsWith(" rail") ?? false;
          final cutLeft = shape.bounds.left - shape.drawn.left > 1;
          if (rail ? shape.isCut : cutLeft) {
            cuts.add("stage ${stage + 1} +${ms}ms: $shape");
          }
        }
      }
    }
    expect(cuts, isEmpty);
  });

  testWidgets("the waiting chart draws the one second chart's delay and "
      "loss up to the drain, which goes on from where they end", (
    tester,
  ) async {
    final take = await tester.take(starlinkDeck, 8);
    await take.seek(stage: 7, time: const Duration(seconds: 14));
    final frame = take.frame();
    Shape only(String label) =>
        frame.shapes.singleWhere((shape) => shape.label == label);
    for (final (history, first) in [
      ("illustrative waiting time", "wait 0"),
      ("illustrative loss", "loss 0"),
    ]) {
      // The line's round cap reaches half its width past its end.
      expect(
        only(history).bounds.right,
        moreOrLessEquals(only(first).bounds.center.dx + 2, epsilon: 1),
        reason: "$history ends at $first",
      );
    }
  });
}
