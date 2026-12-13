import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";
import "package:starlink/queue/question_chips.dart";
import "package:starlink/queue/queue_actor.dart";
import "package:starlink/queue/queue_state.dart";
import "package:starlink/queue/reconfig_cast.dart";
import "package:starlink/queue/reconfiguration.dart";
import "package:starlink/queue/shared_cast.dart";
import "package:starlink/queue/sky_cast.dart";
import "package:starlink/queue/tcp_cast.dart";
import "package:starlink/starlink.dart";

/// The talk up to scene 12, so the stage holds everything earlier scenes
/// left on it, and a scene after it.
final _deck = <Slide>[...starlinkDeck.slides.take(12), const _Waits()];

/// Where scene 11, scene 12 and the scene after it are in [_deck].
const _scene11 = 10;
const _scene12 = 11;
const _next = 12;

/// Scene 11's last step.
const _scene11End = PresentationPosition(_scene11, 6);

Presentor _present(PresentationPosition start) {
  final presentor = Presentor(signals: Signals(), slides: _deck, start: start);
  addTearDown(presentor.dispose);
  return presentor..tick(Duration.zero);
}

/// Scene 12 as it starts to play on the stage scene 11 leaves.
Presentor _scene() {
  final presentor = _present(_scene11End)..nextStage();
  expect(presentor.position.value, const PresentationPosition(_scene12));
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

  QueueState get queue => signals.read(_queue.stage.queue);

  /// How many packets the queue drops in the next [duration].
  int dropsFor(Duration duration) {
    final before = queue.dropped;
    playFor(duration);
    return queue.dropped - before;
  }

  /// The lowest and highest [signal] reads in the next [duration].
  (double, double) rangeFor(Signal<double> signal, Duration duration) {
    var low = double.infinity;
    var high = double.negativeInfinity;
    final until = elapsed + duration;
    while (elapsed < until) {
      tick(elapsed + 20.ms);
      final value = signals.read(signal);
      if (value < low) low = value;
      if (value > high) high = value;
    }
    return (low, high);
  }

  /// Who is on stage and where, what the queue gets and how the scene's
  /// parts look, without the packets on the rail.
  Map<String, Object?> get stage => {
    "cast": [
      for (final actor in signals.read(Cast.onStage).actors)
        if (actor is! SlidePage) actor.name,
    ],
    for (final actor in [
      skyCard,
      cubicSender,
      bbrSender,
      tcpTapGlow,
      tcpRailGlow,
      tcpLoop,
      tcpChart,
      tcpLesson,
      reconfigClock,
    ]) ...{
      actor.name: signals.read(actor.place),
      "${actor.name} shown": read(actor.presence),
    },
    "satellite": signals.read(satellite.place),
    "label": signals.read(cardLabel.place),
    "queue": signals.read(_queue.place),
    "traffic": signals.read(_queue.traffic),
    "colours": signals.read(_queue.colours),
    "allotment": signals.read(reconfigAllotment),
    // A glide's second follows the clock, which runs live while a step
    // waits, so only its kind is the same however long a step lasted.
    "course": switch (signals.read(reconfigCourse)) {
      Gliding() => "gliding",
      final course => course,
    },
    "owner": read(reconfigTap.owner),
    "loop drawn": read(tcpLoopDrawn),
    "draw": read(tcpDraw),
    "flags": read(tcpFlags),
    "question": read(questionTcp),
    "answered": read(questionTcpAnswered),
  };
}

void main() {
  test("the first step sends the plane off and brings in CUBIC, full", () {
    final presentor = _scene()..playFor(12.seconds);
    expect(presentor.onStage(sharedPlane), isFalse);
    expect(presentor.onStage(sharedSeatStreams), isFalse);
    expect(presentor.read(questionTcp), 1);
    expect(presentor.read(cubicSender.presence), 1);
    expect(presentor.read(reconfigTap.owner), 0);
    expect(presentor.signals.read(skyCard.place), tcpZoomed.standings[1].place);
    expect(presentor.queue.packets.length, greaterThanOrEqualTo(7));
    expect(
      presentor.queue.packets.last.flow,
      cubicFlow,
      reason: "CUBIC sends the packets once it has come in",
    );
    expect(presentor.read(reconfigTap.rate), closeTo(340, 1));
    final clock = presentor.read(reconfigTime);
    expect(presentor.dropsFor(6.seconds), 0);
    expect(presentor.read(reconfigTime), clock);
  });

  test("the move into TCP is quick: CUBIC is in within three seconds", () {
    final presentor = _scene()..playFor(3.seconds);
    expect(presentor.onStage(sharedPlane), isFalse);
    expect(presentor.read(questionTcp), 1);
    expect(presentor.read(cubicSender.presence), 1);
  });

  test("the second step points at the tap and the full rail", () {
    final presentor = _scene()
      ..clickThrough(1)
      ..playFor(6.seconds);
    expect(presentor.read(tcpTapGlow.presence), 1);
    expect(presentor.read(tcpRailGlow.presence), 1);
    final (low, high) = presentor.rangeFor(
      reconfigDownlink.railPressure,
      3.seconds,
    );
    expect(high, greaterThan(0.9), reason: "the full rail swells");
    expect(low, greaterThan(0.3));
    expect(presentor.read(reconfigTap.rate), closeTo(340, 1));
    expect(presentor.dropsFor(4.seconds), 0);
  });

  test("the third step drops packets while the dial stays up", () {
    final presentor = _scene()
      ..clickThrough(2)
      ..playFor(5.seconds);
    expect(presentor.onStage(tcpTapGlow), isFalse);
    expect(presentor.dropsFor(13.seconds), greaterThan(3));
    expect(presentor.read(cubicSender.dial), closeTo(cubicTop, 1e-9));
  });

  test("the fourth step drops once, snaps the dial down and holds", () {
    final presentor = _scene()
      ..clickThrough(3)
      ..playFor(6.seconds);
    expect(presentor.read(cubicSender.dial), closeTo(cubicLow, 1e-9));
    expect(presentor.read(cubicSender.flash), 0);
    expect(presentor.queue.packets.length, 7);
    expect(presentor.read(reconfigDownlink.railPressure), 0);
    expect(presentor.dropsFor(13.seconds), 0);
  });

  test("the fifth step empties the queue, then keeps going round", () {
    final presentor = _scene()
      ..clickThrough(4)
      ..playFor(10.seconds);
    expect(presentor.read(tcpLoopDrawn), 1);
    expect(presentor.signals.read(skyCard.place), tcpGrown.standings[1].place);
    final start = presentor.read(cubicSender.phase);
    final (low, high) = presentor.rangeFor(cubicSender.dial, 12.seconds);
    expect(low, closeTo(cubicLow, 0.01));
    expect(high, closeTo(cubicTop, 0.01));
    expect(presentor.read(cubicSender.phase), greaterThanOrEqualTo(start + 3));
    final (narrow, _) = presentor.rangeFor(reconfigTap.rate, 12.seconds);
    expect(narrow, closeTo(100, 1e-6), reason: "the empty queue's tap closes");
  });

  test("the sixth step brings the clock back, which resets the tap", () {
    final presentor = _scene()
      ..clickThrough(5)
      ..playFor(3.seconds);
    expect(presentor.read(reconfigClock.presence), 1);
    final clock = presentor.read(reconfigTime);
    final (low, high) = presentor.rangeFor(reconfigTap.rate, 17.seconds);
    expect(
      ReconfiguredLink.intervalAt(presentor.read(reconfigTime)),
      greaterThan(ReconfiguredLink.intervalAt(clock)),
    );
    expect(low, closeTo(100, 1e-6));
    expect(high, lessThan(340));
  });

  test("the seventh step hands the queue to BBR, steady through drops", () {
    final presentor = _scene()
      ..clickThrough(6)
      ..playFor(8.seconds);
    expect(presentor.read(bbrSender.presence), 1);
    expect(presentor.onStage(cubicSender), isFalse);
    expect(presentor.onStage(tcpLoop), isFalse);
    final (low, high) = presentor.rangeFor(bbrSender.dial, 4.seconds);
    expect(low, greaterThanOrEqualTo(0.8 - 1e-9));
    expect(high, lessThanOrEqualTo(0.9 + 1e-9));
    expect(high - low, greaterThan(0.05), reason: "BBR probes");
    expect(presentor.dropsFor(8.seconds), greaterThan(1));
    expect(presentor.queue.packets.length, greaterThanOrEqualTo(6));
  });

  test("the last steps draw the chart, its flags and the lesson", () {
    final presentor = _scene()
      ..clickThrough(7)
      ..playFor(10.seconds);
    expect(presentor.read(tcpChart.presence), 1);
    expect(presentor.read(tcpDraw), 1);
    // The clock and the queue have come to rest, the queue full.
    final clock = presentor.read(reconfigTime);
    expect(presentor.dropsFor(6.seconds), 0);
    expect(presentor.read(reconfigTime), clock);
    expect(presentor.queue.isFull, isTrue);
    expect(presentor.read(bbrSender.dial), closeTo(0.85, 1e-9));
    presentor
      ..nextStage()
      ..playFor(10.seconds);
    expect(presentor.read(tcpFlags), 1);
    presentor
      ..nextStage()
      ..playFor(10.seconds);
    expect(presentor.onStage(tcpChart), isFalse);
    expect(presentor.read(tcpLesson.presence), 1);
    expect(presentor.read(questionTcpAnswered), 1);
  });

  test("going back from any step and playing on lands where the step "
      "starts", () {
    final presentor = _scene()..clickThrough(9);
    for (var stage = 9; stage > 0; stage--) {
      presentor
        ..playFor(2345.ms)
        ..previousStage();
    }
    presentor.playFor(10.seconds);
    expect(presentor.position.value, const PresentationPosition(_scene12));
    expect(presentor.read(questionTcp), 1);
    expect(presentor.read(questionTcpAnswered), 0);
    expect(presentor.onStage(bbrSender), isFalse);
    expect(presentor.onStage(tcpChart), isFalse);
    expect(presentor.onStage(reconfigClock), isFalse);
    expect(presentor.read(cubicSender.presence), 1);
    expect(presentor.read(cubicSender.dial), closeTo(cubicTop, 1e-9));
  });

  test("jumping to any step shows what playing to it shows", () {
    final played = _scene();
    for (var step = 0; step < 10; step++) {
      if (step > 0) played.nextStage();
      played.playFor(20.seconds);
      final jumped = _present(PresentationPosition(_scene12, step))
        ..playTo(20.seconds);
      expect(jumped.stage, played.stage, reason: "step ${step + 1}");
    }
  });

  test("going back to scene 11 shows that scene as it ended", () {
    final before = _present(_scene11End)..playTo(1.seconds);
    final presentor = _scene()
      ..clickThrough(4)
      ..playFor(5.seconds)
      ..previousSlide()
      ..playFor(1.seconds);

    expect(presentor.position.value, _scene11End);
    expect(
      presentor.signals.read(skyCard.place),
      before.signals.read(skyCard.place),
    );
    expect(presentor.onStage(sharedPlane), isTrue);
    expect(presentor.onStage(cubicSender), isFalse);
    expect(presentor.read(sharedSeatStreams.presence), 1);
    expect(presentor.read(questionTcp), 0);
    expect(presentor.signals.read(_queue.traffic), isA<Flooding>());
  });

  test("its queue stays on stage in the next scene with what the scene "
      "left it, and plays what it is given there", () {
    final presentor = _scene()..clickThrough(10);
    expect(presentor.position.value.slide, _next);
    presentor.playFor(2.seconds);

    for (final actor in [_queue, bbrSender, tcpLesson, reconfigClock]) {
      expect(presentor.onStage(actor), isTrue, reason: "$actor stays");
    }
    expect(presentor.signals.read(_queue.traffic), const Resting());
    presentor.signals.set(_queue.traffic, const Draining());
    presentor.playFor(8.seconds);
    expect(presentor.queue.packets, isEmpty);
  });

  test("a presenter who clicks on every half second reaches the next "
      "scene", () {
    final presentor = _scene();
    for (var click = 0; click < 30; click++) {
      if (presentor.position.value.slide == _next) break;
      presentor
        ..nextStage()
        ..playFor(480.ms);
    }
    expect(presentor.position.value.slide, _next);
    presentor.playFor(5.seconds);
    expect(presentor.onStage(tcpLesson), isTrue);
    expect(presentor.queue.isFull, isTrue);
  });

  testWidgets("the names of HyStart and SatPipe keep clear of every line "
      "while they show", (tester) async {
    final take = await tester.take(starlinkDeck, 11);
    final plot = TcpAt.chartPlot;
    double second(double x) => (x - plot.left) / plot.width * 12 - 6;
    for (var ms = 1600; ms <= 4000; ms += 200) {
      await take.seek(stage: 8, time: Duration(milliseconds: ms));
      final names = take.frame().shapes.where(
        (shape) => shape.label == "HyStart" || shape.label == "SatPipe",
      );
      if (ms >= 2400) expect(names, hasLength(2), reason: "At +${ms}ms");
      for (final name in names) {
        final clear = name.bounds.inflate(tcpChartStroke / 2 + 2);
        for (var x = clear.left; x <= clear.right; x += 2) {
          for (final point in tcpChartLinesAt(second(x))) {
            expect(
              clear.contains(point),
              isFalse,
              reason:
                  "${name.label} at stage 9 +${ms}ms meets a line at $point",
            );
          }
        }
      }
    }
  });
}
