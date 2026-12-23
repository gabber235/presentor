import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:starlink/queue/closing_cast.dart";
import "package:starlink/queue/queue_actor.dart";
import "package:starlink/queue/reconfig_cast.dart";
import "package:starlink/queue/reconfiguration.dart";
import "package:starlink/queue/shared_cast.dart";
import "package:starlink/queue/sky_cast.dart";
import "package:starlink/queue/tcp_cast.dart";
import "package:starlink/sounds.dart";

/// Every seat's packets join the queue, and the head sends as fast as the
/// tap allows, nothing while the connection is broken: every move plays
/// one and a half times as fast as normal at the base rate.
const _onBoard = Flooding(
  tempo: 1.5,
  gap: Duration(milliseconds: 300),
  pressure: 0,
);

/// The clock's pace as it runs: fast between reconfigurations, slow round
/// each one, so the call's drop out stays up long enough to read.
const _lingering = Lingering();

/// The time the clock takes from rest to its first reconfiguration.
const _sweep = Duration(milliseconds: 1100);

/// The first reconfiguration of the constellation once the view is out:
/// when the first link has grown, 3.9 s in, and the wait of a round has
/// passed (the flash and the relink take 2.05 s of every round).
final _firstRelink =
    const Duration(milliseconds: 3900) + closingRelink - 2050.ms;

/// Scene 13: back on the Korean Air flight of scene 2. Every passenger's
/// packets wait in the queue the talk opened up, and every 15 seconds the
/// reset takes the tap away, so a video call on board stutters (§5). Then
/// the view pulls back out to the flight as the talk began.
///
/// It plays on the stage as scene 12 leaves it: the sender and the lesson
/// make way, the questions leave and the stage moves up into their room,
/// and the plane rises back in under the card.
class BackOnThePlaneSlide extends Slide {
  const BackOnThePlaneSlide();

  @override
  String get id => "BackOnThePlaneSlide";

  @override
  String get label => "Back on the plane";

  /// Its queue, clock and constellation play on between clicks while the
  /// presenter talks.
  @override
  bool get movesWhileWaiting => true;

  @override
  bool get hasFooter => false;

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    double now() => ref.read(reconfigTime);
    yield* ref.stage("back_on_board", (ref) sync* {
      ref.plan(const Duration(seconds: 16));
      ref.say(
        "So, back on that Korean Air flight. Now you can picture what's happening to your packets up there.",
      );

      // The queue takes every seat's packets and the tap follows what the
      // link is allocated; the seat streams flow as fast as it delivers.
      ref
        ..set(reconfigQueue.traffic, _onBoard)
        ..set(reconfigAllotment, const Allocated())
        ..set(sharedSeatFeed, const Delivered())
        ..set(sharedPlaneTilt, 0.0)
        ..set(sharedPlaneBob, 0.0);

      // The sender and the lesson make way and the card narrows; every
      // question is answered, so they leave and the stage moves up into
      // their room. The plane rises back in under the card, its name shows,
      // and the link fans out to every seat again.
      yield* ref.beat(
        "return_to_plane",
        3200.ms,
        (time) => [
          bbrSender.leave(duration: time * (12 / 32)),
          tcpLesson.leave(duration: time * (12 / 32)),
          closingRaised(time * (14 / 32)),
          questionRow.leave(duration: time * (14 / 32)),
          reconfigTap
              .owner(1, time * (7 / 32), curve: Curves.easeInOut)
              .delayed(time * (9 / 32)),
          [
            sharedPlane.to(
              closingPlaneAt.shift(sharedPlaneRise),
              Duration.zero,
            ),
            [
              sharedPlane.fadeIn(
                duration: time * (18 / 32),
                curve: Curves.linear,
              ),
              sharedPlane.to(closingPlaneAt, time * (18 / 32)),
            ].all(),
          ].sequence().delayed(time * .25),
          sharedPlaneName(
            1,
            time * .25,
            curve: Curves.easeOut,
          ).delayed(time * .75),
          sharedSeatStreams
              .fadeIn(duration: time * (9 / 32), curve: Curves.easeOut)
              .delayed(time * (23 / 32)),
        ].all(),
        marks: {"plane": .25, "seats": 27 / 32, "raise": 7 / 32},
        sounds: [
          Sounds.shift.at("raise"),
          Sounds.plane.at("plane"),
          Sounds.connect.at("seats"),
        ],
      );
    });

    yield* ref.stage("video_call", (ref) sync* {
      ref.plan(const Duration(seconds: 16));
      ref.say(
        "And if your video call stutters every 15 seconds, now you know why.",
      );

      // The plane moves aside as a video call comes in beside it, and the
      // clock starts to run; at every tick the tap snaps shut, the streams
      // stall and the call freezes until the tap has earned its bandwidth
      // back.
      yield* ref.beat(
        "call",
        900.ms,
        (time) => [
          sharedPlane.to(closingPlaneAside, time, curve: Curves.easeInOut),
          closingCall.slideIn(
            const Place.rect(ClosingAt.call),
            time * (7 / 9),
            offset: const Offset(0, 24),
            curve: Curves.easeOut,
          ),
          reconfigFlashSpan(0.25, time * (10 / 9), curve: Curves.easeInOut),
        ].all(),
        marks: const {"lands": .3},
        sounds: [Sounds.call.at("lands")],
      );
      // The clock sweeps from rest to its next reconfiguration, so the call
      // freezes as soon as it is up, wherever the clock stood.
      yield cueReconfigurations(ref, times: 2, sound: Sounds.glitch);
      final from = now();
      var to = ReconfiguredLink.tickOf(ReconfiguredLink.intervalAt(from) + 1);
      // A sweep too short for its paces would run backwards on the way.
      if (to - from < 3) to += reconfigurationInterval;
      yield* reconfigClockTo(
        ref,
        Gliding(
          to,
          _sweep,
          curve: Hermite(
            0,
            _lingering.paceAt(to) * (_sweep.inMicroseconds / 1e6) / (to - from),
          ),
        ),
      );
      ref.set(reconfigCourse, _lingering);
    });

    yield* ref.stage("thanks", (ref) sync* {
      ref.plan(const Duration(seconds: 10));
      ref.say(
        "I made these slides with Presentor. It's free and open source, and you can find it on GitHub.",
      );

      // The clock slows to a stop as the view pulls back out to scene 2's
      // flight: the stage fades, the earth rises, scene 10's constellation
      // drifts down over it with its laser links, the plane links up to the
      // nearest satellite as when the talk began, and the credit comes in.
      final running = ref.read(reconfigTime.speed);
      ref.set(
        reconfigCourse,
        Gliding(now() + running * 0.9 / 2, 900.ms, curve: const Hermite(2, 0)),
      );
      final time = ref.read(closingTime);
      final first = closingUplinkAt(time + 3.3, null);
      ref
        ..set(closingLinked, first)
        ..set(
          closingLanded,
          first == null ? null : closingDownlinkAt(time + 3.3, first),
        )
        ..set(closingBeam, 0.0)
        ..set(closingRelinkAt, time + _firstRelink.inMicroseconds / 1e6);
      yield* ref(
        [
          Beat(
            "pullback",
            3200.ms,
            closingPullBack,
            sounds: const [Sounds.swell],
          ),
          closingConstellationIn(1800.ms).delayed(1600.ms),
          Beat(
            "beam",
            600.ms,
            (duration) => closingBeam(1, duration, curve: Curves.easeOut),
            marks: const {"linked": .65},
            sounds: [Sounds.connect.at("linked")],
          ).delayed(3300.ms),
          closingCredit
              .slideIn(
                const Place.rect(ClosingAt.credit),
                900.ms,
                offset: const Offset(0, 24),
                curve: Curves.easeOut,
              )
              .delayed(2600.ms),
        ].all(),
      );
    });

    yield* ref.stage("fade_out", (ref) sync* {
      ref.plan(1500.ms);
      ref.say("Thank you.");

      // A step of its own, so live the last picture stays up until the
      // presenter is done with it.
      yield* ref.beat(
        "to_black",
        1500.ms,
        (time) =>
            closingBlack.fadeIn(duration: time, curve: Curves.easeInOutSine),
      );
    });
  }
}
