import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:starlink/queue/closing_cast.dart";
import "package:starlink/queue/question_chips.dart";
import "package:starlink/queue/queue_actor.dart";
import "package:starlink/queue/queue_state.dart";
import "package:starlink/queue/reconfig_cast.dart";
import "package:starlink/queue/reconfiguration.dart";
import "package:starlink/queue/shared_cast.dart";
import "package:starlink/queue/sky_cast.dart";
import "package:starlink/queue/tcp_cast.dart";
import "package:starlink/sky/flight.dart";
import "package:starlink/sky/tile_planet.dart";
import "package:starlink/starlink.dart";

/// Where scene 12 and scene 13 are in the deck; scene 13 is its last.
const _scene12 = 11;
const _scene13 = 12;

/// Scene 12's last step.
const _scene12End = PresentationPosition(_scene12, 9);

Presentor _present(PresentationPosition start) {
  final presentor = Presentor(
    signals: Signals(),
    slides: starlinkDeck.slides,
    start: start,
  );
  addTearDown(presentor.dispose);
  return presentor..tick(Duration.zero);
}

/// Scene 13 as it starts to play on the stage scene 12 leaves, once that
/// scene has come to rest.
Presentor _scene() {
  final presentor = _present(_scene12End)
    ..playTo(20.seconds)
    ..nextStage();
  expect(presentor.position.value, const PresentationPosition(_scene13));
  return presentor;
}

extension on Presentor {
  /// Plays on to presentation time [time] in 10 ms frames.
  void playTo(Duration time) {
    while (elapsed < time) {
      final next = elapsed + 10.ms;
      tick(next < time ? next : time);
    }
  }

  /// Plays on for [duration] from now.
  void playFor(Duration duration) => playTo(elapsed + duration);

  /// Clicks through the first [clicks] steps, giving each twenty seconds.
  void clickThrough(int clicks) {
    for (var click = 1; click <= clicks; click++) {
      playFor(20.seconds);
      nextStage();
    }
  }

  double read(Signal<double> signal) => signals.read(signal);

  bool onStage(Actor actor) => signals.read(Cast.onStage).contains(actor);

  QueueState get queue => signals.read(reconfigQueue.stage.queue);

  /// Who is on stage and where, what the queue gets and how the scene's
  /// parts look, without the packets on the rail and the running clocks.
  /// The constellation's links follow its own clock, which a jump finds
  /// further on, as the step's moves have come to rest.
  Map<String, Object?> get stage => {
    "cast": [
      for (final actor in signals.read(Cast.onStage).actors)
        if (actor is! SlidePage) actor.name,
    ],
    for (final actor in [
      skyCard,
      bbrSender,
      tcpLesson,
      reconfigClock,
      sharedPlane,
      closingCall,
      closingWorld,
      closingCredit,
    ]) ...{
      actor.name: signals.read(actor.place),
      "${actor.name} shown": read(actor.presence),
    },
    "constellation": signals.read(closingConstellation.place),
    "constellation shown": read(closingConstellation.presence),
    "satellite": signals.read(satellite.place),
    "label": signals.read(cardLabel.place),
    "queue": signals.read(reconfigQueue.place),
    "traffic": signals.read(reconfigQueue.traffic),
    "allotment": signals.read(reconfigAllotment),
    "feed": signals.read(sharedSeatFeed),
    // A glide's second follows the clock, which runs live while a step
    // waits, so only its kind is the same however long a step lasted.
    "course": switch (signals.read(reconfigCourse)) {
      Gliding() => "gliding",
      final course => course,
    },
    "owner": read(reconfigTap.owner),
    "streams shown": read(sharedSeatStreams.presence),
    "name": read(sharedPlaneName),
    "bob": read(sharedPlaneBob),
    "questions shown": read(questionRow.presence),
  };
}

void main() {
  group("the view", () {
    test("starts round the stage's plane, moved aside for the call", () {
      final (scale, rest) = closingView(0);
      expect(scale, SharedAt.planeScale);
      expect(rest, (closingPlaneAside as RectPlace).rect.center);
      expect(closingPlaneOut(0), closingPlaneAside);
    });

    test("ends as scene 2's", () {
      final (scale, rest) = closingView(1);
      expect(scale, 1);
      expect(rest, planeRest);
      expect(closingWorldAt(1), Offset.zero & skyCanvas);
      expect((closingPlaneOut(1) as RectPlace).rect.center, planeRest);
    });

    test("keeps the plane where the world has it all the way out", () {
      for (var out = 0.0; out <= 1; out += 0.125) {
        final world = closingWorldAt(out);
        final plane = (closingPlaneOut(out) as RectPlace).rect;
        final scale = world.width / skyCanvas.width;
        expect(
          (plane.center - world.topLeft) / scale,
          offsetMoreOrLessEquals(planeRest),
        );
        expect(sharedPlaneScaleIn(plane.size), closeTo(scale, 1e-9));
      }
    });
  });

  group("a lingering clock's pace", () {
    const lingering = Lingering();

    test("is slow from just before a tick until the tap is earned back", () {
      for (final at in [11.95, 12.06, 12.3, 12.55]) {
        expect(lingering.paceAt(at), closeTo(0.12, 1e-9), reason: "$at");
      }
    });

    test("crawls through the break, so it lasts well over a second", () {
      for (final at in [12.0, 12.02, 12.049]) {
        expect(lingering.paceAt(at), closeTo(0.03, 1e-9), reason: "$at");
      }
      expect(
        reconfigurationBreak / lingering.paceAt(12),
        inInclusiveRange(1.4, 2),
      );
    });

    test("is fast between reconfigurations and never stops", () {
      expect(lingering.paceAt(20), closeTo(4, 1e-9));
      for (var at = 0.0; at < 60; at += 0.01) {
        expect(lingering.paceAt(at), inInclusiveRange(0.03, 4));
      }
    });

    test("is the pace the dial runs the clock at", () {
      final presentor = _scene()
        ..clickThrough(1)
        ..playFor(8.seconds);
      expect(presentor.signals.read(reconfigCourse), lingering);
      for (var frame = 0; frame < 100; frame++) {
        presentor.playFor(50.ms);
        final at = presentor.read(reconfigTime);
        expect(
          presentor.read(reconfigTime.speed),
          closeTo(lingering.paceAt(at), 0.5),
          reason: "frame $frame",
        );
      }
    });
  });

  test("the call freezes through a reconfiguration and only then", () {
    expect(closingFrozen(12.02), 1);
    expect(closingFrozen(12.2), greaterThan(0.5));
    expect(closingFrozen(13.5), 0);
    expect(closingFrozen(20), 0);
  });

  test("it opens on scene 12's resting queue without a cut", () {
    final before = _present(_scene12End)..playTo(20.seconds);
    final queue = before.queue;
    final presentor = _scene()..tick(before.elapsed + 1.ms);
    expect(presentor.queue, queue);
    expect(presentor.onStage(bbrSender), isTrue);
    expect(
      (presentor.signals.read(skyCard.place) as RectPlace).rect,
      // A millisecond into the card's narrowing.
      rectMoreOrLessEquals(tcpCard, epsilon: 0.1),
    );
  });

  test("the first step brings the plane back under the raised card", () {
    final presentor = _scene()..playFor(14.seconds);
    expect(presentor.onStage(bbrSender), isFalse);
    expect(presentor.onStage(tcpLesson), isFalse);
    expect(presentor.onStage(questionRow), isFalse);
    expect(
      presentor.signals.read(skyCard.place),
      closingRaised.standings[1].place,
    );
    expect(presentor.signals.read(sharedPlane.place), closingPlaneAt);
    expect(presentor.read(sharedPlane.presence), 1);
    expect(presentor.read(sharedPlaneName), 1);
    expect(presentor.read(sharedSeatStreams.presence), 1);
    expect(presentor.read(reconfigTap.owner), 1);
    expect(presentor.queue.packets.length, greaterThanOrEqualTo(6));
    // The clock waits beside the card, stopped.
    final clock = presentor.read(reconfigTime);
    presentor.playFor(5.seconds);
    expect(presentor.read(reconfigTime), clock);
  });

  test("the seat streams and the queue keep flowing between clicks", () {
    final presentor = _scene()..playFor(10.seconds);
    final flow = presentor.read(sharedSeatFlow);
    final sent = presentor.queue.sent;
    presentor.playFor(50.seconds);
    expect(presentor.read(sharedSeatFlow) - flow, greaterThan(30));
    expect(presentor.queue.sent - sent, greaterThan(30));
    expect(presentor.queue.packets.length, greaterThanOrEqualTo(6));
  });

  test("at every tick the tap snaps shut and earns its bandwidth back", () {
    final presentor = _scene()..clickThrough(1);
    final start = presentor.elapsed;
    var ticks = 0;
    var narrowest = double.infinity;
    var interval = ReconfiguredLink.intervalAt(presentor.read(reconfigTime));
    for (var frame = 0; frame < 3000; frame++) {
      presentor.playTo(start + 20.ms * frame);
      final clock = presentor.read(reconfigTime);
      final rate = presentor.read(reconfigTap.rate);
      if (ReconfiguredLink.intervalAt(clock) != interval) {
        interval = ReconfiguredLink.intervalAt(clock);
        ticks++;
        narrowest = double.infinity;
      }
      if (rate < narrowest) narrowest = rate;
      final since = clock - ReconfiguredLink.tickOf(interval);
      if (ticks > 0 && since > 0.1 && since < 0.3) {
        expect(narrowest, lessThan(115), reason: "frame $frame");
      }
      if (ticks > 0 && since > 1.5) {
        expect(rate, greaterThan(230), reason: "frame $frame");
      }
    }
    // A minute of talk shows several reconfigurations.
    expect(ticks, greaterThanOrEqualTo(5));
    expect(presentor.read(closingCall.presence), 1);
  });

  test("the plane moves aside as the video call comes in", () {
    final presentor = _scene()
      ..clickThrough(1)
      ..playFor(2.seconds);
    expect(presentor.signals.read(sharedPlane.place), closingPlaneAside);
    expect(presentor.read(closingCall.presence), 1);
  });

  test("the call's drop out stays up long enough to read", () {
    final presentor = _scene()..clickThrough(1);
    final start = presentor.elapsed;
    var shown = Duration.zero;
    var longest = Duration.zero;
    for (var frame = 0; frame < 1500; frame++) {
      presentor.playTo(start + 20.ms * frame);
      if (closingFrozen(presentor.read(reconfigTime)) > 0.3) {
        shown += 20.ms;
        if (shown > longest) longest = shown;
      } else {
        shown = Duration.zero;
      }
    }
    expect(longest, greaterThanOrEqualTo(2.seconds));
  });

  test("the streams stall and the queue sends nothing while the connection "
      "breaks", () {
    final presentor = _scene()..clickThrough(1);
    while (!reconfiguredLink.isBroken(presentor.read(reconfigTime))) {
      presentor.tick(presentor.elapsed + 10.ms);
    }
    // The streams read how fast the link delivers every 50 ms.
    presentor.playFor(60.ms);
    final flow = presentor.read(sharedSeatFlow);
    final video = presentor.read(closingVideo);
    final sent = presentor.queue.sent;
    presentor.playFor(300.ms);
    expect(reconfiguredLink.isBroken(presentor.read(reconfigTime)), isTrue);
    expect(presentor.read(sharedSeatFlow) - flow, lessThan(0.01));
    expect(presentor.read(closingVideo) - video, lessThan(0.01));
    expect(presentor.queue.sent, sent);
  });

  test("the third step pulls back to scene 2's flight and the "
      "credit", () {
    final presentor = _scene()
      ..clickThrough(2)
      ..playFor(10.seconds);
    expect(
      presentor.signals.read(closingWorld.place),
      Place.rect(closingWorldAt(1)),
    );
    expect(presentor.signals.read(sharedPlane.place), closingPlaneOut(1));
    expect(presentor.read(closingWorld.presence), 1);
    expect(presentor.read(closingConstellation.presence), 1);
    expect(presentor.read(closingBeam), 1);
    expect(presentor.read(closingCredit.presence), 1);
    expect(presentor.onStage(sharedSeatStreams), isFalse);
    for (final actor in [satellite, skyCard, reconfigClock, closingCall]) {
      expect(presentor.onStage(actor), isFalse, reason: "$actor has gone");
    }
    final time = presentor.read(closingTime);
    presentor.playFor(60.seconds);
    expect(presentor.read(closingTime) - time, closeTo(60, 0.2));
  });

  test("a fourth step fades the whole picture to black", () {
    final presentor = _scene()
      ..clickThrough(2)
      ..playFor(10.seconds);
    expect(
      presentor.onStage(closingBlack),
      isFalse,
      reason: "the last picture should stay up until the next press",
    );
    presentor
      ..nextStage()
      ..playFor(750.ms);
    expect(
      presentor.read(closingBlack.presence),
      closeTo(.5, .05),
      reason: "the black should come in over the whole step",
    );
    presentor.playFor(1.seconds);
    expect(
      presentor.read(closingBlack.presence),
      1,
      reason: "nothing should be left to see",
    );
  });

  test("while the questions go on the plane relinks to another satellite", () {
    final presentor = _scene()
      ..clickThrough(2)
      ..playFor(6.seconds);
    final seen = <int>[];
    for (var second = 0; second < 74; second++) {
      presentor.playFor(1.seconds);
      final linked = presentor.signals.read(closingLinked);
      expect(linked, isNotNull);
      // The plane's packets always reach the ground station over laser
      // links from the satellite it links to.
      final landed = presentor.signals.read(closingLanded);
      expect(landed, isNotNull);
      expect(
        closingRouteAt(presentor.read(closingTime), linked!, landed!),
        isNotNull,
      );
      if (seen.isEmpty || seen.last != linked) seen.add(linked);
    }
    // A reconfiguration every six seconds, each to another satellite that
    // stays in view above the plane.
    expect(seen.length, inInclusiveRange(11, 14));
    for (var index = 1; index < seen.length; index++) {
      expect(seen[index], isNot(seen[index - 1]));
    }
    final linked = closingSatelliteAt(seen.last, presentor.read(closingTime));
    expect(linked.dx, inInclusiveRange(780, 1800));
    expect(linked.dy, lessThan(planeRest.dy));
  });

  test("going back shows the second step again", () {
    final presentor = _scene()
      ..clickThrough(2)
      ..playFor(6.seconds)
      ..previousStage()
      ..playFor(20.seconds);
    expect(presentor.onStage(closingWorld), isFalse);
    expect(presentor.onStage(closingCredit), isFalse);
    expect(presentor.signals.read(reconfigCourse), const Lingering());
    expect(presentor.read(closingCall.presence), 1);
    expect(presentor.read(sharedSeatStreams.presence), 1);
    expect(presentor.queue.packets.length, greaterThanOrEqualTo(5));
  });

  test("jumping to any step shows what playing to it shows", () {
    final played = _scene();
    final start = played.elapsed;
    for (var step = 0; step < 4; step++) {
      if (step > 0) played.nextStage();
      played.playFor(20.seconds);
      final jumped = _present(PresentationPosition(_scene13, step))
        ..playTo(20.seconds);
      expect(jumped.stage, played.stage, reason: "step ${step + 1}");
    }
    expect(played.elapsed - start, 80.seconds);
  });

  test("going back to scene 12 shows that scene as it ended", () {
    final before = _present(_scene12End)..playTo(20.seconds);
    final presentor = _scene()
      ..clickThrough(2)
      ..playFor(5.seconds)
      ..previousSlide()
      ..playFor(20.seconds);

    expect(presentor.position.value, _scene12End);
    expect(presentor.stage, before.stage);
    expect(presentor.onStage(sharedPlane), isFalse);
    expect(presentor.onStage(closingWorld), isFalse);
    expect(presentor.read(questionTcpAnswered), 1);
    expect(presentor.signals.read(reconfigQueue.traffic), const Resting());
  });

  test("a presenter who clicks on every half second reaches the credit", () {
    final presentor = _scene();
    for (var click = 0; click < 10; click++) {
      if (presentor.position.value == const PresentationPosition(_scene13, 2)) {
        break;
      }
      presentor
        ..nextStage()
        ..playFor(480.ms);
    }
    expect(presentor.position.value, const PresentationPosition(_scene13, 2));
    presentor.playFor(8.seconds);
    expect(presentor.read(closingCredit.presence), 1);
    expect(presentor.read(closingWorld.presence), 1);
    expect(presentor.onStage(skyCard), isFalse);
  });
}
