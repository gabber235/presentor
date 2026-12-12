import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:starlink/queue/aqm_charts.dart";
import "package:starlink/queue/corner_chart.dart";
import "package:starlink/queue/far_queues.dart";
import "package:starlink/queue/queue_actor.dart";
import "package:starlink/queue/reconfig_cast.dart";
import "package:starlink/queue/sky_cast.dart";
import "package:starlink/queue/sky_stage.dart";
import "package:starlink/slides/aqm_slide.dart";
import "package:starlink/slides/bandwidth_slide.dart";
import "package:starlink/slides/full_speed_slide.dart";
import "package:starlink/slides/head_drop_slide.dart";
import "package:starlink/slides/reconfiguration_slide.dart";

const _deck = <Slide>[
  FullSpeedSlide(),
  BandwidthSlide(),
  AqmSlide(),
  HeadDropSlide(),
  ReconfigurationSlide(),
];

/// Every actor scenes 6 to 10 bring on stage besides their pages.
final _stageActors = <Actor>[
  sky,
  satellite,
  skyCard,
  cardLabel,
  uploadLabel,
  cornerChart,
  questionRow,
  fullSpeedReplay,
  fullSpeedChart,
  bandwidthDownQueue,
  nearUpQueue,
  bandwidthRateChart,
  farUpQueue,
  farDownQueue,
  aqmQueueChart,
  aqmDropChart,
  aqmLabel,
  aqmUpRate,
  aqmDownRate,
  headDropDownQueue,
  headDropBurstQueue,
  headDropBurstRow,
  headDropUpQueue,
  headDropUpName,
  headDropUpSize,
  headDropEighth,
  headDropLanes,
  reconfigStudies,
  reconfigPlanet,
  reconfigClock,
  reconfigChart,
  reconfigQueue,
];

Presentor _present({PresentationPosition start = PresentationPosition.start}) {
  final presentor = Presentor(signals: Signals(), slides: _deck, start: start);
  addTearDown(presentor.dispose);
  return presentor..tick(Duration.zero);
}

extension on Presentor {
  /// Plays on for [time] in 10 ms frames.
  void play(Duration time) {
    final until = elapsed + time;
    while (elapsed < until) {
      tick(elapsed + 10.ms);
    }
  }

  /// Clicks on, with twenty seconds at every step, until [slide] starts.
  void playUntil(int slide) {
    while (position.value.slide < slide) {
      play(20.seconds);
      nextStage();
    }
  }

  /// The names of the stage actors that are on stage.
  Set<String> get onStage {
    final cast = signals.read(Cast.onStage);
    return {
      for (final actor in _stageActors)
        if (cast.contains(actor)) actor.name,
    };
  }

  /// Where the stage stands and what traffic its queues get, without the
  /// packets on their rails, which show how long a talk let the traffic
  /// play.
  Map<String, Object?> get stage => {
    "on stage": onStage,
    "card": signals.read(skyCard.place),
    "satellite": signals.read(satellite.place),
    "wired": signals.read(satellite.wired),
    "label": signals.read(cardLabel.place),
    "down queue": signals.read(bandwidthDownQueue.place),
    "up queue": signals.read(nearUpQueue.place),
    "down traffic": signals.read(bandwidthDownQueue.traffic),
    "up traffic": signals.read(nearUpQueue.traffic),
    "down tap": signals.read(bandwidthDownTap.rate),
    "up tap": signals.read(uploadTap.rate),
    "far up queue": signals.read(farUpQueue.place),
    "far down queue": signals.read(farDownQueue.place),
    "far up traffic": signals.read(farUpQueue.traffic),
    "far down traffic": signals.read(farDownQueue.traffic),
    "upload label": signals.read(uploadLabel.place),
    "queue chart": signals.read(aqmQueueChart.place),
    "drop chart": signals.read(aqmDropChart.place),
  };
}

void main() {
  test("jumping to scene 7 shows the stage that playing to it shows", () {
    final played = _present()
      ..playUntil(1)
      ..play(6.seconds);
    final jumped = _present(start: const PresentationPosition(1))
      ..play(6.seconds);

    expect(jumped.stage, played.stage);
    expect(jumped.stage, {
      "on stage": {
        sky.name,
        satellite.name,
        skyCard.name,
        cardLabel.name,
        cornerChart.name,
        questionRow.name,
        bandwidthDownQueue.name,
        bandwidthRateChart.name,
      },
      "card": const Place.rect(SkyZoom.pairCard),
      "satellite": SkyZoom.pairSatellite,
      "wired": 0.0,
      "label": played.signals.read(cardLabel.place),
      "down queue": SkyZoom.pairQueue.on(SkyZoom.pairCard),
      "up queue": SkyZoom.pairLower.on(SkyZoom.pairCard),
      "down traffic": const Trickling(tempo: 1.25),
      "up traffic": const Resting(),
      "down tap": 100.0,
      "up tap": 30.0,
      "far up queue": SkyZoom.pairLower.showing(8).on(SkyZoom.pairCard),
      "far down queue": FarPlaces.down.on(SkyStage.card),
      "far up traffic": const Resting(),
      "far down traffic": const Resting(),
      "upload label": played.signals.read(uploadLabel.place),
      "queue chart": Place.rect(aqmChartsAt(1)),
      "drop chart": Place.rect(aqmDropChartAt(0)),
    });
    for (final presentor in [played, jumped]) {
      expect(
        presentor.signals.read(bandwidthDownlink.queue).packets.length,
        lessThanOrEqualTo(1),
        reason: "A trickle never lets a packet wait behind another",
      );
      expect(presentor.signals.read(nearUplink.queue).packets, isEmpty);
    }
  });

  test("a queue that floods when scene 7 is left mid step drains in scene 8 "
      "all the same", () {
    final presentor = _present(start: const PresentationPosition(1))
      ..play(8.seconds)
      ..nextStage()
      ..play(5.seconds);
    expect(
      presentor.signals.read(bandwidthDownlink.queue).packets,
      isNotEmpty,
      reason: "Setup: the hard sender fills the queue",
    );

    while (presentor.position.value.slide < 2) {
      presentor
        ..nextStage()
        ..play(10.ms);
    }
    presentor.play(2.seconds);

    expect(presentor.signals.read(bandwidthDownlink.queue).packets, isEmpty);
    expect(presentor.signals.read(nearUplink.queue).packets, isEmpty);
  });

  test("jumping to scene 8 shows the stage that playing to it shows: the "
      "long rail across the card under its own name, scene 7's queues and "
      "chart gone with every queue drained and their clock stopped", () {
    final played = _present(start: const PresentationPosition(1))
      ..playUntil(2)
      ..play(3.seconds);
    final jumped = _present(start: const PresentationPosition(2))
      ..play(3.seconds);

    expect(jumped.stage, played.stage);
    for (final presentor in [played, jumped]) {
      expect(presentor.onStage, {
        sky.name,
        satellite.name,
        skyCard.name,
        uploadLabel.name,
        cornerChart.name,
        questionRow.name,
        farUpQueue.name,
        aqmQueueChart.name,
      });
      expect(
        presentor.signals.read(skyCard.place),
        const Place.rect(SkyStage.card),
      );
      expect(
        presentor.signals.read(farUpQueue.place),
        FarPlaces.whole.on(SkyStage.card),
      );
      expect(
        presentor.signals.read(farUpQueue.traffic),
        const Growing(until: 40, tempo: 24),
      );
      expect(presentor.signals.read(bandwidthDownlink.queue).packets, isEmpty);
      expect(presentor.signals.read(nearUplink.queue).packets, isEmpty);
      expect(presentor.signals.read(bandwidthTime.speed), 0);
      expect(presentor.signals.read(skyClock.speed), 0);
    }
  });

  test("going back from scene 8 to scene 7 shows scene 7 as it ended, its "
      "queues and chart back on the zoomed in stage", () {
    final before = _present(start: const PresentationPosition(1));
    for (var click = 0; click < 4; click++) {
      before
        ..play(20.seconds)
        ..nextStage();
    }
    before.play(20.seconds);
    expect(before.position.value.slide, 1, reason: "Setup: its last step");
    final presentor = _present(start: const PresentationPosition(2))
      ..play(8.seconds)
      ..nextStage()
      ..play(4.seconds)
      ..previousSlide()
      ..play(8.seconds);

    expect(presentor.position.value.slide, 1);
    expect(presentor.stage, before.stage);
    expect(presentor.onStage, before.onStage);
    expect(presentor.signals.read(farUplink.queue).packets, isEmpty);
    expect(presentor.signals.read(aqmTime), 0);
  });

  test("jumping to scene 9 shows the stage that playing to it shows: zoomed "
      "in on the numbered download queue, scene 8's queues and charts gone "
      "and their clocks stopped", () {
    final played = _present(start: const PresentationPosition(2))
      ..playUntil(3)
      ..play(9.seconds);
    final jumped = _present(start: const PresentationPosition(3))
      ..play(2.seconds);

    expect(jumped.stage, played.stage);
    for (final presentor in [played, jumped]) {
      expect(presentor.onStage, {
        sky.name,
        satellite.name,
        skyCard.name,
        cardLabel.name,
        cornerChart.name,
        questionRow.name,
        headDropDownQueue.name,
      });
      expect(
        presentor.signals.read(skyCard.place),
        const Place.rect(SkyZoom.card),
      );
      expect(presentor.signals.read(satellite.place), SkyZoom.satellite);
      expect(
        presentor.signals.read(headDropDownQueue.traffic),
        isA<Overflowing>(),
      );
      expect(presentor.signals.read(farDownlink.queue).packets, isEmpty);
      for (final check in cornerChartChecks.take(2)) {
        expect(presentor.signals.read(check), 1);
      }
      expect(presentor.signals.read(aqmTime.speed), 0);
      expect(presentor.signals.read(bandwidthTime.speed), 0);
      expect(presentor.signals.read(skyClock.speed), 0);
      expect(presentor.signals.read(farUplink.stopwatch.speed), 0);
      expect(presentor.signals.read(farDownlink.stopwatch.speed), 0);
    }
  });

  test("going back from scene 9 to scene 8 shows scene 8 as it ended", () {
    final before = _present(start: const PresentationPosition(2, 6))
      ..play(1.seconds);
    final presentor = _present(start: const PresentationPosition(3, 4))
      ..play(3.seconds)
      ..previousSlide()
      ..play(1.seconds);

    expect(presentor.position.value, const PresentationPosition(2, 6));
    expect(presentor.stage, before.stage);
    expect(presentor.onStage, before.onStage);
    expect(presentor.signals.read(headDropQueue.queue).nextId, 1);
    expect(presentor.signals.read(headDropBurst.queue).nextId, 1);
  });

  test("a presenter who clicks on every half second through scenes 8 and 9 "
      "reaches scene 10: a packet cut off before its first dot left the head "
      "still clears the link", () {
    final presentor = _present(start: const PresentationPosition(2));

    for (var click = 0; click < 60; click++) {
      if (presentor.position.value.slide == 4) break;
      presentor
        ..nextStage()
        ..play(480.ms);
    }

    expect(presentor.position.value.slide, 4);
    expect([
      for (final transmission in farDownQueue.stage.transmissions)
        presentor.signals.read(transmission.progress),
    ], everyElement(1.0));
  });

  test("jumping to scene 10 shows the stage that playing to it shows: "
      "pulled back to the chart of the earlier studies, with scene 9's "
      "traffic named and no clock left running", () {
    final played = _present(start: const PresentationPosition(3, 7))
      ..playUntil(4)
      ..play(2.seconds);
    final jumped = _present(start: const PresentationPosition(4))
      ..play(2.seconds);

    expect(jumped.stage, played.stage);
    for (final presentor in [played, jumped]) {
      expect(presentor.onStage, {
        sky.name,
        cornerChart.name,
        questionRow.name,
        reconfigStudies.name,
      });
      for (final check in cornerChartChecks.take(3)) {
        expect(presentor.signals.read(check), 1);
      }
      expect(
        presentor.signals.read(headDropDownQueue.traffic),
        isA<Draining>(),
      );
      expect(presentor.signals.read(headDropQueue.queue).packets, isEmpty);
      expect(presentor.signals.read(headDropQueue.stopwatch.speed), 0);
      expect(presentor.signals.read(headDropLaneTime.speed), 0);
      expect(presentor.signals.read(aqmTime.speed), 0);
      expect(presentor.signals.read(skyClock.speed), 0);
    }
  });

  test("jumping to scene 10's reconfiguration shows the stage that playing "
      "to it shows: the stage at rest with its full download queue, the "
      "clock beside the chart", () {
    final played = _present(start: const PresentationPosition(3, 7))
      ..playUntil(4);
    for (var step = 0; step < 3; step++) {
      played
        ..play(15.seconds)
        ..nextStage();
    }
    played.play(14.seconds);
    final jumped = _present(start: const PresentationPosition(4, 3))
      ..play(14.seconds);

    expect(jumped.stage, played.stage);
    for (final presentor in [played, jumped]) {
      expect(presentor.onStage, {
        sky.name,
        satellite.name,
        skyCard.name,
        cardLabel.name,
        cornerChart.name,
        questionRow.name,
        reconfigClock.name,
        reconfigChart.name,
        reconfigQueue.name,
      });
      expect(
        presentor.signals.read(skyCard.place),
        const Place.rect(SkyStage.card),
      );
      expect(presentor.signals.read(reconfigDownlink.queue).isFull, isTrue);
      expect(presentor.signals.read(reconfigTime), 12.04);
    }
  });

  test("going back from scene 7 to scene 6 restores the small card and "
      "scene 6's own actors", () {
    final presentor = _present(start: const PresentationPosition(1))
      ..play(8.seconds)
      ..nextStage()
      ..play(4.seconds)
      ..previousSlide()
      ..play(1.seconds);

    expect(presentor.position.value.slide, 0);
    expect(
      presentor.signals.read(skyCard.place),
      const Place.rect(SkyStage.smallCard),
    );
    expect(presentor.signals.read(satellite.place), SkyStage.smallSatellite);
    expect(
      presentor.signals.read(fullSpeedChart.place),
      const Place.rect(cornerChartSlot),
    );
    expect(presentor.onStage, {
      sky.name,
      satellite.name,
      skyCard.name,
      cardLabel.name,
      questionRow.name,
      fullSpeedReplay.name,
      fullSpeedChart.name,
    });
    expect(
      presentor.signals.read(bandwidthDownQueue.traffic),
      const Resting(),
      reason: "Scene 7's traffic has not been named yet",
    );
    expect(presentor.signals.read(bandwidthDownlink.queue).packets, isEmpty);

    presentor
      ..nextStage()
      ..play(6.seconds);
    expect(presentor.position.value.slide, 1);
    expect(
      presentor.signals.read(skyCard.place),
      const Place.rect(SkyZoom.pairCard),
    );
    expect(
      presentor.signals.read(bandwidthDownQueue.place),
      SkyZoom.pairQueue.on(SkyZoom.pairCard),
    );
  });
}
