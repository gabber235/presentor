import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart" show Curves;
import "package:presentor/presentor.dart";
import "package:starlink/queue/corner_chart.dart";
import "package:starlink/queue/question_chips.dart";
import "package:starlink/queue/queue_actor.dart";
import "package:starlink/queue/reconfig_cast.dart";
import "package:starlink/queue/reconfiguration.dart";
import "package:starlink/queue/sky_cast.dart";
import "package:starlink/queue/sky_stage.dart";
import "package:starlink/sky/packet_path.dart";
import "package:starlink/slides/head_drop_slide.dart";
import "package:starlink/slides/reconfiguration_slide.dart";

const _deck = <Slide>[HeadDropSlide(), ReconfigurationSlide(), _Waits()];

Presentor _present(PresentationPosition start) {
  final presentor = Presentor(signals: Signals(), slides: _deck, start: start);
  addTearDown(presentor.dispose);
  return presentor..tick(Duration.zero);
}

/// Scene 10 as it starts to play on the stage scene 9 leaves.
Presentor _scene() {
  final presentor = _present(const PresentationPosition(0, 7))..nextStage();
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

final _queue = reconfigQueue;

extension on Presentor {
  /// Plays on to presentation time [time] in 10 ms frames.
  void playTo(Duration time) {
    while (elapsed < time) {
      final next = elapsed + 10.ms;
      tick(next < time ? next : time);
    }
  }

  /// Clicks through the first [clicks] steps, one every fifteen seconds.
  void clickThrough(int clicks) {
    for (var click = 1; click <= clicks; click++) {
      playTo(Duration(seconds: click * 15));
      nextStage();
    }
  }

  double read(Signal<double> signal) => signals.read(signal);

  double get clock => read(reconfigTime);
  double get tap => read(reconfigTap.rate);

  bool onStage(Actor actor) => signals.read(Cast.onStage).contains(actor);

  /// Who is on stage and where, what the queue gets and where the clock
  /// goes, without the packets on the rail.
  Map<String, Object?> get stage => {
    "cast": [
      for (final actor in signals.read(Cast.onStage).actors)
        if (actor is! SlidePage) actor.name,
    ],
    "card": signals.read(skyCard.place),
    "satellite": signals.read(satellite.place),
    "label": signals.read(cardLabel.place),
    "queue": signals.read(_queue.place),
    "traffic": signals.read(_queue.traffic),
    "tap": tap,
    "clock place": signals.read(reconfigClock.place),
    "chart place": signals.read(reconfigChart.place),
    "studies place": signals.read(reconfigStudies.place),
    "course": signals.read(reconfigCourse),
    "clock": clock,
    "answered": read(questionAnswered),
  };
}

void main() {
  group("a reconfigured link", () {
    const link = reconfiguredLink;
    final received = link.received(0, 30);
    final allocation = link.allocation(0, 30);

    test("reconfigures at seconds 12, 27, 42 and 57", () {
      for (var interval = -4; interval < 8; interval++) {
        final tick = ReconfiguredLink.tickOf(interval);
        expect(reconfigurations, contains((tick % 60).round()));
        expect(ReconfiguredLink.intervalAt(tick), interval);
      }
    });

    test("starts to lose rate 100 ms before the tick", () {
      expect(received.valueAt(11.89), link.levelOf(-1));
      expect(received.valueAt(11.95), lessThan(link.levelOf(-1)));
    });

    test("receives nothing during the 50 ms break", () {
      for (final at in [12.0, 12.02, 12.049]) {
        expect(received.valueAt(at), closeTo(0, 0.5));
        expect(link.isBroken(at), isTrue);
        expect(ReconfiguredLink.downAt(at), 1);
      }
      expect(link.isBroken(12.06), isFalse);
      expect(link.isBroken(11.99), isFalse);
      expect(ReconfiguredLink.downAt(11.98), 0);
      expect(ReconfiguredLink.downAt(12.09), 0);
    });

    test("snaps the tap back to narrow and earns it back in 600 ms", () {
      expect(allocation.valueAt(11.99), link.levelOf(-1));
      expect(allocation.valueAt(12.05), closeTo(100, 0.01));
      expect(received.valueAt(12.3), inExclusiveRange(100, link.levelOf(0)));
      expect(received.valueAt(12.6), closeTo(link.levelOf(0), 0.01));
      expect(allocation.valueAt(12.6), closeTo(link.levelOf(0), 0.01));
    });

    test("settles about 25% away from the level before", () {
      expect(1 - link.levelOf(0) / link.levelOf(-1), closeTo(0.25, 0.01));
      for (var interval = 0; interval < 8; interval++) {
        final shift = (link.levelOf(interval) - link.levelOf(interval - 1))
            .abs();
        expect(shift / 340, inInclusiveRange(0.1, 0.3));
      }
    });

    test("matches a reconfiguration that keeps its satellite", () {
      final same = sameSatelliteLink.received(10, 14);
      for (var at = 10.0; at < 14; at += 0.01) {
        expect(
          (same.valueAt(at) - link.received(10, 14).valueAt(at)).abs(),
          lessThan(10),
        );
      }
    });

    test("draws the same rate from any window that covers a moment", () {
      for (final at in [11.95, 12.03, 12.2, 27.1, 43.0]) {
        expect(
          link.received(at - 1, at).valueAt(at),
          closeTo(link.received(0, 60).valueAt(at), 1e-9),
        );
      }
    });
  });

  test("opens on scene 9's last picture: its numbered queue on the lowered "
      "stage", () {
    final presentor = _scene();
    expect(presentor.onStage(headDropDownQueue), isTrue);
    expect(
      presentor.signals.read(skyCard.place),
      Place.rect(SkyStage.card.shift(stageLowered(1))),
    );
    expect(presentor.onStage(_queue), isFalse);
    expect(presentor.onStage(reconfigClock), isFalse);
    expect(presentor.clock, reconfigSweepFrom);
    expect(presentor.read(cornerChartChecks[2]), 1);
  });

  test("the first step pulls back to the chart of the earlier studies", () {
    final presentor = _scene()..playTo(10.seconds);
    for (final gone in [satellite, skyCard, cardLabel, headDropDownQueue]) {
      expect(presentor.onStage(gone), isFalse, reason: "$gone leaves");
    }
    expect(presentor.onStage(reconfigStudies), isTrue);
    expect(presentor.read(reconfigDips), 1);
    expect(presentor.read(reconfigDipsPulse), 0);
  });

  test("the second step raises the planet, which turns and flashes its "
      "links again and again", () {
    final presentor = _scene()..clickThrough(1);
    presentor.playTo(18.seconds);
    expect(presentor.onStage(reconfigPlanet), isTrue);
    var flashes = 0;
    var lit = false;
    while (presentor.elapsed < 29.seconds) {
      presentor.playTo(presentor.elapsed + 50.ms);
      final now = planetFlash(presentor.read(reconfigPlanetTime)) > 0.8;
      if (now && !lit) flashes++;
      lit = now;
    }
    expect(flashes, greaterThanOrEqualTo(3));
  });

  test("the third step sweeps the clock one minute, to just before the "
      "tick", () {
    final presentor = _scene()..clickThrough(2);
    expect(presentor.clock, reconfigSweepFrom);
    var last = presentor.clock;
    while (presentor.elapsed < 44.seconds) {
      presentor.playTo(presentor.elapsed + 50.ms);
      expect(presentor.clock, greaterThanOrEqualTo(last));
      last = presentor.clock;
    }
    expect(presentor.clock, 8);
    expect(presentor.onStage(reconfigPlanet), isFalse);
    expect(presentor.onStage(reconfigClock), isTrue);
    expect(presentor.read(reconfigPlanetTime.speed), 0);
  });

  test("the fourth step comes back to the full queue behind scene 7's wide "
      "tap and stops in the break", () {
    final presentor = _scene()..clickThrough(3);
    expect(presentor.signals.read(_queue.stage.queue).isFull, isTrue);
    expect(presentor.tap, reconfiguredLink.levelOf(-1));
    var last = presentor.clock;
    while (presentor.elapsed < 59.seconds) {
      presentor.playTo(presentor.elapsed + 50.ms);
      final step = presentor.clock - last;
      expect(step, inInclusiveRange(0, 0.15));
      last = presentor.clock;
    }
    for (final actor in [satellite, skyCard, _queue, reconfigChart]) {
      expect(presentor.onStage(actor), isTrue, reason: "$actor is back");
    }
    expect(presentor.onStage(reconfigStudies), isFalse);
    expect(
      presentor.signals.read(reconfigClock.place),
      const Place.rect(ReconfigAt.clock),
    );
    expect(presentor.read(reconfigBreakNote), 1);
    expect(presentor.clock, 12.04);
    expect(reconfiguredLink.isBroken(presentor.clock), isTrue);
    expect(presentor.read(reconfigTap.down), 1);
    expect(presentor.tap, closeTo(100, 1));
  });

  test("the chart of the earlier studies has faded out before the clock "
      "moves down beside the new chart", () {
    final presentor = _scene()..clickThrough(3);
    final from = presentor.signals.read(reconfigClock.place);
    while (presentor.signals.read(reconfigClock.place) == from) {
      presentor.playTo(presentor.elapsed + 10.ms);
    }
    expect(presentor.onStage(reconfigStudies), isFalse);
  });

  test("the names of the earlier studies' lines move to the lines' start "
      "once the chart makes room for the planet", () {
    final presentor = _scene()
      ..clickThrough(2)
      ..playTo(44.seconds);
    expect(presentor.read(reconfigNamesLeft), 1);
  });

  test("the queue sends nothing while the connection is broken", () {
    final presentor = _scene()
      ..clickThrough(3)
      ..playTo(59.seconds);
    final sent = presentor.signals.read(_queue.stage.queue).sent;
    presentor.playTo(64.seconds);
    expect(presentor.signals.read(_queue.stage.queue).sent, sent);
    expect(presentor.signals.read(_queue.stage.queue).isFull, isTrue);
  });

  test("the fifth step climbs to the new level, about 25 percent lower", () {
    final presentor = _scene()..clickThrough(4);
    var last = presentor.clock;
    while (presentor.elapsed < 74.seconds) {
      presentor.playTo(presentor.elapsed + 50.ms);
      expect(presentor.clock - last, inInclusiveRange(0, 0.05));
      last = presentor.clock;
    }
    expect(presentor.clock, 13);
    expect(presentor.tap, closeTo(reconfiguredLink.levelOf(0), 0.5));
    expect(presentor.read(reconfigBracket), 1);
    expect(presentor.read(reconfigBreakNote), 0);
  });

  test("the sixth step draws the line of a satellite kept", () {
    final presentor = _scene()
      ..clickThrough(5)
      ..playTo(89.seconds);
    expect(presentor.read(reconfigBracket), 0);
    expect(presentor.read(reconfigRelabel), 1);
    expect(presentor.read(reconfigSame), 1);
  });

  test("the last step zooms out to a minute, ticks the first question and "
      "comes to rest with the queue full", () {
    final presentor = _scene()..clickThrough(6);
    final start = presentor.clock;
    presentor.playTo(108.seconds);
    expect(presentor.read(reconfigZoom), 1);
    expect(presentor.read(questionAnswered), 1);
    expect(presentor.clock - start, greaterThan(15));
    final rest = presentor.clock;
    expect(reconfiguredLink.isBroken(rest), isFalse);
    expect(presentor.tap, closeTo(reconfiguredLink.settledAt(rest), 1));
    presentor.playTo(115.seconds);
    expect(presentor.clock, rest);
    expect(presentor.signals.read(_queue.traffic), const Resting());
    expect(presentor.signals.read(_queue.stage.queue).isFull, isTrue);
    for (final transmission in _queue.stage.transmissions) {
      final progress = presentor.read(transmission.progress);
      expect(progress <= 0 || progress >= 1, isTrue);
    }
  });

  test("going back from any step and playing on lands where the step "
      "starts", () {
    final presentor = _scene()..clickThrough(6);
    var time = 105.seconds;
    for (var stage = 6; stage > 0; stage--) {
      presentor
        ..playTo(time)
        ..previousStage();
      time += 2345.ms;
    }
    presentor.playTo(time + 6.seconds);
    expect(presentor.position.value, const PresentationPosition(1));
    expect(presentor.onStage(reconfigStudies), isTrue);
    expect(presentor.onStage(_queue), isFalse);
    expect(presentor.onStage(reconfigClock), isFalse);
    expect(presentor.read(reconfigDips), 1);
    expect(presentor.read(reconfigZoom), 0);
    expect(presentor.clock, reconfigSweepFrom);
  });

  test("jumping to any step shows what playing to it shows", () {
    final played = _scene();
    for (var step = 0; step < 7; step++) {
      if (step > 0) played.nextStage();
      final start = played.elapsed;
      played.playTo(start + 14.seconds);
      final jumped = _present(PresentationPosition(1, step))
        ..playTo(14.seconds);
      expect(jumped.stage, played.stage, reason: "step ${step + 1}");
    }
  });

  test("going back to scene 9 shows that scene as it ended", () {
    final before = _present(const PresentationPosition(0, 7))
      ..playTo(1.seconds);
    final presentor = _scene()
      ..clickThrough(4)
      ..playTo(65.seconds)
      ..previousSlide()
      ..playTo(66.seconds);

    expect(presentor.position.value, const PresentationPosition(0, 7));
    expect(presentor.stage, before.stage);
    expect(presentor.onStage(headDropDownQueue), isTrue);
    expect(presentor.onStage(_queue), isFalse);
    expect(presentor.onStage(reconfigClock), isFalse);
  });

  test("its queue, clock and chart stay on stage in the next scene with "
      "what the scene left them, and play what they are given there", () {
    final presentor = _scene()
      ..clickThrough(6)
      ..playTo(115.seconds)
      ..nextStage();
    expect(presentor.position.value.slide, 2);
    presentor.playTo(117.seconds);

    for (final actor in [_queue, reconfigClock, reconfigChart]) {
      expect(presentor.onStage(actor), isTrue, reason: "$actor stays");
    }
    expect(presentor.signals.read(_queue.traffic), const Resting());
    expect(presentor.read(reconfigTime.speed), 0);

    final sent = presentor.signals.read(_queue.stage.queue).sent;
    final clock = presentor.clock;
    presentor.signals
      ..set(_queue.traffic, const Flooding(tempo: 1.25, pressure: 0))
      ..set(
        reconfigCourse,
        Gliding(clock + 8, 8.seconds, curve: Curves.linear),
      );
    presentor.playTo(126.seconds);
    expect(presentor.signals.read(_queue.stage.queue).sent, greaterThan(sent));
    expect(presentor.clock, clock + 8);
    expect(
      presentor.tap,
      closeTo(
        reconfiguredLink
            .allocation(presentor.clock - 1, presentor.clock)
            .valueAt(presentor.clock),
        1e-9,
      ),
      reason: "The chart keeps the tap on the link's allocation",
    );
  });

  test("a presenter who clicks on every half second reaches the next "
      "scene", () {
    final presentor = _scene();
    for (var click = 0; click < 30; click++) {
      if (presentor.position.value.slide == 2) break;
      presentor
        ..nextStage()
        ..playTo(presentor.elapsed + 480.ms);
    }
    expect(presentor.position.value.slide, 2);
    presentor.playTo(presentor.elapsed + 5.seconds);
    expect(presentor.signals.read(_queue.stage.queue).isFull, isTrue);
  });
}
