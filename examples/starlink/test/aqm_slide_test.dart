import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:starlink/queue/aqm_charts.dart";
import "package:starlink/queue/corner_chart.dart";
import "package:starlink/queue/far_queues.dart";
import "package:starlink/queue/queue_actor.dart";
import "package:starlink/queue/queue_director.dart";
import "package:starlink/queue/sky_cast.dart";
import "package:starlink/queue/sky_stage.dart";
import "package:starlink/slides/aqm_slide.dart";
import "package:starlink/sounds.dart";

Presentor _scene() =>
    Presentor(signals: Signals(), slides: [const AqmSlide()])
      ..tick(Duration.zero);

extension on Presentor {
  /// Plays on to presentation time [time] in 10 ms frames.
  void playTo(Duration time) {
    while (elapsed < time) {
      final next = elapsed + 10.ms;
      tick(next < time ? next : time);
    }
  }

  /// Clicks through the first [clicks] steps, one every [every].
  void clickThrough(
    int clicks, {
    Duration every = const Duration(seconds: 12),
  }) {
    for (var click = 1; click <= clicks; click++) {
      playTo(every * click);
      nextStage();
    }
  }

  double read(Signal<double> signal) => signals.read(signal);

  bool onStage(Actor actor) => signals.read(Cast.onStage).contains(actor);

  /// The uplink queue length the chart shows now, in packets.
  double get length => signals.read(aqmUpTrace).valueAt(read(aqmTime));

  /// Tiles resting on a rail: fully shown and not falling.
  int tiles(QueueStage stage) => stage.sprites
      .where(
        (sprite) =>
            signals.read(sprite.packet) != 0 &&
            signals.read(sprite.opacity) > 0.99 &&
            signals.read(sprite.grey) == 0,
      )
      .length;

  /// Tiles falling away grey, dropped by the queue management.
  int falling(QueueStage stage) => stage.sprites
      .where(
        (sprite) =>
            signals.read(sprite.opacity) > 0 && signals.read(sprite.grey) > 0,
      )
      .length;

  /// Samples [probe] every 100 ms for [seconds] from now on.
  List<T> sample<T>(int seconds, T Function() probe) {
    final start = elapsed;
    return [
      for (var frame = 0; frame < seconds * 10; frame++)
        (() {
          playTo(start + 100.ms * frame);
          return probe();
        })(),
    ];
  }
}

void main() {
  group("the uplink drop share", () {
    test("starts at nothing and never falls", () {
      expect(upDropShare(0), 0);
      for (var packets = 10.0; packets <= 500; packets += 10) {
        expect(
          upDropShare(packets),
          greaterThanOrEqualTo(upDropShare(packets - 10)),
        );
      }
    });

    test("ramps linearly to 250 packets, then stays flat near 63 %", () {
      expect(upDropShare(100), closeTo(0.252, 0.001));
      expect(upDropShare(200), closeTo(0.504, 0.001));
      expect(upDropShare(250), inInclusiveRange(0.58, 0.63));
      expect(upDropShare(300), closeTo(0.63, 0.001));
      expect(upDropShare(500), closeTo(0.63, 0.001));
    });

    test("bends smoothly at the knee", () {
      double slope(double at) => upDropShare(at + 0.5) - upDropShare(at - 0.5);
      expect(slope(200), closeTo(slope(150), 0.0001));
      expect(slope(300), closeTo(0, 0.0001));
    });
  });

  test("the downlink drops the odd packet while it fills and many only "
      "near full", () {
    for (var packets = 10.0; packets <= 1500; packets += 10) {
      expect(
        downDropShare(packets),
        greaterThanOrEqualTo(downDropShare(packets - 10)),
      );
    }
    expect(downDropShare(500), lessThan(0.1));
    expect(downDropShare(1500), closeTo(0.5, 0.001));
  });

  test("the long queue cues the steps it grows and shrinks by, not every "
      "packet", () {
    final cues = <String>[];
    final presentor = _scene()
      ..listen((event) {
        if (event case PresentationCue(:final cue, isReview: false)) {
          cues.add(cue.key);
        }
      })
      ..playTo(12.seconds);
    int cued(String beat) => cues.where((key) => key.endsWith(beat)).length;
    expect(
      cued("/step"),
      NotedSound.full,
      reason: "The queue should climb one note at a time until it is full",
    );
    cues.clear();
    presentor
      ..clickThrough(2)
      ..playTo(presentor.elapsed + 12.seconds);
    expect(
      cued("/fall"),
      inInclusiveRange(4, 6),
      reason: "The queue should sink a few notes, not sound every drop",
    );
  });

  test("the long rail comes on where the short upload rail stands, showing "
      "as much of itself, and the stage zooms out over the whole of it", () {
    final presentor = _scene();
    expect(presentor.onStage(farUpQueue), isFalse);
    presentor.playTo(500.ms);
    expect(presentor.onStage(farUpQueue), isTrue);
    expect(presentor.onStage(nearUpQueue), isFalse);
    expect(
      presentor.signals.read(farUpQueue.place),
      SkyZoom.pairLower.showing(8).on(SkyZoom.pairCard),
    );
    expect(presentor.read(cornerChartChecks[1]), 0);
    presentor.playTo(3.seconds);
    expect(
      presentor.signals.read(skyCard.place),
      const Place.rect(SkyStage.card),
    );
    expect(presentor.signals.read(satellite.place), SkyStage.satellite);
    expect(
      presentor.signals.read(farUpQueue.place),
      FarPlaces.whole.on(SkyStage.card),
    );
    expect(presentor.signals.read(uploadLabel.place), stageWideHeading);
    expect(
      presentor.signals.read(aqmQueueChart.place),
      Place.rect(aqmChartAt(0)),
    );
  });

  test("the view zooms in on the queue's front only once the drops are the "
      "point", () {
    final presentor = _scene()
      ..clickThrough(2)
      ..playTo(35.seconds);
    expect(
      presentor.signals.read(farUpQueue.place),
      FarPlaces.whole.on(SkyStage.card),
    );
    presentor
      ..nextStage()
      ..playTo(38.seconds);
    expect(
      presentor.signals.read(farUpQueue.place),
      FarPlaces.up.on(SkyStage.card),
    );
    expect(
      presentor.signals.read(aqmQueueChart.place),
      Place.rect(aqmChartAt(0)),
      reason: "The chart should keep its width: the drops show on the queue",
    );
    expect(
      presentor.read(aqmUpHill.presence),
      1,
      reason: "The drops should show as a hill on the uplink's rail",
    );
    expect(presentor.read(aqmChartZoom), 1);
  });

  test("pushing grows the queue to about 1,000 in about three seconds, and "
      "no further", () {
    // The line follows the tiles on the rail, which land from 2.3 s on.
    final presentor = _scene()..playTo(4500.ms);
    expect(presentor.length, inInclusiveRange(1, 990));
    presentor.playTo(10500.ms);
    expect(presentor.length, closeTo(1000, 1));
    expect(presentor.read(aqmThousand), 1);
    final time = presentor.read(aqmTime);
    presentor.playTo(13500.ms);
    // The clock stops with the queue, so the chart shows no flat pause.
    expect(presentor.read(aqmTime), time);
    expect(presentor.length, closeTo(1000, 1));
  });

  test("an early click lets the queue reach 1,000 before the ghost draws", () {
    final presentor = _scene()
      ..playTo(4000.ms)
      ..nextStage();
    while (presentor.read(aqmGhost) == 0 && presentor.elapsed < 13.seconds) {
      presentor.playTo(presentor.elapsed + 10.ms);
    }
    expect(
      presentor.read(aqmThousand),
      1,
      reason: "The peak must already be visible as the projection begins",
    );
    presentor.playTo(13500.ms);
    expect(presentor.length, closeTo(1000, 1));
    expect(presentor.signals.read(aqmGhostFrom).dy, closeTo(1000, 1));
    expect(presentor.read(aqmGhost), 1);
  });

  test("the ghost leaves from the peak and the hold stands still", () {
    final presentor = _scene()
      ..clickThrough(1)
      ..playTo(20.seconds);
    expect(presentor.read(aqmGhost), 1);
    expect(presentor.signals.read(aqmGhostFrom).dy, closeTo(1000, 1));
    final time = presentor.read(aqmTime);
    presentor.playTo(23.seconds);
    expect(presentor.read(aqmTime), time);
  });

  test("the queue falls under 500 and breathes there while packets drop", () {
    final presentor = _scene()
      ..clickThrough(2)
      ..playTo(34.seconds);
    expect(presentor.read(aqmHalf), 1);
    final lengths = presentor.sample(20, () => presentor.length);
    expect(lengths, everyElement(lessThanOrEqualTo(500)));
    expect(lengths.reduce((a, b) => a < b ? a : b), lessThanOrEqualTo(200));
    expect(lengths.reduce((a, b) => a > b ? a : b), greaterThanOrEqualTo(300));
    final drops = presentor.sample(10, () => presentor.falling(farUplink));
    expect(drops.where((count) => count > 0).length, greaterThan(5));
  });

  test("every later step opens fully and the queues keep playing", () {
    final presentor = _scene()
      ..clickThrough(3)
      ..playTo(46.seconds);
    expect(presentor.read(aqmUpCurve), 1);
    expect(presentor.read(aqmUpDot), 1);
    final time = presentor.read(aqmTime);
    presentor
      ..nextStage()
      ..playTo(56.seconds);
    expect(presentor.read(aqmLabel.presence), 1);
    expect(presentor.read(aqmTime), greaterThan(time + 9));
    presentor
      ..nextStage()
      ..playTo(70.seconds);
    expect(presentor.read(farDownQueue.presence), 1);
    expect(presentor.read(cardLabel.presence), 1);
    // The charts have turned to the downlink, the uplink faded back.
    expect(presentor.read(farUpQueue.presence), dimmedOpacity);
    expect(presentor.read(aqmUpGraphs), dimmedOpacity);
    expect(presentor.read(aqmToDownlink), 1);
    expect(presentor.read(aqmDownCurve), 1);
    expect(presentor.read(aqmDownDot), 1);
    expect(
      (presentor.signals.read(skyCard.place) as RectPlace).rect.height,
      SkyStage.card.height + SkyStage.second,
    );
    final down = presentor.sample(10, () => presentor.tiles(farDownlink));
    // The downlink runs far fuller than the uplink ever gets.
    expect(down, everyElement(greaterThanOrEqualTo(9)));
    expect(down.reduce((a, b) => a > b ? a : b), greaterThanOrEqualTo(13));
  });

  test("the last step opens both taps, the drops die down and marker 2 "
      "ticks", () {
    final presentor = _scene()
      ..clickThrough(6)
      ..playTo(80.seconds);
    expect(presentor.read(uploadTap.rate), 60);
    expect(presentor.read(farDownTap.rate), 340);
    expect(presentor.read(aqmUpRate.presence), 1);
    expect(presentor.read(aqmDownRate.presence), 1);
    expect(presentor.read(cornerChartChecks[1]), 1);
    expect(
      presentor.read(aqmDropping),
      lessThan(0.2),
      reason: "The hills should sink as the open taps end the drops",
    );
    presentor.playTo(82.seconds);
    final drops = presentor.sample(8, () {
      return presentor.falling(farUplink) + presentor.falling(farDownlink);
    });
    expect(drops, everyElement(0));
    final queued = presentor.sample(8, () => presentor.tiles(farDownlink));
    // The queues hold: the delay stays high while the drops stop.
    expect(queued, everyElement(greaterThanOrEqualTo(9)));
  });

  test("going back from any step and playing on keeps tiles and model in "
      "step", () {
    final presentor = _scene()..clickThrough(6);
    var time = 80.seconds;
    for (var stage = 6; stage > 0; stage--) {
      presentor
        ..playTo(time)
        ..previousStage();
      time += 2345.ms;
    }
    presentor.playTo(time + 9.seconds);
    expect(presentor.length, closeTo(1000, 1));
    expect(presentor.read(aqmGhost), 0);
    presentor
      ..nextStage()
      ..playTo(time + 25.seconds);
    expect(presentor.read(aqmGhost), 1);
  });

  test("its queues carry their traffic into the next scene", () {
    final presentor = Presentor(
      signals: Signals(),
      slides: const [AqmSlide(), _Waits()],
    )..tick(Duration.zero);
    addTearDown(presentor.dispose);
    presentor.clickThrough(7);
    expect(presentor.position.value.slide, 1);
    final sent = presentor.signals.read(farUplink.queue).sent;
    presentor.playTo(presentor.elapsed + 5.seconds);

    expect(presentor.signals.read(farUpQueue.traffic), const Steady(tempo: 3));
    expect(
      presentor.signals.read(farDownQueue.traffic),
      const Steady(tempo: 3),
    );
    expect(
      presentor.signals.read(farUplink.queue).sent,
      greaterThan(sent),
      reason: "The next scene names no traffic, the uplink should play on",
    );
  });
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
