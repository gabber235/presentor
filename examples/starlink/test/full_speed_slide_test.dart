import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:starlink/queue/corner_chart.dart";
import "package:starlink/queue/one_second.dart";
import "package:starlink/queue/question_chips.dart";
import "package:starlink/queue/sky_cast.dart";
import "package:starlink/slides/full_speed_slide.dart";

extension on Presentor {
  /// Plays on to presentation time [time] in 10 ms frames.
  void playTo(Duration time) {
    while (elapsed < time) {
      final next = elapsed + 10.ms;
      tick(next < time ? next : time);
    }
  }

  /// Plays on for [seconds].
  void playFor(num seconds) =>
      playTo(elapsed + Duration(milliseconds: (seconds * 1000).round()));

  double read(Signal<double> signal) => signals.read(signal);
}

Presentor _scene() =>
    Presentor(signals: Signals(), slides: const [FullSpeedSlide()])
      ..tick(Duration.zero);

void main() {
  group("the one second test", () {
    test("the received rate climbs from the baseline to the plateau", () {
      expect(receivedAt(0), closeTo(baselineRate, 1));
      expect(receivedAt(climbTime), closeTo(plateauRate, 1));
      for (var ms = 0.0; ms < oneSecond; ms += 10) {
        expect(receivedAt(ms + 10), greaterThanOrEqualTo(receivedAt(ms)));
        expect(receivedAt(ms), lessThan(sentRate));
      }
    });

    test("delay and loss shoot up, then loss falls while delay holds", () {
      expect(delayAt(spikeTime), greaterThan(delayAt(0) * 2));
      expect(delayAt(500), closeTo(delayAt(spikeTime), 0.01));
      final peak = lossAt(80);
      expect(peak, greaterThan(lossAt(500) * 1.8));
      expect(lossAt(0), 0);
    });

    test("at the end delay ramps in a straight line and loss stops", () {
      const start = oneSecond - endStretch;
      final steps = [for (var k = 0; k <= 4; k++) delayAt(start + k * 15)];
      for (var k = 1; k < steps.length; k++) {
        expect(steps[k] - steps[k - 1], closeTo(steps[1] - steps[0], 1e-9));
        expect(steps[k], greaterThan(steps[k - 1]));
      }
      expect(lossAt(oneSecond), 0);
    });

    test("the queue serves faster as the rate grows", () {
      final early = conveyorAt(100) - conveyorAt(0);
      final late = conveyorAt(900) - conveyorAt(800);
      expect(late / early, closeTo(plateauRate / receivedAt(50), 0.3));
    });
  });

  test("the first question settles in before the stage arrives", () {
    final presentor = _scene()..playFor(1);
    for (final drop in questionDrops) {
      expect(presentor.read(drop), 1, reason: "Scene 4's questions");
    }
    expect(presentor.read(questionLeave), 1);
    expect(presentor.read(questionLight), greaterThan(0));
    expect(presentor.read(fullSpeedArrive), 0);
    presentor.playFor(1.6);
    expect(presentor.read(questionDock), 1);
    expect(presentor.read(questionLight), 0);
    expect(presentor.read(fullSpeedArrive), inExclusiveRange(0, 1));
    expect(presentor.read(fullSpeedSent), 0);
    presentor.playFor(2.1);
    expect(presentor.read(fullSpeedArrive), 1);
  });

  test("the stage waits for scene 5's picture, however late that leaves", () {
    for (final wait in [Duration.zero, 1600.ms]) {
      final presentor = Presentor(
        signals: Signals(
          overrides: Overrides({
            StudioSetting.wait.on("FullSpeedSlide/full_speed/arrive"): wait,
          }),
        ),
        slides: const [FullSpeedSlide()],
      )..tick(Duration.zero);
      while (presentor.read(fullSpeedArrive) < 1) {
        presentor.playFor(0.01);
        final left = presentor.read(fullSpeedArrive);
        if (left < 0.3) {
          expect(
            presentor.read(satellite.presence),
            0,
            reason: "The router should wait until the old picture is out",
          );
        }
        if (left < 0.75) {
          expect(
            presentor.read(skyCard.presence),
            0,
            reason: "The card should wait until the box has turned into it",
          );
        }
      }
      presentor.playFor(0.05);
      expect(
        (presentor.read(satellite.presence), presentor.read(skyCard.presence)),
        (1, 1),
        reason: "The stage should be there once the picture has left",
      );
    }
  });

  test("the stage comes in on the router, which turns into the satellite "
      "only for Starlink's second", () {
    final presentor = _scene();
    for (final seconds in [0, 3, 6]) {
      presentor.playTo(Duration(seconds: seconds));
      expect(presentor.read(satellite.wired), 1, reason: "At ${seconds}s");
    }
    presentor
      ..nextStage()
      ..playFor(4);
    expect(presentor.read(satellite.wired), 1, reason: "The wired link");
    presentor
      ..nextStage()
      ..playFor(2);
    expect(presentor.read(satellite.wired), 0, reason: "Starlink's second");
  });

  test("every step opens fully", () {
    final presentor = _scene()..playFor(6);
    expect(presentor.read(fullSpeedSent), 1);
    presentor
      ..nextStage()
      ..playFor(2);
    expect(presentor.read(fullSpeedExpected), 1);
    expect(presentor.read(satellite.wired), 1, reason: "the router is up");
    presentor.playFor(2);
    expect(presentor.read(fullSpeedNormal), 1);
    presentor
      ..nextStage()
      ..playFor(6);
    expect(presentor.read(satellite.wired), 0, reason: "the satellite is back");
    expect(presentor.read(fullSpeedGhost), 0);
    expect(presentor.read(fullSpeedPlay), 450);
    expect(presentor.read(fullSpeedSpike), 0.25);
    expect(presentor.read(fullSpeedMarks[0]), 1);
    presentor
      ..nextStage()
      ..playFor(7);
    expect(presentor.read(fullSpeedPlay), 900);
    expect(presentor.read(fullSpeedSpike), 1);
    expect(presentor.read(fullSpeedMarks[1]), 1);
    presentor
      ..nextStage()
      ..playFor(6);
    expect(presentor.read(fullSpeedPlay), oneSecond);
    expect(presentor.read(fullSpeedMarks[2]), 1);
    presentor
      ..nextStage()
      ..playFor(3);
    expect(presentor.read(fullSpeedLabels), 0);
    expect(
      presentor.signals.read(fullSpeedChart.place),
      const Place.rect(cornerChartSlot),
      reason: "the chart has tucked into the corner",
    );
  });

  test("a click mid playback jumps to the pause, not past it", () {
    final presentor = _scene()
      ..playFor(6)
      ..nextStage()
      ..playFor(4)
      ..nextStage()
      ..playFor(1)
      ..nextStage()
      ..playFor(0.05);
    expect(presentor.read(fullSpeedPlay), 450);
  });

  test("the shimmer keeps running between clicks", () {
    final presentor = _scene()..playFor(6);
    final before = presentor.read(skyClock);
    presentor.playFor(5);
    expect(presentor.read(skyClock), greaterThan(before + 4));
  });

  test("going back from the spike step shows the climb paused again", () {
    final presentor = _scene()
      ..playFor(6)
      ..nextStage()
      ..playFor(4)
      ..nextStage()
      ..playFor(6)
      ..nextStage()
      ..playFor(3)
      ..previousStage()
      ..playFor(7);
    expect(presentor.read(fullSpeedPlay), 450);
    expect(presentor.read(fullSpeedSpike), 0.25);
    expect(presentor.read(fullSpeedMarks[1]), 0);
  });
}
