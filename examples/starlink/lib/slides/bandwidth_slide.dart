import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:starlink/burst/rail_zoom.dart";
import "package:starlink/queue/corner_chart.dart";
import "package:starlink/queue/far_queues.dart";
import "package:starlink/queue/queue_actor.dart";
import "package:starlink/queue/queue_director.dart";
import "package:starlink/queue/rate_chart.dart";
import "package:starlink/queue/rate_track.dart";
import "package:starlink/queue/sky_cast.dart";
import "package:starlink/queue/sky_stage.dart";
import "package:starlink/queue/tap.dart";
import "package:starlink/sounds.dart";

/// The download queue and its tap.
final bandwidthDownlink = QueueStage("bw_dl", arrivalGap: 0.9);
final bandwidthDownTap = Tap("bw_dl", note: "3.4× in ≈ 400 ms");

/// The download queue on the stage's card. It comes on where scene 6's
/// replay stood, in the small card.
final bandwidthDownQueue = QueueActor(
  "download queue",
  bandwidthDownlink,
  RailPlace.ofBox(SkyStage.smallQueue, 8).on(SkyStage.smallCard),
  tap: bandwidthDownTap,
  colours: const PacketColours.all(PacketTint(0)),
  parent: skyCard,
);

/// Scene seconds, which the chart and the bandwidth of the taps follow; it
/// starts a chart's width in, so the chart opens with a history.
final bandwidthTime = ClockSignal(start: 12, debugLabel: "bw_time");
final _drawn = Signal.constant(0.0, debugLabel: "bw_line_drawn");

/// The bandwidth each tap gets and the rate each receiver sees, in Mbps.
final bandwidthDownAllocation = Signal.constant(
  const RateTrack(100),
  debugLabel: "bw_dl_allocation",
);
final bandwidthDownReceived = Signal.constant(
  const RateTrack(50),
  debugLabel: "bw_dl_received",
);
final bandwidthUpAllocation = Signal.constant(
  const RateTrack(30),
  debugLabel: "bw_ul_allocation",
);
final bandwidthUpReceived = Signal.constant(
  const RateTrack(0),
  debugLabel: "bw_ul_received",
);

/// The room the rate chart keeps round its rates, with room right of its
/// lines for their names.
final _margin = RateChart.room(labelRoom: 300);

/// The box of [bandwidthRateChart]: its rates span [SkyZoom.pairPlot].
final bandwidthRateChartBox = Plot.around(SkyZoom.pairPlot, _margin).box;

/// The received rates over scene time, below the card. While it is up,
/// each tap is as wide as its allocation says at that time; scene time
/// stops when it leaves.
final bandwidthRateChart = BoxActor(
  "rate chart",
  Place.rect(bandwidthRateChartBox),
  (context) => const _RateChart(),
  clocks: [bandwidthTime],
  behaviour: (ref) sync* {
    while (true) {
      final time = ref.read(bandwidthTime);
      ref
        ..set(
          bandwidthDownTap.rate,
          ref.read(bandwidthDownAllocation).valueAt(time),
        )
        ..set(uploadTap.rate, ref.read(bandwidthUpAllocation).valueAt(time));
      yield const EmptyPerformer();
    }
  },
);

/// The stage opened up from scene 6's small card and zoomed in on the
/// download queue, so it reads from the back of the room.
final _open = stagePair.and(
  Pose([bandwidthDownQueue.at(SkyZoom.pairQueue.on(SkyZoom.pairCard))]),
);

/// Every move of the queues plays this much faster than normal at the
/// base rate, as in the head drop scene.
const _tempo = 1.25;

/// A sender at 50 Mbps: everything flows straight through.
const _gentle = Trickling(tempo: _tempo);

/// A sender at 500 Mbps, on the downlink and, with a rail that stays
/// calm, on the uplink.
const _hard = Flooding(tempo: _tempo);
const _hardUp = Flooding(tempo: _tempo, pressure: 0);

/// The sender has stopped. The queues empty quickly: in the paper, well
/// before the allocation falls back.
const _stopped = Draining();

/// Seconds the bandwidth takes to grow: the paper's 400 ms, six times
/// slower.
const _ramp = 2.4;

/// Seconds the download allocation takes to fall back once the queue is
/// empty (the paper's 200 ms), and how long the upload one holds first
/// (175 ms).
const _decay = 1.2;
const _upHold = 1.05;

/// [tap]'s rate steps forward as it starts to change and back once it has
/// changed for [seconds], so the eye follows its digits while they roll. The
/// step forward is the beat [name]; [sound] counts along with the rate, so
/// it starts with it.
Choreographer _focusWhileChanging(
  Tap tap,
  double seconds,
  String name,
  SoundKind sound,
) => [
  Beat(
    name,
    500.ms,
    (time) => tap.focus(1, time, curve: Curves.easeOut),
    marks: const {"turns": .02},
    sounds: [sound.at("turns")],
  ),
  tap
      .focus(0, 700.ms, curve: Curves.easeInOut)
      .delayed((seconds * 1000).round().ms),
].all();

/// Scene 7: the first of the three strange things, the climb. The tap
/// opens only while the queue stays full, on the downlink and the uplink,
/// and closes once it empties.
///
/// The tap is how fast the head drains the queue. Every rate the scene
/// shows follows the paper's §4.2 (Figures 5, 6 and 13), six times slower.
/// It plays on the stage scene 6 brings on: it opens the small card up,
/// and tells its two queues what traffic they get.
class BandwidthSlide extends Slide {
  const BandwidthSlide();

  @override
  String get id => "BandwidthSlide";

  @override
  String get label => "The tap opens under pressure";

  /// Its queues play on between clicks while the presenter talks.
  @override
  bool get movesWhileWaiting => true;

  @override
  bool get hasFooter => false;

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    final down = bandwidthDownQueue;
    final up = nearUpQueue;

    double now() => ref.read(bandwidthTime);
    void glide(
      Signal<RateTrack> track,
      double to, {
      double? at,
      double seconds = 0.6,
      Curve curve = Curves.easeInOut,
    }) => ref.set(
      track,
      ref.read(track).glide(at ?? now(), to, seconds: seconds, curve: curve),
    );

    yield* ref.stage("gentle", (ref) sync* {
      ref.plan(const Duration(seconds: 20));
      ref.say(
        "To explain it, let's picture the queue like this. Packets wait in line, and they leave through this tap. How wide the tap is open sets how fast the queue drains. If you send gently, say 50 megabits per second, everything flows straight through. The queue stays empty.",
      );
      ref.set(bandwidthTime.speed, 1.0);
      yield* ref(down.fadeIn(duration: Duration.zero));
      yield* ref.beat(
        "open_queue",
        2200.ms,
        (time) => [
          _open(time * (16 / 22)),
          bandwidthDownTap
              .shown(1, time * (9 / 22), curve: Curves.easeInOut)
              .delayed(time * (13 / 22)),
        ].all(),
        marks: {"fastest": 8 / 22, "tap": 17.5 / 22},
        sounds: [Sounds.whoosh.at("fastest"), Sounds.click.at("tap")],
      );

      ref.set(down.traffic, _gentle);
      final arrivals = down.cueJoins(ref);
      final departures = down.cueSends(ref);
      yield arrivals;
      yield departures;
      yield* ref.beat(
        "rate_chart",
        800.ms,
        (time) {
          ref.cancel(arrivals);
          ref.cancel(departures);
          return [
            bandwidthRateChart.fadeIn(
              duration: time * .4,
              curve: Curves.easeOut,
            ),
            _drawn(1, time * .55, curve: Curves.easeInOut).delayed(time * .45),
          ].all();
        },
        wait: 8500.ms,
        marks: const {"starts": .45},
        sounds: [Sounds.draw.at("starts")],
      );
    });

    yield* ref.stage("push_hard", (ref) sync* {
      ref.plan(const Duration(seconds: 12));
      ref.say(
        "But now we push hard, 500 megabits per second. At first, Starlink only gives you about 100, so the queue starts filling up.",
      );

      ref.set(down.traffic, _hard);
      yield down.cueJoins(ref, times: down.stage.capacity);
      glide(bandwidthDownReceived, 100, seconds: 1.2);
      yield* ref.beat(
        "label_rate",
        500.ms,
        (time) => bandwidthDownTap.label(1, time, curve: Curves.easeOut),
        marks: const {"lands": .3},
        sounds: [Sounds.mark.at("lands")],
      );
      yield* ref.waitUntil(() => down.isFull(ref));
    });

    yield* ref.stage("tap_opens", (ref) sync* {
      ref.plan(const Duration(seconds: 14));
      ref.say(
        "And here's the trick. If you keep that queue full, Starlink opens the tap. Within about 400 milliseconds, it's 3.4 times as wide.",
      );

      // The rate steps forward as the tap opens, so its digits rolling up
      // are what the eye follows; once it has landed it steps back and the
      // note says how far and how fast, in reading order.
      glide(bandwidthDownAllocation, 340, seconds: _ramp);
      glide(bandwidthDownReceived, 340, seconds: _ramp);
      yield* ref(
        [
          _focusWhileChanging(
            bandwidthDownTap,
            _ramp,
            "open_tap",
            Sounds.openDownload,
          ),
          [
            bandwidthDownTap.noted.set(1),
            Beat(
              "rate_change",
              1.seconds,
              bandwidthDownTap.noteReveal.play,
              marks: const {"lands": .3},
              sounds: [Sounds.mark.at("lands")],
            ),
          ].all().delayed((_ramp * 1000 + 300).round().ms),
        ].all(),
      );
    });

    yield* ref.stage("uplink", (ref) sync* {
      ref.plan(const Duration(seconds: 10));
      ref.say(
        "The uplink does the same thing. It climbs from about 30 megabits per second to about 60.",
      );

      yield* ref.beat(
        "show_uplink",
        1200.ms,
        (time) => [
          bandwidthDownTap.noted(0, time * (4 / 12)),
          stagePairOfTwo(time * .75),
          up.fadeIn(duration: time * .75),
          uploadLabel.fadeIn(duration: time * .75),
          uploadTap
              .shown(1, time * (7 / 12), curve: Curves.easeInOut)
              .delayed(time * (5 / 12)),
          uploadTap
              .label(1, time * (5 / 12), curve: Curves.easeOut)
              .delayed(time * (7 / 12)),
        ].all(),
        marks: const {"fastest": .375},
        sounds: [Sounds.whoosh.at("fastest")],
      );
      glide(bandwidthUpReceived, 30);
      ref.set(up.traffic, _hardUp);
      yield up.cueJoins(ref, times: up.stage.capacity);
      yield* ref.waitUntil(() => up.isFull(ref));
      glide(bandwidthUpAllocation, 60, seconds: _ramp);
      glide(bandwidthUpReceived, 60, seconds: _ramp);
      yield* ref(
        _focusWhileChanging(
          uploadTap,
          _ramp,
          "open_upload_tap",
          Sounds.openUpload,
        ),
      );
    });

    yield* ref.stage("tap_closes", (ref) sync* {
      ref.plan(const Duration(seconds: 14));
      ref.say(
        "And as soon as you stop sending, the tap closes again, within about 200 milliseconds. So that's our climb: it's the tap opening up.",
      );

      // Both queues drain at the rate they have; once a queue is empty, its
      // receiver sees nothing and its allocation falls back: the upload one
      // after holding a moment, the download one straight away.
      ref
        ..set(down.traffic, _stopped)
        ..set(up.traffic, _stopped);
      yield down.cueSends(ref);
      // Each rate steps forward again as its tap turns and closes.
      yield* ref.waitUntil(() => up.isEmpty(ref));
      glide(bandwidthUpReceived, 0, seconds: 0.4);
      glide(
        bandwidthUpAllocation,
        30,
        at: now() + _upHold,
        seconds: _decay,
        curve: Curves.linear,
      );
      yield SequencePerformerFactory(
        performers: ref(
          _focusWhileChanging(
            uploadTap,
            _decay,
            "close_upload_tap",
            Sounds.closeUpload,
          ).delayed((_upHold * 1000).round().ms),
        ),
      );
      yield* ref.waitUntil(() => down.isEmpty(ref));
      glide(bandwidthDownReceived, 0, seconds: 0.4);
      glide(
        bandwidthDownAllocation,
        100,
        seconds: _decay,
        curve: Curves.linear,
      );
      yield SequencePerformerFactory(
        performers: ref(
          _focusWhileChanging(
            bandwidthDownTap,
            _decay,
            "close_tap",
            Sounds.closeDownload,
          ),
        ),
      );
      // Marker 1 of the one second chart is the climb this scene explains; it
      // ticks off once the upload tap has closed again.
      yield* ref.waitFor(((_upHold + _decay) * 1000).round().ms);
      yield* ref.beat(
        "check_climb",
        600.ms,
        (time) => cornerChartChecks[0](1, time, curve: Curves.easeInOutSine),
        marks: const {"ticked": .5},
        sounds: [Sounds.check.at("ticked")],
      );
    });
  }
}

class _RateChart extends ConsumerWidget {
  const _RateChart();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final slide = context.slide;
    final time = ref.watch(bandwidthTime);
    final down = ref.watch(bandwidthDownReceived);
    final up = ref.watch(bandwidthUpReceived);
    String mbps(RateTrack track) => "${track.valueAt(time).round()} Mbps";
    return RateChart(
      now: time,
      margin: _margin,
      lines: [
        RateLine(
          down,
          slide.shape(0),
          "download ${mbps(down)}",
          drawn: ref.watch(_drawn),
        ),
        RateLine(
          up,
          slide.shape(4),
          "upload ${mbps(up)}",
          // The line comes in with the upload queue's name.
          opacity: ref.watch(uploadLabel.presence),
        ),
      ],
    );
  }
}
