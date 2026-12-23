import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:starlink/queue/question_chips.dart";
import "package:starlink/queue/queue_actor.dart";
import "package:starlink/queue/reconfig_cast.dart";
import "package:starlink/queue/reconfiguration.dart";
import "package:starlink/queue/shared_cast.dart";
import "package:starlink/queue/tcp_cast.dart";
import "package:starlink/sounds.dart";

/// The tap's narrow and wide rate, in Mbps, as in scene 8, and how fast it
/// opens while the queue stays full and closes once it is empty, in Mbps
/// a second: scene 8's 400 ms and 200 ms, six times slower.
const _narrow = 100.0;
const _wide = 340.0;
const _earned = Earned(
  narrow: _narrow,
  wide: _wide,
  opening: (_wide - _narrow) / 2.4,
  closing: (_wide - _narrow) / 1.2,
);

/// A sender that keeps the queue full: rounds on the full queue play twice
/// as fast as normal at the tap's base rate, faster as the tap opens.
Flooding _pushing(int flow, {double pressure = 0, int? dropEvery}) =>
    Flooding(tempo: 2, pressure: pressure, flows: [flow], dropEvery: dropEvery);

/// CUBIC's loop: the queue drains three times as fast as normal at the
/// tap's base rate, rests while the sender grows again, fills, holds while
/// the loop's highlight names the drop, drops and holds while the drop
/// reaches the sender.
const _loop = Sawtooth(
  flow: cubicFlow,
  tempo: 4,
  rest: Duration(milliseconds: 1200),
  hold: Duration(milliseconds: 500),
  lull: Duration(milliseconds: 900),
);

/// The clock's pace while it waits for the tap to open, the time it takes
/// to sweep on to the next reconfiguration, and its pace after, in clock
/// seconds a second.
const _crawl = 0.6;
const _sweep = Duration(milliseconds: 800);
const _ticking = 2.5;

/// Scene 12: what Starlink's tap, AQM and clock do to TCP. Loss based
/// CUBIC reads the AQM's drops as congestion and backs off, so it never
/// keeps the queue full long enough for the wide tap; BBR largely ignores
/// the drops and stays close to the link's capacity (§4.6, Figures 11 and
/// 12).
///
/// It plays on the stage as scene 11 leaves it: the plane flies off, a
/// sender takes over the queue's entrance, and the measured rates come in
/// below the card, beside scene 10's clock. It ends on the queue at rest,
/// BBR at its entrance and the lesson below the card.
///
/// Every step names the traffic the queue gets; the queue and its senders
/// play on by themselves until the next click.
class TcpSlide extends Slide {
  const TcpSlide();

  @override
  String get id => "TcpSlide";

  @override
  String get label => "What this does to TCP";

  /// Its queue and its senders play on between clicks while the presenter
  /// talks.
  @override
  bool get movesWhileWaiting => true;

  @override
  bool get hasFooter => false;

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    final queue = reconfigQueue;
    double now() => ref.read(reconfigTime);
    yield* ref.stage("cubic", (ref) sync* {
      ref.plan(const Duration(seconds: 9));
      ref.say(
        "And that brings us to our last question. What does all of this mean for TCP?",
      );

      // The plane flies off, the TCP card drops in under the other two, and
      // the stage zooms in on the queue, lowered into the room the plane
      // leaves, its card grown for a CUBIC sender. The sender comes in at
      // the queue's entrance and keeps it full; the packets are its own from
      // then on.
      ref
        ..set(queue.colours, tcpColours)
        ..set(queue.traffic, _pushing(bigFlow))
        ..set(reconfigAllotment, _earned);
      yield SequencePerformerFactory(
        performers: ref(
          [
            Beat(
              "plane_leaves",
              2.seconds,
              tcpPlaneFliesOff,
              sounds: const [Sounds.plane],
            ),
            reconfigTap
                .owner(0, 500.ms, curve: Curves.easeInOut)
                .delayed(250.ms),
            Beat(
              "question",
              600.ms,
              (time) => questionTcp(1, time, curve: Curves.linear),
              marks: const {"lands": .42},
              sounds: [Sounds.pop.at("lands")],
            ).delayed(600.ms),
            tcpZoomed(1100.ms).delayed(1000.ms),
          ].all(),
        ),
      );
      yield* ref.waitFor(2100.ms);
      ref.set(queue.traffic, _pushing(cubicFlow));
      yield* ref.beat(
        "show_sender",
        600.ms,
        (time) => cubicSender.fadeIn(duration: time, curve: Curves.easeOut),
        marks: const {"lands": .3},
        sounds: [Sounds.pop.at("lands")],
      );
    });

    yield* ref.stage("full_queue", (ref) sync* {
      ref.plan(const Duration(seconds: 10));
      ref.say(
        "Remember, to get that wide tap, you have to keep the queue full.",
      );

      // The tap glows as it is named, then the full rail swells and glows
      // as the sender keeps it full.
      yield* ref.beat(
        "highlight_tap",
        1300.ms,
        (time) => tcpTapGlow
            .fadeIn(duration: time * (6 / 13), curve: Curves.easeOut)
            .delayed(time * (7 / 13)),
        marks: {"glow": 9 / 13},
        sounds: [Sounds.click.at("glow")],
      );
      yield* ref.waitFor(1000.ms);
      ref.set(queue.traffic, _pushing(cubicFlow, pressure: 1));
      yield* ref.beat(
        "highlight_rail",
        600.ms,
        (time) => tcpRailGlow.fadeIn(duration: time, curve: Curves.easeOut),
        marks: const {"lit": .3},
        sounds: [Sounds.click.at("lit")],
      );
    });

    yield* ref.stage("drops", (ref) sync* {
      ref.plan(const Duration(seconds: 10));
      ref.say("But a full queue is exactly what makes Starlink drop packets.");

      // The AQM drops the front packet every round; the sender does not
      // react yet, so the story takes one thing at a time.
      ref.set(queue.traffic, _pushing(cubicFlow, pressure: 1, dropEvery: 1));
      yield queue.cueDrops(ref);
      yield* ref.beat(
        "clear_highlights",
        700.ms,
        (time) => [
          for (final glow in [tcpTapGlow, tcpRailGlow])
            glow.leave(duration: time, curve: Curves.easeInOut),
        ].all(),
      );
    });

    yield* ref.stage("backs_off", (ref) sync* {
      ref.plan(const Duration(seconds: 11));
      ref.say(
        "And Cubic sees every drop as a sign of congestion, so it backs off.",
      );

      // One more drop flashes at the sender, and its dial snaps down hard.
      // Then everything holds still, so the drop sinks in: the loop's first
      // drop, and the queue rests.
      final dropped = ref.read(queue.stage.queue).dropped;
      ref.set(queue.traffic, _loop);
      yield queue.cueDrops(ref, times: 1);
      // The round of drops in flight may still drop one and refill the
      // queue; the loop's drop is the one that leaves a slot free.
      yield* ref.waitUntil(
        () =>
            queue.hasDropped(ref, dropped + 1) &&
            queue.isDownTo(ref, queue.stage.capacity - 1),
      );
      ref.set(queue.traffic, const Resting());
      yield* ref.beat(
        "backoff",
        1050.ms,
        (time) => cubicSender.backOff(cubicLow, time),
        marks: {"flash": 1 / 7},
        sounds: [Sounds.notice.at("flash")],
      );
    });

    yield* ref.stage("over_and_over", (ref) sync* {
      ref.plan(const Duration(seconds: 12));
      ref.say(
        "So the queue empties out, the tap closes, and we're back where we started. Over and over.",
      );

      // The rail empties, the tap narrows once nothing is left, and the four
      // steps join into a loop under the card that the sender keeps going
      // round. The stage rises to make room for the loop.
      ref.set(queue.traffic, _loop);
      yield queue.cueDrops(ref);
      yield queue.cueJoins(ref);
      yield queue.cueSends(ref, after: Duration.zero, sound: Sounds.blip.on);
      // The tap closes from however wide it got, so each step its rate
      // comes down sounds by itself, once the last packet is out of the way.
      // The clock takes the tap down at once and has a sound of its own.
      int width() =>
          ((ref.read(reconfigTap.rate) - _narrow) /
                  (_wide - _narrow) *
                  NotedSound.full)
              .ceil();
      var wide = width();
      yield ref.loopScript("narrowing", (ref) sync* {
        yield* ref.waitUntil(() => width() != wide);
        final from = wide;
        wide = width();
        if (from - wide != 1 || !queue.isClear(ref)) return;
        yield ref(
          Beat(
            "notch",
            100.ms,
            Choreographer.wait,
            sounds: [Sounds.narrow.on(wide)],
          ),
        );
      });
      yield* ref.beat(
        "show_cycle",
        3900.ms,
        (time) => [
          tcpGrown(time * (12 / 39)),
          tcpLoopIn(time * (24 / 39)).delayed(time * (15 / 39)),
        ].all(),
        marks: {"arrows": 2940 / 3900},
        sounds: [Sounds.draw.at("arrows")],
      );
    });

    yield* ref.stage("clock_resets", (ref) sync* {
      ref.plan(const Duration(seconds: 12));
      ref.say(
        "And on top of that, every 15 seconds the clock resets the tap anyway.",
      );

      // Scene 10's clock comes back beside the card and starts to crawl.
      // Once the rail is full again, it sweeps on to the next
      // reconfiguration, which snaps the tap back to narrow mid loop, and
      // keeps ticking from there.
      yield cueReconfigurations(ref, times: 1, sound: Sounds.snap);
      final rest = now();
      final since =
          rest - ReconfiguredLink.tickOf(ReconfiguredLink.intervalAt(rest));
      // The latest mark stays as it is now, however long ago it lit up.
      ref.set(reconfigFlashSpan, since.clamp(0.25, 2.0));
      yield* ref.beat(
        "show_clock",
        900.ms,
        (time) => reconfigClock.fadeIn(duration: time, curve: Curves.easeInOut),
        marks: const {"fastest": .5},
        sounds: [Sounds.tick.at("fastest")],
      );
      // From rest the clock picks up to its crawl in 600 ms.
      yield* reconfigClockTo(
        ref,
        Gliding(now() + _crawl * 0.6 / 2, 600.ms, curve: const Hermite(0, 2)),
      );
      ref.set(reconfigCourse, const Pacing(_crawl));
      yield* ref.waitUntil(
        () => queue.isFull(ref) && ref.read(cubicSender.dial) > 0.8,
      );
      final from = now();
      var to = ReconfiguredLink.tickOf(ReconfiguredLink.intervalAt(from) + 1);
      // A sweep too short for its paces would run backwards on the way.
      if (to - from < 3) to += reconfigurationInterval;
      final seconds = _sweep.inMicroseconds / 1e6;
      yield* reconfigClockTo(
        ref,
        Gliding(
          to,
          _sweep,
          curve: Hermite(
            _crawl * seconds / (to - from),
            _ticking * seconds / (to - from),
          ),
        ),
      );
      ref.set(reconfigCourse, const Pacing(_ticking));
    });

    yield* ref.stage("bbr", (ref) sync* {
      ref.plan(const Duration(seconds: 13));
      ref.say(
        "BBR works differently. It measures the link itself, and mostly ignores the odd drop.",
      );

      // CUBIC's loop goes and a BBR sender takes the entrance. It keeps the
      // queue full; its dial only breathes as it probes, and when the AQM
      // drops a packet it sends on as before.
      ref.set(queue.traffic, _pushing(bbrFlow, dropEvery: 3));
      yield queue.cueDrops(ref);
      yield* ref.beat(
        "handover",
        1700.ms,
        (time) => [
          tcpLoopOut(time * (7 / 17)),
          tcpHandOver(time * (14 / 17)).delayed(time * (3 / 17)),
        ].all(),
        marks: const {"fastest": 10 / 17},
        sounds: [Sounds.whoosh.at("fastest")],
      );
    });

    yield* ref.stage("measurements", (ref) sync* {
      ref.plan(const Duration(seconds: 15));
      ref.say(
        "And you can see that in the measurements. Around a reconfiguration, BBR gets close to the maximum, while Cubic stays way below.",
      );

      // The clock slows to a stop and the queue comes to rest full, and the
      // paper's measured download rates draw in below the card.
      ref
        ..set(queue.traffic, const Resting())
        ..set(
          reconfigCourse,
          Gliding(
            now() + _ticking * 1.2 / 2,
            1200.ms,
            curve: const Hermite(2, 0),
          ),
        );
      yield* ref.beat(
        "show_chart",
        1.seconds,
        (time) => tcpChart
            .fadeIn(duration: time * .6, curve: Curves.easeOut)
            .delayed(time * .4),
        marks: const {"fastest": .55},
        sounds: [Sounds.whoosh.at("fastest")],
      );
      yield* ref.beat(
        "draw_rates",
        2600.ms,
        (time) => tcpDraw(1, time, curve: Curves.easeInOut),
        marks: const {"starts": .2, "reset": .5},
        sounds: [Sounds.draw.at("starts"), Sounds.dip.at("reset")],
      );
    });

    yield* ref.stage("careful_designs", (ref) sync* {
      ref.plan(const Duration(seconds: 18));
      ref.say(
        "Even the more careful designs struggle. HyStart stops growing too early, so it never gets the wide tap. And SatPipe pauses at the reset, and then takes too long to recover.",
      );

      yield* ref.beat(
        "flags",
        2200.ms,
        (time) => tcpFlags(1, time, curve: Curves.easeInOut),
        marks: const {"lit": .5},
        sounds: [Sounds.click.at("lit")],
      );
    });

    yield* ref.stage("lesson", (ref) sync* {
      ref.plan(const Duration(seconds: 11));
      ref.say(
        "So the lesson is: on Starlink, a dropped packet doesn't always mean you should slow down.",
      );

      // The chart makes way for the lesson, whose letters come in in reading
      // order with its key words in a drifting blue highlight, and the last
      // question is ticked. Then the highlight turns back to ink.
      yield* ref.beat(
        "reveal_lesson",
        2500.ms,
        (time) => [
          tcpChart.leave(duration: time * .28, curve: Curves.easeIn),
          [
            tcpLesson.fadeIn(duration: Duration.zero),
            tcpLessonReveal.play(time * .6),
          ].all().delayed(time * .2),
          tcpLessonDrift.start(fade: time * .08).delayed(time * .5),
          questionTcpAnswered(
            1,
            time * .36,
            curve: Curves.easeInOut,
          ).delayed(time * .64),
        ].all(),
        marks: {"lesson": .35, "check": .87},
        sounds: [Sounds.impact.at("lesson"), Sounds.check.at("check")],
      );
      yield* ref.waitFor(2200.ms);
      yield* ref.beat(
        "ink",
        1100.ms,
        tcpLessonInk.play,
        sounds: const [Sounds.erase],
      );
      yield* ref(tcpLessonDrift.stop(fade: Duration.zero));
    });
  }
}
