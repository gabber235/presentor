import "package:flutter/foundation.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:starlink/burst/burst_view.dart";
import "package:starlink/burst/rail_zoom.dart";
import "package:starlink/queue/corner_chart.dart";
import "package:starlink/queue/far_queues.dart";
import "package:starlink/queue/one_second.dart";
import "package:starlink/queue/queue_actor.dart";
import "package:starlink/queue/queue_director.dart";
import "package:starlink/queue/queue_state.dart";
import "package:starlink/queue/sky_cast.dart";
import "package:starlink/queue/sky_stage.dart";
import "package:starlink/queue/tap.dart";
import "package:starlink/sounds.dart";

/// The download queue the scene is about, up close: eight numbered slots,
/// with its tap. It comes on zoomed in, where the far downlink has zoomed
/// to.
final headDropQueue = QueueStage("queue", arrivalGap: 0.9);
final headDropTap = Tap("hd_dl");
final headDropDownQueue = QueueActor(
  "numbered download queue",
  headDropQueue,
  _zoomed.on(SkyZoom.card),
  tap: headDropTap,
  parent: skyCard,
);

/// The same queue zoomed out for the burst test: 15 tiles of 100 packets.
/// It comes on where the numbered queue stands, showing as much rail.
final headDropBurst = QueueStage(
  "burst",
  capacity: 15,
  unit: 100,
  numbered: false,
);
final headDropBurstQueue = QueueActor(
  "burst queue",
  headDropBurst,
  _main.showing(8).on(SkyStage.card),
  tap: headDropTap,
  parent: skyCard,
);

/// The burst of 30 tiles, 3,000 packets, in sending order under that
/// queue.
final headDropBurstRow = BurstRow(
  "burst row",
  headDropBurstQueue,
  packets: _burst.packets,
  parent: skyCard,
);

/// The uplink at the burst's scale, 40 tiles of 100 packets, for the
/// queue sizes. It comes in from a little below its place.
final headDropUplink = QueueStage(
  "hd_ul",
  capacity: 40,
  unit: 100,
  numbered: false,
);
final headDropUpTap = Tap("hd_ul", base: 30);
final headDropUpQueue = QueueActor(
  "sized upload queue",
  headDropUplink,
  _upBelow,
  tap: headDropUpTap,
  colours: const PacketColours.all(PacketTint(4)),
  parent: skyCard,
);

/// The uplink's name over its rail, its size over the whole rail, and the
/// share of it its queue management keeps, over the packets it holds.
final headDropUpName = BoxActor(
  "sized upload name",
  Place.rect(
    Rect.fromLTWH(
      _upAt.railLeft(headDropUplink.capacity),
      _upAt.head.dy - _upAt.pitch * 0.9 - 4 - 60,
      300,
      60,
    ),
  ),
  (context) => CustomPaint(
    painter: _NamePainter("Upload queue", cardLabelStyle(context)),
  ),
  parent: headDropUpQueue,
);
final headDropUpSize = LayerActor(
  "upload size",
  (context) => CustomPaint(
    painter: _UpSizePainter(
      outline: context.slide.shape(4),
      style: _sizeStyle(context),
    ),
  ),
  parent: headDropUpQueue,
);
final headDropEighth = LayerActor(
  "upload eighth",
  (context) => CustomPaint(
    painter: _EighthPainter(
      outline: context.slide.shape(4),
      style: _sizeStyle(context),
    ),
  ),
  parent: headDropUpQueue,
);

/// The seconds the receiver's lanes have played: its first packet arrives
/// at 0, a second after the lanes start to come in.
final headDropLaneTime = ClockSignal(start: -1, debugLabel: "hd_lane_time");

/// What the receiver gets under head drop and under tail drop after the
/// same drop, below the card. The lanes play once by themselves, from the
/// moment they come on: they are the one writer of [headDropLaneTime].
final headDropLanes = LayerActor(
  "gap lanes",
  (context) => const _GapLanes(),
  clocks: [headDropLaneTime],
  behaviour: (ref) sync* {
    if (headDropLanesPlayed(ref)) return;
    ref.set(headDropLaneTime.speed, 1.0);
    yield* ref.waitUntil(() => headDropLanesPlayed(ref));
    ref.set(headDropLaneTime.speed, 0.0);
  },
);

/// Whether both lanes have played and the arrow between their gaps has
/// drawn.
bool headDropLanesPlayed(AnimationRef ref) =>
    ref.read(headDropLaneTime) >= _laneSeconds + _soonerSeconds;

/// How many packets the numbered queue had sent before the sender
/// stopped: the waiting time chart plots the packets sent after.
final headDropDrainFrom = Signal.constant(0, debugLabel: "hd_drain_from");

/// A small chart below the card of how long each packet that left the
/// numbered queue had waited once the sender stopped, as its label read
/// when the head picked it up: it climbs as the queue drains in order.
final headDropWaits = BoxActor(
  "waiting chart",
  const Place.rect(_waitsRoom),
  (context) => const _WaitChart(),
);

/// Where the waiting time chart stands, below the lowered card and under
/// the numbered queue's rail.
const _waitsRoom = Rect.fromLTWH(1060, 800, 760, 240);

/// Where the scene's queue pictures stand on the sky canvas, with the
/// stage at rest.
final _main = RailPlace.ofBox(SkyStage.queue, 8);

/// The numbered queue at [_main], uncut, so the packets it gets come in
/// over the link. A queue showing eight slots of rail there hands over to
/// it without a jump: they share head and pitch.
final _numbered = _main.on(SkyStage.card);

/// The numbered queue on the zoomed in stage: less than [SkyZoom.queue],
/// so the entrance, where tail drop turns a packet away, stays on the
/// card; the link runs on past the card's edge.
const _zoomed = RailPlace(Offset(1696, 640), 96);

/// The burst while it has the card to itself: its row of 30 cells reaches
/// from the card's left edge to under the rail's front. Then at the scale
/// it shares with the uplink, which makes room for the uplink under it.
const _burstWide = RailPlace(Offset(1790 - 3.5 * 38, 430), 38);
const _burstShared = RailPlace(
  Offset(1790 - 3.5 * FarPlaces.pitch, 430),
  FarPlaces.pitch,
);
const _upPlace = RailPlace(
  Offset(1790 - 3.5 * FarPlaces.pitch, 668),
  FarPlaces.pitch,
);
final _upAt = _upPlace.on(SkyStage.card);
final _upBelow = RailPlace(
  _upPlace.head + const Offset(0, 16),
  _upPlace.pitch,
).on(SkyStage.card);

/// The stage zoomed in on the far downlink, which has zoomed into the
/// place of the numbered queue and shows as much rail as that queue has.
final _farCloseUp = stageZoomed.and(
  Pose([farDownQueue.at(_zoomed.showing(8).on(SkyZoom.card))]),
);

/// The far uplink a little above its place, where it leaves to.
final _upAway = RailPlace(
  FarPlaces.up.head - const Offset(0, 36),
  FarPlaces.up.pitch,
).on(SkyStage.card);

/// The stage at rest, with room for the receiver's lanes below the card.
final _raised = stageWide.and(
  Pose([cardLabel.at(stageWideHeading), headDropDownQueue.at(_numbered)]),
);

/// The numbered queue zoomed out to the burst's scale, which the burst
/// queue takes over showing as much rail; the burst across the card, its
/// whole rail open, and at the scale it shares with the uplink.
final _burstWideShort = _burstWide.showing(8).on(SkyStage.card);
final _burstAcross = Pose([
  headDropBurstQueue.at(
    _burstWide.showing(headDropBurst.capacity).on(SkyStage.card),
  ),
]);
final _burstBesideUp = Pose([
  headDropBurstQueue.at(_burstShared.on(SkyStage.card)),
]);

/// The burst back where the numbered queue stands, showing as much rail.
final _burstAsNumbered = Pose([
  headDropBurstQueue.at(_main.showing(8).on(SkyStage.card)),
]);

/// The lowered stage with its card grown to hold the uplink under the
/// burst.
final _lowOfTwo = Pose([
  skyCard.at(
    Place.rect(
      Rect.fromLTRB(
        SkyStage.card.left,
        SkyStage.card.top,
        SkyStage.card.right,
        SkyStage.card.bottom + 0.9 * SkyStage.second,
      ).shift(stageLowered(1)),
    ),
  ),
]);

/// The uplink in its place under the burst.
final _upIn = Pose([headDropUpQueue.at(_upAt)]);
final _upOut = Pose([headDropUpQueue.at(_upBelow)]);

/// Everything that shows the uplink's size.
final _sized = [
  headDropUpQueue,
  headDropUpName,
  headDropUpSize,
  headDropEighth,
];

/// Scene 8's sender has stopped: its downlink empties at once.
const _flushed = Draining(tempo: 24, every: Duration(milliseconds: 10));

/// Every move of the numbered queue plays this much faster than normal,
/// as in scene 7.
const _tempo = 1.25;

/// A sender that keeps pushing at a queue that turns newcomers away, and
/// at one that throws its oldest packet out.
const _tailDrop = Overflowing(
  DropPolicy.tail,
  tempo: _tempo,
  hold: Duration(milliseconds: 1200),
  lull: Duration(milliseconds: 800),
);
const _headDrop = Overflowing(DropPolicy.head, tempo: _tempo);

/// How long a packet that tail drop turns away glides before it bounces off
/// the back of the full queue.
const _hitsBackWall = Duration(milliseconds: 500);

/// The queue empties quickly, to make room for the burst.
const _emptied = Draining(tempo: 6, every: Duration(milliseconds: 40));

/// The burst test: 3,000 packets, a tile for every 100, all at once.
const _burst = Bursting(packets: 30, tempo: 12);

/// What is left of the burst reaches the receiver.
const _received = Draining(tempo: 6, every: Duration(milliseconds: 80));

/// One last push at a full queue, on a rail that stays calm, and then the
/// sender stops and the queue drains in order.
const _lastPush = Overflowing(DropPolicy.head, tempo: _tempo, pressure: 0);
const _stopped = Draining(tempo: _tempo, every: Duration(milliseconds: 350));

/// Scene 9: a full queue drops its oldest packet, which a burst test
/// shows, and which explains the third strange thing.
///
/// It plays on the stage as scene 8 leaves it: the uplink and the charts
/// leave and the far downlink zooms into the card's main place, where it
/// turns out to be eight numbered slots. It ends on that queue, empty and
/// alone on the lowered card.
///
/// Every step names the traffic its queue gets and waits for the moment
/// the step is about; the queue plays on by itself until the next click.
class HeadDropSlide extends Slide {
  const HeadDropSlide();

  @override
  String get id => "HeadDropSlide";

  @override
  String get label => "A full queue drops its oldest packet";

  /// Its queues play on between clicks while the presenter talks.
  @override
  bool get movesWhileWaiting => true;

  @override
  bool get hasFooter => false;

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    final queue = headDropDownQueue;
    final burst = headDropBurstQueue;
    final up = headDropUpQueue;
    int dropped() => ref.read(queue.stage.queue).dropped;
    yield* ref.stage("tail_drop", (ref) sync* {
      ref.plan(const Duration(seconds: 11));
      ref.say(
        "So when a queue does drop a packet, which one goes? Most routers do something called tail drop. If the queue is full, the new packet just doesn't get in.",
      );

      // Scene 8's uplink and charts leave and its downlink empties, while
      // the stage zooms in on that downlink. Empty, it turns out to be the
      // eight numbered slots.
      ref.set(farDownQueue.traffic, _flushed);
      yield* ref(
        [
          [
            sky,
            satellite,
            skyCard,
            cardLabel,
            farDownQueue,
            cornerChart,
            questionRow,
          ].leaveOthers(duration: 900.ms, curve: Curves.easeInOut),
          farUpQueue.to(_upAway, 900.ms, curve: Curves.easeIn),
          farDownTap.rate(100, 1200.ms).delayed(300.ms),
          // The link's band fades in on the way, so the numbered queue's
          // band is there before that queue takes over.
          farDownTap
              .shown(1, 1000.ms, curve: Curves.easeInOut)
              .delayed(1200.ms),
          Beat(
            "close_up",
            2200.ms,
            _farCloseUp.call,
            marks: const {"fastest": .5},
            sounds: [Sounds.whoosh.at("fastest")],
          ).delayed(500.ms),
        ].all(),
      );
      yield* ref.waitUntil(() => farDownQueue.isClear(ref));
      ref.set(headDropTap.shown, 1.0);
      yield* ref(
        [
          farDownQueue.leave(duration: Duration.zero),
          queue.fadeIn(duration: Duration.zero),
        ].all(),
      );

      ref.set(queue.traffic, _tailDrop);
      yield ref(
        Beat(
          "fill_slots",
          2300.ms,
          Choreographer.wait,
          sounds: const [Sounds.stack],
        ),
      );
      yield queue.cueDrops(ref, after: _hitsBackWall, sound: Sounds.tail);
      yield* ref.waitUntil(() => queue.hasDropped(ref, 1));
    });

    yield* ref.stage("head_drop", (ref) sync* {
      ref.plan(const Duration(seconds: 16));
      ref.say(
        "Starlink does the opposite. It uses head drop. The new packet does get in, and the oldest one, at the front, gets thrown out instead. Keep pushing, and it's always the front one that goes.",
      );

      final bounced = dropped();
      ref.set(queue.traffic, _headDrop);
      yield queue.cueDrops(ref);
      yield* ref.waitUntil(() => queue.hasDropped(ref, bounced + 1));
    });

    yield* ref.stage("shorter_waits", (ref) sync* {
      ref.plan(const Duration(seconds: 11));
      ref.say(
        "Why would you do that? Well, the packet at the front has already waited the longest. Throw that one out, and everyone behind it waits a little less.",
      );

      yield* ref.beat(
        "packet_waits",
        500.ms,
        (time) => queue.stage.waitLabels(1, time),
        marks: const {"lands": .5},
        sounds: [Sounds.pop.at("lands")],
      );
    });

    yield* ref.stage("sooner_notice", (ref) sync* {
      ref.plan(const Duration(seconds: 15));
      ref.say(
        "And there's a second bonus. The receiver spots the missing packet right away, instead of waiting for the whole queue to drain. So the sender finds out much sooner that it should slow down.",
      );

      // The queue rests, so the eye goes to the receiver, and the stage
      // rises to make room for the receiver's lanes.
      ref.set(queue.traffic, const Resting());
      yield* ref(
        [
          queue.stage.waitLabels(0, 400.ms),
          Beat(
            "raise_queue",
            1.seconds,
            _raised.call,
            marks: const {"fastest": .5},
            sounds: [Sounds.whoosh.at("fastest")],
          ),
          headDropLanes
              .fadeIn(duration: 600.ms, curve: Curves.easeInOut)
              .delayed(500.ms),
        ].all(),
      );
      var index = 0;
      yield ref.loopScript("pairs", (ref) sync* {
        final at = index++ * _laneBeat + .13;
        yield* ref.waitUntil(() => ref.read(headDropLaneTime) >= at);
        yield* ref.beat(
          "arrive",
          100.ms,
          Choreographer.wait,
          sounds: const [Sounds.packet],
        );
      }, times: _laneTiles);
      // The receiver spots the gap of one lane long before the other's.
      yield ref.loopScript("notices", (ref) sync* {
        for (final (name, lost) in [
          ("head_drop_spotted", _headLost),
          ("tail_drop_spotted", _tailLost),
        ]) {
          yield* ref.waitUntil(
            () => ref.read(headDropLaneTime) >= (lost + 1) * _laneBeat,
          );
          yield* ref.beat(
            name,
            300.ms,
            Choreographer.wait,
            marks: const {"lands": .4},
            sounds: [Sounds.settle.at("lands")],
          );
        }
        yield* ref.waitUntil(() => ref.read(headDropLaneTime) >= _laneSeconds);
        yield* ref.beat(
          "sooner",
          (_soonerSeconds * 1000).round().ms,
          Choreographer.wait,
          sounds: const [Sounds.draw],
        );
      }, times: 1);
      yield* ref.waitUntil(() => headDropLanesPlayed(ref));
    });

    yield* ref.stage("burst", (ref) sync* {
      ref.plan(const Duration(seconds: 9));
      ref.say(
        "So how do the authors know this? They send a burst of 3,000 packets, all at once.",
      );

      // The stage takes the room again as the lanes leave.
      yield* ref.beat(
        "lower_queue",
        1300.ms,
        (time) => [
          headDropLanes.leave(
            duration: time * (5 / 13),
            curve: Curves.easeInOut,
          ),
          stageLow(time * (10 / 13)).delayed(time * (3 / 13)),
        ].all(),
        marks: {"slide": 8 / 13},
        sounds: [Sounds.shift.at("slide")],
      );
      // The queue empties quickly while it zooms out to the burst's scale;
      // empty, the longer burst queue takes over and its rail opens up to
      // the left as the row comes in.
      ref.set(queue.traffic, _emptied);
      yield* ref.beat(
        "zoom_out",
        1300.ms,
        (time) => queue.to(_burstWideShort, time, curve: Curves.easeInOutCubic),
        marks: const {"fastest": .3, "zoom": .5},
        sounds: [Sounds.whoosh.at("zoom")],
      );
      yield* ref.waitUntil(() => queue.isClear(ref));
      yield* ref(
        [
          queue.leave(duration: Duration.zero),
          burst.fadeIn(duration: Duration.zero),
          burst.to(_burstWideShort, Duration.zero),
        ].all(),
      );
      yield* ref.beat(
        "open_rail",
        500.ms,
        (time) => [
          _burstAcross(time, curve: Curves.easeOut),
          headDropBurstRow.fadeIn(duration: time * .8, curve: Curves.easeOut),
        ].all(),
        marks: const {"lit": .3},
        sounds: [Sounds.dispatch.at("lit"), Sounds.burst.atEnd],
      );

      ref.set(burst.traffic, _burst);
      yield burst.cueDrops(ref, sound: Sounds.rapid);
      yield* ref.waitUntil(() => burst.hasTaken(ref, _burst.packets));
    });

    yield* ref.stage("last_survive", (ref) sync* {
      ref.plan(const Duration(seconds: 10));
      ref.say(
        "With tail drop, the first packets would make it through. But here, it's the last ones that survive.",
      );

      ref.set(burst.traffic, _received);
      yield ref(
        Beat(
          "survivors_arrive",
          300.ms,
          Choreographer.wait,
          sounds: const [Sounds.recede],
        ),
      );
      yield* ref.waitUntil(() => burst.isEmpty(ref));
    });

    yield* ref.stage("queue_sizes", (ref) sync* {
      ref.plan(const Duration(seconds: 16));
      ref.say(
        "And where the survivors start tells us how big the queue is. About fifteen hundred packets on the downlink, and four thousand on the uplink. So on the uplink, A.Q.M. keeps the queue at just an eighth of what it could hold.",
      );

      // The uplink holds the 500 its queue management lets it keep.
      up.fill(ref, 5);
      ref.set(headDropUpTap.shown, 1.0);
      yield* ref(
        [
          // The outline fits the survivors and shows the downlink's size;
          // then the burst shrinks to make room, and the uplink comes in
          // once the card has grown enough to hold it.
          Beat(
            "survivors",
            900.ms,
            (time) =>
                headDropBurstRow.fit(1, time, curve: Curves.easeInOutCubic),
            marks: const {"fastest": .5},
            sounds: [Sounds.swish.at("fastest")],
          ).delayed(1200.ms),
          Beat(
            "downlink_size",
            400.ms,
            (time) =>
                headDropBurstRow.size(1, time, curve: Curves.easeOutCubic),
            marks: const {"lands": .25},
            sounds: [Sounds.pop.at("lands")],
          ).delayed(3600.ms),
          Beat(
            "make_room",
            1.seconds,
            _burstBesideUp.call,
            marks: const {"fastest": .5},
            sounds: [Sounds.swish.at("fastest")],
          ).delayed(4400.ms),
          // The card's edge clips the uplink, so it comes in only once the
          // card holds it.
          [
            _lowOfTwo(1000.ms),
            [
              up.fadeIn(duration: 540.ms, curve: Curves.easeOut),
              headDropUpName.fadeIn(duration: Duration.zero),
              _upIn(540.ms, curve: Curves.easeOut),
            ].all(),
            Beat(
              "uplink_size",
              500.ms,
              (time) =>
                  headDropUpSize.fadeIn(duration: time, curve: Curves.easeOut),
              marks: const {"lands": .3},
              sounds: [Sounds.pop.at("lands")],
            ).delayed(200.ms),
          ].sequence().delayed(5600.ms),
          Beat(
            "one_eighth",
            600.ms,
            (time) =>
                headDropEighth.fadeIn(duration: time, curve: Curves.easeOut),
            marks: const {"lands": .35},
            sounds: [Sounds.impact.at("lands")],
          ).delayed(10500.ms),
        ].all(),
      );
    });

    yield* ref.stage("drain_in_order", (ref) sync* {
      ref.plan(const Duration(seconds: 17));
      ref.say(
        "And this also explains that strange ending. Once we stop sending, nothing pushes packets out of the front anymore. So the drops stop, and the packets drain in order, each one waiting a little longer than the one before.",
      );

      // The card shrinks back only once the uplink has gone, so its edge
      // never cuts through it.
      yield* ref(
        [
          stageLow(900.ms).delayed(480.ms),
          for (final actor in _sized)
            actor.leave(duration: 480.ms, curve: Curves.easeIn),
          _upOut(480.ms, curve: Curves.easeIn),
          headDropBurstRow.leave(duration: 600.ms, curve: Curves.easeInOut),
          Beat(
            "number_packets",
            1400.ms,
            _burstAsNumbered.call,
            marks: const {"fastest": .5},
            sounds: [Sounds.whoosh.at("fastest")],
          ).delayed(300.ms),
        ].all(),
      );
      // The numbered queue left at the burst's scale; it takes over where
      // the burst now stands.
      yield* ref(
        [
          burst.leave(duration: Duration.zero),
          queue.fadeIn(duration: Duration.zero),
          queue.to(_numbered, Duration.zero),
        ].all(),
      );
      yield* ref.beat(
        "packet_waits",
        400.ms,
        (time) => queue.stage.waitLabels(1, time),
        marks: const {"lands": .5},
        sounds: [Sounds.pop.at("lands")],
      );
      // One last push drops the front, then the sender stops. The chart
      // below plots how long each packet that leaves had waited.
      final pushed = dropped();
      ref.set(queue.traffic, _lastPush);
      yield queue.cueDrops(ref);
      yield* ref.waitUntil(() => queue.hasDropped(ref, pushed + 1));
      yield* ref.waitFor(500.ms);
      ref
        ..set(headDropDrainFrom, ref.read(queue.stage.pickedUp).length)
        ..set(queue.traffic, _stopped);
      yield queue.cueSends(ref);
      var plotted = ref.read(headDropDrainFrom);
      yield ref.loopScript("points", (ref) sync* {
        yield* ref.waitUntil(
          () => ref.read(queue.stage.pickedUp).length > plotted,
        );
        plotted = ref.read(queue.stage.pickedUp).length;
        yield* ref.beat(
          "trace",
          170.ms,
          Choreographer.wait,
          sounds: const [Sounds.sketch],
        );
      }, times: queue.stage.capacity);
      yield* ref.beat(
        "wait_chart",
        500.ms,
        (time) => headDropWaits.fadeIn(duration: time, curve: Curves.easeOut),
        marks: const {"starts": .2},
        sounds: [Sounds.draw.at("starts")],
      );
      yield* ref.waitUntil(() => queue.isClear(ref));
      // Marker 3 of the one second chart is the ending this scene explains.
      yield* ref.beat(
        "check_line",
        600.ms,
        (time) => cornerChartChecks[2](1, time, curve: Curves.easeOut),
        marks: const {"ticked": .5},
        sounds: [Sounds.check.at("ticked")],
      );
    });
  }
}

TextStyle _sizeStyle(BuildContext context) =>
    context.slide.caption.copyWith(fontSize: 30, fontWeight: FontWeight.w700);

/// A queue's name, its bottom left corner in the bottom left corner of its
/// box.
class _NamePainter extends CustomPainter {
  _NamePainter(this.text, this.style);

  final String text;
  final TextStyle style;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawText(
    text,
    style,
    Offset(0, size.height),
    anchor: Alignment.bottomLeft,
  );

  @override
  bool shouldRepaint(_NamePainter old) =>
      old.text != text || old.style != style;
}

/// The uplink's rail on the card.
Rect get _upRail =>
    railOutline(_upAt, headDropUplink.capacity, centerY: _upAt.head.dy);

/// The uplink's size over its rail.
class _UpSizePainter extends CustomPainter {
  _UpSizePainter({required this.outline, required this.style});

  final Color outline;
  final TextStyle style;

  @override
  void paint(Canvas canvas, Size size) {
    final rail = _upRail;
    canvas
      ..drawRRect(
        RRect.fromRectAndRadius(rail, Radius.circular(_upAt.pitch * 0.24)),
        Paint()
          ..color = outline
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      )
      ..drawText(
        "4,000",
        style.copyWith(color: outline),
        Offset(rail.center.dx, rail.top - 24),
        anchor: Alignment.center,
      );
  }

  @override
  bool shouldRepaint(_UpSizePainter old) =>
      old.outline != outline || old.style != style;
}

/// The share of the uplink its queue management keeps, around the five
/// tiles at its front: 500 of the 4,000 packets.
class _EighthPainter extends CustomPainter {
  _EighthPainter({required this.outline, required this.style});

  final Color outline;
  final TextStyle style;

  @override
  void paint(Canvas canvas, Size size) {
    final rail = _upRail;
    final kept = Rect.fromLTRB(
      _upAt.slotX(4.5),
      rail.top - 4,
      rail.right + 2,
      rail.bottom + 4,
    );
    canvas
      ..drawRRect(
        RRect.fromRectAndRadius(kept, Radius.circular(_upAt.pitch * 0.24)),
        Paint()
          ..color = outline
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4,
      )
      ..drawText(
        "⅛",
        style.copyWith(color: outline),
        Offset(kept.center.dx, kept.bottom + 26),
        anchor: Alignment.center,
      );
  }

  @override
  bool shouldRepaint(_EighthPainter old) =>
      old.outline != outline || old.style != style;
}

/// Seconds between two packets reaching the receiver in the lanes.
const _laneBeat = 0.45;

/// Packets in each lane, and the number of the first.
const _laneTiles = 14;
const _laneFirst = 5;

/// The lost packet in each lane: head drop loses the front of a full
/// queue of eight, so the next one out is already late; tail drop loses
/// the newcomer, behind the eight still waiting.
const _headLost = 2;
const _tailLost = _headLost + 8;

/// Seconds the lanes play until their last packet arrives, and the seconds
/// the arrow between their two gaps takes to draw after that.
const _laneSeconds = _laneTiles * _laneBeat + 0.2;
const _soonerSeconds = 0.8;

/// What the receiver gets under head drop and under tail drop after the
/// same drop: the gap shows up at once in one lane, and only after the
/// whole queue in the other.
class _GapLanes extends ConsumerWidget {
  const _GapLanes();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final slide = context.slide;
    final time = ref.watch(headDropLaneTime);
    return CustomPaint(
      painter: _GapLanesPainter(
        time: time,
        sooner: Curves.easeOut.transform(
          ((time - _laneSeconds) / _soonerSeconds).clamp(0.0, 1.0),
        ),
        colors: slide.shapes,
        empty: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.06),
        muted: slide.muted,
        accent: slide.shape(4),
        ink: slide.ink,
        name: slide.caption.copyWith(
          fontSize: 32,
          fontWeight: FontWeight.w700,
          color: slide.ink,
        ),
        note: slide.caption.copyWith(fontSize: 26, color: slide.muted),
        number: slide.code.copyWith(
          fontSize: 27,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
  }
}

class _GapLanesPainter extends CustomPainter {
  _GapLanesPainter({
    required this.time,
    required this.sooner,
    required this.colors,
    required this.empty,
    required this.muted,
    required this.accent,
    required this.ink,
    required this.name,
    required this.note,
    required this.number,
  });

  final double time;
  final double sooner;
  final List<Color> colors;
  final Color empty;
  final Color muted;
  final Color accent;
  final Color ink;
  final TextStyle name;
  final TextStyle note;
  final TextStyle number;

  static const _left = 170.0;
  static const _first = 500.0;
  static const _step = 88.0;
  static const _side = 66.0;
  static const _headY = 745.0;
  static const _tailY = 905.0;

  double _x(int index) => _first + index * _step;

  @override
  void paint(Canvas canvas, Size size) {
    _text(canvas, "Arriving at the receiver", note, const Offset(_left, 672));
    _lane(canvas, "Head drop", _headY, _headLost);
    _lane(canvas, "Tail drop", _tailY, _tailLost);
    if (sooner > 0) _sooner(canvas);
  }

  void _lane(Canvas canvas, String title, double y, int lost) {
    _text(canvas, title, name, Offset(_left, y));
    for (var index = 0; index < _laneTiles; index++) {
      final pop = ((time - index * _laneBeat) / 0.25).clamp(0.0, 1.0);
      final rest = Rect.fromCenter(
        center: Offset(_x(index), y),
        width: _side,
        height: _side,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rest, const Radius.circular(13)),
        Paint()..color = empty,
      );
      if (pop <= 0) continue;
      final id = _laneFirst + index;
      if (index == lost) {
        _gap(canvas, rest, pop, time - (index + 1) * _laneBeat);
        continue;
      }
      final side = _side * Curves.easeOutBack.transform(pop);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: rest.center, width: side, height: side),
          Radius.circular(side * 0.22),
        ),
        Paint()
          ..color = colors[(id - 1) % colors.length].withValues(alpha: pop),
      );
      _centred(
        canvas,
        "$id",
        number.copyWith(color: number.color!.withValues(alpha: pop)),
        rest.center,
      );
    }
  }

  /// The missing packet's slot, [since] seconds after the next packet
  /// gave it away: a dashed outline that turns into a warning, with the
  /// sender told to slow down above it.
  void _gap(Canvas canvas, Rect rest, double pop, double since) {
    final found = (since / 0.3).clamp(0.0, 1.0);
    final color = Color.lerp(muted, accent, found)!.withValues(alpha: pop);
    final outline = Path()
      ..addRRect(RRect.fromRectAndRadius(rest, const Radius.circular(13)));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    for (final metric in outline.computeMetrics()) {
      for (var at = 0.0; at < metric.length; at += 14) {
        canvas.drawPath(metric.extractPath(at, at + 8), paint);
      }
    }
    _centred(
      canvas,
      found > 0.5 ? "!" : "?",
      number.copyWith(color: color, fontSize: 30),
      rest.center,
    );
    if (since <= 0) return;
    // A ring spreads once as the receiver notices.
    final ring = (since / 0.7).clamp(0.0, 1.0);
    if (ring < 1) {
      canvas.drawCircle(
        rest.center,
        _side * (0.6 + 0.7 * ring),
        Paint()
          ..color = accent.withValues(alpha: 0.5 * (1 - ring))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4,
      );
    }
    final told = ((since - 0.2) / 0.4).clamp(0.0, 1.0);
    if (told <= 0) return;
    _centred(
      canvas,
      "← slow down",
      note.copyWith(
        color: accent.withValues(alpha: told),
        fontWeight: FontWeight.w700,
      ),
      rest.center - Offset(0, _side * 0.5 + 22 + 6 * (1 - told)),
    );
  }

  /// An arrow from the tail drop lane's gap back to the head drop lane's,
  /// named "sooner".
  void _sooner(Canvas canvas) {
    final y = (_headY + _tailY) / 2 - 4;
    final from = _x(_tailLost);
    final to = _x(_headLost);
    final tip = from + (to - from) * Curves.easeInOutCubic.transform(sooner);
    final paint = Paint()
      ..color = ink.withValues(alpha: 0.7 * sooner)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas
      ..drawLine(Offset(from, y), Offset(tip, y), paint)
      ..drawArrowHead(
        Offset(tip, y),
        const Offset(-1, 0),
        paint,
        length: 14,
        halfWidth: 10,
      );
    _centred(
      canvas,
      "sooner",
      name.copyWith(color: ink.withValues(alpha: sooner)),
      Offset((from + to) / 2, y - 24),
    );
  }

  void _text(Canvas canvas, String text, TextStyle style, Offset leftMiddle) =>
      canvas.drawText(text, style, leftMiddle);

  @override
  bool shouldRepaint(_GapLanesPainter old) =>
      old.time != time || old.sooner != sooner || old.accent != accent;

  void _centred(Canvas canvas, String text, TextStyle style, Offset center) =>
      canvas.drawText(text, style, center, anchor: Alignment.center);
}

/// How long each packet that left the numbered queue since the sender
/// stopped had waited, one dot per packet in the order they left, on a
/// small card, with the share of packets the queue lost alongside, as the
/// one second chart draws delay and loss together.
class _WaitChart extends ConsumerWidget {
  const _WaitChart();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final slide = context.slide;
    final from = ref.watch(headDropDrainFrom);
    final waits = ref.watch(headDropQueue.pickedUp).sublist(from);
    final losses = ref.watch(headDropQueue.queue).lossShares;
    return CustomPaint(
      size: Size.infinite,
      painter: _WaitChartPainter(
        waits: waits,
        losses: [
          for (var index = 0; index < waits.length; index++)
            if (from + index < losses.length) losses[from + index],
        ],
        surface: slide.surface,
        line: slide.shape(0),
        // The one second chart's loss colour.
        loss: slide.shape(4),
        axis: slide.muted,
        label: slide.caption.copyWith(fontSize: 24, color: slide.muted),
      ),
    );
  }
}

class _WaitChartPainter extends CustomPainter {
  _WaitChartPainter({
    required this.waits,
    required this.losses,
    required this.surface,
    required this.line,
    required this.loss,
    required this.axis,
    required this.label,
  });

  /// Each packet's waiting time in seconds, in the order they left.
  final List<double> waits;

  /// For each packet in [waits], the share of the packets that left the
  /// front with it that the queue dropped, from 0 to 1.
  final List<double> losses;
  final Color surface;
  final Color line;
  final Color loss;
  final Color axis;
  final TextStyle label;

  /// The packets the chart makes room for: the full queue that drains.
  static const _room = 8;

  /// The waiting times of the drain's first and last packet, in seconds,
  /// as the scene plays them: the first waited in the full queue, the last
  /// waited longest. The chart draws them where the one second chart's
  /// delay holds and where it ends ([heldDelay], [topDelay]), so the drain
  /// climbs as that chart's ending does. The axes carry no values, as on
  /// the one second chart.
  static const _fullWait = 4.1;
  static const _lastWait = 8.5;

  /// The share of packets the last push dropped, every other one, which
  /// the chart draws where the one second chart's loss settles
  /// ([settledLoss]).
  static const _pushLoss = 0.5;

  /// The share of the plot's width the drain takes, on its right. Left of
  /// it the chart draws the one second chart's delay and loss up to its
  /// ending, as illustrative values no packet of this scene measured, so
  /// the chart reads as that chart's ending.
  static const _climb = 0.25;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset.zero & size,
        const Radius.circular(SkyStage.cardRadius),
      ),
      Paint()..color = surface,
    );
    final chart = Plot(
      Offset.zero & size,
      const EdgeInsets.fromLTRB(80, 68, 52, 56),
      stroke: 4,
    );
    // The axes reach past the values: 24 across on both sides, for the
    // dots at the ends of the lines, and 8 above them.
    final plot = Rect.fromLTRB(
      chart.area.left - 24,
      chart.area.top - 8,
      chart.area.right + 24,
      chart.area.bottom,
    );
    final stroke = Paint()
      ..color = axis
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    canvas
      ..drawLine(plot.bottomLeft, plot.topLeft, stroke)
      ..drawArrowHead(
        plot.topLeft,
        const Offset(0, -1),
        stroke,
        length: 12,
        halfWidth: 8,
      )
      ..drawLine(plot.bottomLeft, plot.bottomRight, stroke)
      ..drawArrowHead(
        plot.bottomRight,
        const Offset(1, 0),
        stroke,
        length: 12,
        halfWidth: 8,
      );
    canvas
      ..inspectAs("waiting time")
      ..drawText("waiting time", label, plot.topLeft + const Offset(18, -26))
      ..inspectAs("packets leaving")
      ..drawText(
        "packets leaving",
        label,
        Offset(plot.right, plot.bottom + 28),
        anchor: Alignment.centerRight,
      );
    // The drain takes the last of the width, a packet at each of its
    // points; the one second chart's ending fills the rest.
    const drain = 1 - _climb;
    double across(int index) => drain + _climb * index / (_room - 1);
    // The drain starts where the illustrative lines end, so its first
    // packet's wait and loss set the scale once they are known.
    final full = waits.isEmpty ? _fullWait : waits.first;
    final pushed = losses.isEmpty || losses.first <= 0
        ? _pushLoss
        : losses.first;
    double waitHeight(double wait) =>
        heldDelay +
        (topDelay - heldDelay) * (wait - full) / (_lastWait - _fullWait);
    Offset at(int index) => chart.at(across(index), waitHeight(waits[index]));
    Offset lostAt(int index) =>
        chart.at(across(index), settledLoss * losses[index] / pushed);

    // The one second chart's delay and loss up to its ending, made up to
    // look as that chart does: no packet of this scene left then. A point
    // every 5 ms of it.
    const until = oneSecond - endStretch;
    Path history(double Function(double ms) height) => chart.trace(
      0,
      drain,
      (share) => height(share / drain * until),
      step: drain * 5 / until,
    );
    chart
      ..drawSeries(canvas, history(lossAt), loss, name: "illustrative loss")
      ..drawSeries(
        canvas,
        history(delayAt),
        line,
        name: "illustrative waiting time",
      );

    // Each packet of the drain is a dot on its line: points of the chart's
    // data, as its lines are.
    for (final (name, color, count, point) in [
      ("loss", loss, losses.length, lostAt),
      ("wait", line, waits.length, at),
    ]) {
      if (count == 0) continue;
      final path = Path()..moveTo(point(0).dx, point(0).dy);
      for (var index = 1; index < count; index++) {
        path.lineTo(point(index).dx, point(index).dy);
      }
      chart.drawSeries(canvas, path, color, name: name);
      for (var index = 0; index < count; index++) {
        canvas
          ..inspectAs("$name $index", chart: chart.box)
          ..drawCircle(point(index), 8, Paint()..color = color);
      }
    }
  }

  @override
  bool shouldRepaint(_WaitChartPainter old) =>
      !listEquals(old.waits, waits) ||
      !listEquals(old.losses, losses) ||
      old.surface != surface ||
      old.line != line ||
      old.loss != loss ||
      old.axis != axis;
}
