import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:starlink/burst/rail_zoom.dart";
import "package:starlink/queue/aqm_charts.dart";
import "package:starlink/queue/corner_chart.dart";
import "package:starlink/queue/far_queues.dart";
import "package:starlink/queue/queue_actor.dart";
import "package:starlink/queue/sky_cast.dart";
import "package:starlink/queue/sky_stage.dart";
import "package:starlink/queue/tap.dart";
import "package:starlink/sounds.dart";

/// The name of what drops the packets, on the card under the uplink. It
/// comes in from a little below its place. Both queues do it, so it stays
/// lit between them when the uplink fades back.
final aqmLabel = BoxActor(
  "aqm label",
  Place.rect(_aqmLabelAt.translate(0, 12)),
  (context) => const _AqmLabel(),
  parent: skyCard,
);

/// The rate each tap gets, above the far end of its link, in a size that
/// reads at the far queues' small pitch.
final aqmUpRate = BoxActor(
  "upload rate",
  Place.rect(_rateAt(FarPlaces.up)),
  (context) => _TapRate(uploadTap),
  parent: farUpQueue,
);
final aqmDownRate = BoxActor(
  "download rate",
  Place.rect(_rateAt(FarPlaces.down)),
  (context) => _TapRate(farDownTap),
  parent: farDownQueue,
);

/// Where the label stands on the card: in the free room under the uplink's
/// rail, in line with the names of the queues, and above the downlink's name
/// once the card has grown.
final _aqmLabelAt = Rect.fromLTWH(
  FarPlaces.downLabel.dx,
  FarPlaces.up.head.dy + 50,
  520,
  60,
).shift(-SkyStage.card.topLeft);

/// A box on the card whose bottom right corner is where the rate of the
/// queue at [place] ends: above the far end of its link.
Rect _rateAt(RailPlace place) => Rect.fromLTRB(
  SkyStage.queue.right - 260,
  place.head.dy - place.pitch * 0.9 - 40,
  SkyStage.queue.right,
  place.head.dy - place.pitch * 0.9,
).shift(-SkyStage.card.topLeft);

/// The stage at rest with the uplink's whole rail across the card, under
/// its own name, and the queue chart below.
final _whole = stageWide.and(
  Pose([
    uploadLabel.at(stageWideHeading),
    farUpQueue.at(FarPlaces.whole.on(SkyStage.card)),
    aqmQueueChart.at(Place.rect(aqmChartAt(0))),
  ]),
);

/// The view on the front of the uplink, where the drops are.
final _front = Pose([farUpQueue.at(FarPlaces.up.on(SkyStage.card))]);

/// The card grown for the downlink under the uplink, the chart lower.
final _twoQueues = stageWideOfTwo.and(
  Pose([aqmQueueChart.at(Place.rect(aqmChartAt(1)))]),
);

/// The downlink and its name on the grown card. They come in from a
/// little below.
final _downBelow = Pose([
  farDownQueue.at(
    RailPlace(
      FarPlaces.down.head + const Offset(0, 16),
      FarPlaces.down.pitch,
    ).on(SkyStage.card),
  ),
  cardLabel.at(
    LabelPlace(
      FarPlaces.downLabel + const Offset(0, 16),
      heading: 0,
    ).on(SkyStage.card),
  ),
]);
final _down = Pose([
  farDownQueue.at(FarPlaces.down.on(SkyStage.card)),
  cardLabel.at(
    const LabelPlace(FarPlaces.downLabel, heading: 0).on(SkyStage.card),
  ),
]);

/// How visible the uplink's line stays once the chart turns to the
/// downlink: dimmed with the uplink, or gone.
final _upGraphsAfter = Knob.number("upload graphs after", dimmedOpacity);

/// The uplink tiles of the 1,000 packets the queue first grows to.
const _thousand = 40;

/// How far the hills sink once the open taps carry what arrives.
const _drained = 0.1;

/// Four packets arrive for every one the narrow link sends: the paper's
/// 140 Mbps against a link that starts near 30 Mbps. It plays fast, so
/// the queue reaches 1,000 packets in a few seconds.
const _pushed = Growing(until: _thousand, tempo: 24);

/// The uplink's queue management keeps it between 100 and 400 packets. Its
/// tiles stand for a quarter of the downlink's, so its moves play faster
/// to carry packets at a like pace.
const _managedUp = Managed(low: 4, high: 16, tempo: 6);

/// The downlink fills with only the odd drop: the paper sees loss in up
/// to a quarter of frames at downlink queues under 500. Drops pick up once
/// the queue nears full.
const _managedDown = Managed(low: 11, high: 14, tempo: 3);

/// With the tap open, the link carries what arrives: one packet leaves
/// for every one that comes, so the queues hold and nothing drops.
const _carried = Steady(tempo: 3);

/// Scene 8: the uplink queue should fill, but Starlink keeps it short by
/// dropping packets on purpose, more often the fuller it gets.
///
/// It plays on the stage as the scene before leaves it: the download queue
/// and the rate chart leave, the upload queue takes the card and turns out
/// to be much longer, and the queue chart comes in.
///
/// Follows the paper's §4.3 (Figures 5 and 7): the uplink queue grows to
/// about 1,000 packets under a sender that exceeds the link, then falls
/// below 500 while the sender keeps pushing; the share of frames with a
/// drop rises with the queue length. Drops leave at the front, as CoDel's
/// do on dequeue, which the paper finds consistent with Starlink's head
/// drop. The downlink lets its queue come close to full.
///
/// Its graphs follow the queues on screen. How often a queue drops is a
/// hill on its own rail, which its length climbs: orange for the uplink,
/// then, once the downlink comes, the uplink fades back and a blue hill
/// rises only near the end of the downlink's rail. The hills sink as the
/// taps open.
class AqmSlide extends Slide {
  const AqmSlide();

  @override
  String get id => "AqmSlide";

  @override
  String get label => "Starlink drops packets on purpose";

  /// Its queues play on between clicks while the presenter talks.
  @override
  bool get movesWhileWaiting => true;

  @override
  bool get hasFooter => false;

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    final up = farUpQueue;
    final down = farDownQueue;
    yield* ref.stage("burst", (ref) sync* {
      ref.plan(const Duration(seconds: 12));
      ref.say(
        "Now for the second strange thing, that burst of loss. On the uplink, we send more than it can carry, and the queue grows to about a thousand packets.",
      );

      // The queue chart comes on where the rate chart stands, and takes
      // over as everything the scene does not keep leaves. Then the uplink's
      // long rail takes over from the short one, and the stage zooms out
      // over it.
      yield* ref(
        [
          aqmQueueChart.fadeIn(duration: Duration.zero),
          [
            sky,
            satellite,
            skyCard,
            uploadLabel,
            nearUpQueue,
            cornerChart,
            questionRow,
            aqmQueueChart,
          ].leaveOthers(duration: 900.ms, curve: Curves.easeInOut),
          uploadTap.label(0, 400.ms),
          [
            [
              nearUpQueue.leave(duration: Duration.zero),
              up.fadeIn(duration: Duration.zero),
            ].all(),
            Beat(
              "whole_queue",
              1800.ms,
              _whole.call,
              marks: const {"fastest": .5},
              sounds: [Sounds.whoosh.at("fastest")],
            ),
          ].sequence().delayed(500.ms),
        ].all(),
      );

      ref.set(up.traffic, _pushed);
      yield up.cueSteps(ref, full: _thousand);
      // The level shows as the queue reaches it, also while the step waits.
      yield ref.loopScript("level", (ref) sync* {
        yield* ref.waitUntil(() => up.holds(ref, _thousand));
        yield* ref(aqmThousand(1, 900.ms, curve: Curves.easeOut));
      }, times: 1);
    });

    yield* ref.stage("expected_growth", (ref) sync* {
      ref.plan(const Duration(seconds: 10));
      ref.say(
        "If the only limit were the size of the queue, you'd expect it to keep growing until it's full.",
      );

      // A click before the queue reached 1,000 lets it get there first. The
      // ghost leaves from where the chart line stands then.
      yield* ref.waitUntil(
        () => up.holds(ref, _thousand) && aqmChartRests(ref),
      );
      ref.set(aqmThousand, 1.0);
      final now = ref.read(aqmTime);
      ref.set(aqmGhostFrom, Offset(now, ref.read(aqmUpTrace).valueAt(now)));
      yield* ref.beat(
        "project_growth",
        2600.ms,
        (time) => aqmGhost(1, time, curve: Curves.easeInOut),
        marks: const {"starts": .2},
        sounds: [Sounds.draw.at("starts")],
      );
    });

    yield* ref.stage("shrinks", (ref) sync* {
      ref.plan(const Duration(seconds: 10));
      ref.say(
        "But it doesn't. It shrinks back down, to under 500, even though we're still sending way too much.",
      );

      ref.set(up.traffic, _managedUp);
      yield up.cueDrops(
        ref,
        full: _thousand,
        times: 6,
        byStep: true,
        sound: Sounds.sink.on,
      );
      yield* ref.beat(
        "half_full",
        2600.ms,
        (time) => aqmHalf(
          1,
          time * (8 / 26),
          curve: Curves.easeOut,
        ).delayed(time * (18 / 26)),
        marks: {"label": 20.5 / 26},
        sounds: [Sounds.mark.at("label")],
      );
    });

    yield* ref.stage("drops_on_purpose", (ref) sync* {
      ref.plan(const Duration(seconds: 11));
      ref.say(
        "So something is throwing packets away on purpose. And the fuller the queue gets, the more it throws away.",
      );

      // The view zooms in on the front of the queue, where the drops are.
      yield* ref.beat(
        "zoom_front",
        1500.ms,
        (time) => [
          _front(time),
          aqmChartZoom(1, time * .6, curve: Curves.easeInOutCubic),
          aqmUpHill.fadeIn(duration: Duration.zero),
        ].all(),
        marks: const {"fastest": .35},
        sounds: [Sounds.whoosh.at("fastest")],
      );
      yield up.cueDrops(
        ref,
        full: _managedUp.high,
        times: 12,
        sound: Sounds.spill.on,
      );
      yield* ref.beat(
        "upload_curve",
        1100.ms,
        (time) => aqmUpCurve(1, time, curve: Curves.easeInOut),
        marks: const {"starts": .12},
        sounds: [Sounds.draw.at("starts")],
      );
      yield* ref.beat(
        "upload_dot",
        400.ms,
        (time) => aqmUpDot(1, time, curve: Curves.easeOut),
        marks: const {"lands": .3},
        sounds: [Sounds.mark.at("lands")],
      );
    });

    yield* ref.stage("aqm", (ref) sync* {
      ref.plan(const Duration(seconds: 12));
      ref.say(
        "That's called active queue management, or A.Q.M. Think of RED, or CoDel. And Starlink has confirmed they run their own version of it.",
      );

      yield* ref.beat(
        "label",
        600.ms,
        (time) => [
          aqmLabel.fadeIn(duration: time, curve: Curves.easeOut),
          aqmLabel.to(
            Place.rect(_aqmLabelAt),
            time,
            curve: Curves.easeOutCubic,
          ),
        ].all(),
        marks: const {"lands": .35},
        sounds: [Sounds.mark.at("lands")],
      );
    });

    yield* ref.stage("downlink", (ref) sync* {
      ref.plan(const Duration(seconds: 13));
      ref.say(
        "The downlink does it too, just more gently. There, the queue gets almost full before the drops really kick in.",
      );

      // The card grows for the downlink while the uplink fades back and the
      // chart makes room for the downlink's numbers. The downlink only shows
      // once the card has grown enough to hold it.
      yield* ref(
        [
          _downBelow(Duration.zero),
          aqmDownHill.fadeIn(duration: Duration.zero),
        ].all(),
      );
      final upGraphsAfter = ref.read(_upGraphsAfter);
      yield* ref.beat(
        "two_queues",
        1100.ms,
        (time) => [
          _twoQueues(time),
          up.presence(dimmedOpacity, time * (9 / 11), curve: Curves.easeInOut),
          aqmUpGraphs(upGraphsAfter, time * (9 / 11), curve: Curves.easeInOut),
          aqmToDownlink(1, time, curve: Curves.easeInOut),
          [
            down.fadeIn(duration: time * (59 / 110), curve: Curves.easeOut),
            cardLabel.fadeIn(
              duration: time * (59 / 110),
              curve: Curves.easeOut,
            ),
            _down(time * (59 / 110), curve: Curves.easeOut),
          ].all().delayed(time * (51 / 110)),
        ].all(),
        marks: const {"fastest": .5},
        sounds: [Sounds.whoosh.at("fastest")],
      );
      ref.set(down.traffic, _managedDown);
      yield down.cueJoins(ref, times: _managedDown.low);
      // The downlink's hill draws while its queue fills, and its marker rides
      // up it with the queue.
      yield* ref.beat(
        "download_curve",
        1100.ms,
        (time) => aqmDownCurve(1, time, curve: Curves.easeInOut),
        marks: const {"starts": .12},
        sounds: [Sounds.draw.at("starts")],
      );
      yield* ref.beat(
        "download_dot",
        400.ms,
        (time) => aqmDownDot(1, time, curve: Curves.easeOut),
        marks: const {"lands": .3},
        sounds: [Sounds.mark.at("lands")],
      );
      // It breathes from here on without a rest, so the step waits for its
      // packets only.
      yield* ref.waitUntil(
        () => ref.read(down.stage.queue).packets.length >= _managedDown.low,
      );
    });

    yield* ref.stage("drops_die_down", (ref) sync* {
      ref.plan(const Duration(seconds: 12));
      ref.say(
        "And that's our second strange thing. While the tap is still narrow, the queue fills up and packets get dropped. Then the tap opens, and the drops die down.",
      );

      // The drops go on while the note recalls the narrow tap, and die down
      // as the taps open.
      yield down.cueDrops(ref);
      yield* ref.waitFor(4500.ms);
      ref
        ..set(up.traffic, _carried)
        ..set(down.traffic, _carried);
      yield* ref.beat(
        "open_taps",
        2400.ms,
        (time) => [
          aqmUpRate.fadeIn(duration: time * (1 / 6), curve: Curves.easeOut),
          aqmDownRate.fadeIn(duration: time * (1 / 6), curve: Curves.easeOut),
          uploadTap.rate(60, time, curve: Curves.easeInOut),
          farDownTap.rate(340, time, curve: Curves.easeInOut),
          aqmDropping(_drained, time, curve: Curves.easeInOut),
          aqmLabel.leave(duration: time * (1 / 3), curve: Curves.easeInOut),
        ].all(),
        marks: const {"starts": .12},
        sounds: const [Sounds.openDownload],
      );
      // Marker 2 of the one second chart is the spike this scene explains.
      yield* ref.beat(
        "check_spike",
        600.ms,
        (time) => cornerChartChecks[1](1, time, curve: Curves.easeInOutSine),
        marks: const {"ticked": .5},
        sounds: [Sounds.check.at("ticked")],
      );
    });
  }
}

/// "AQM" with the schemes it stands for.
class _AqmLabel extends StatelessWidget {
  const _AqmLabel();

  @override
  Widget build(BuildContext context) {
    final slide = context.slide;
    return Align(
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        spacing: 18,
        children: [
          Text(
            "AQM",
            style: slide.caption.copyWith(
              fontSize: 42,
              fontWeight: FontWeight.w700,
              color: slide.ink,
            ),
          ),
          Text(
            "RED, CoDel, …",
            style: slide.code.copyWith(
              fontSize: 26,
              fontWeight: FontWeight.w700,
              color: slide.muted,
            ),
          ),
        ],
      ),
    );
  }
}

/// The rate [tap] gets now, in the bottom right corner of its box.
class _TapRate extends ConsumerWidget {
  const _TapRate(this.tap);

  final Tap tap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final slide = context.slide;
    return Align(
      alignment: Alignment.bottomRight,
      child: Text(
        "${ref.watch(tap.rate).round()} Mbps",
        style: slide.code.copyWith(
          fontSize: 22,
          fontWeight: FontWeight.w700,
          color: slide.ink,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}
