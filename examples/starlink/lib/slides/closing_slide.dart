import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:starlink/queue/closing_cast.dart";
import "package:starlink/queue/queue_actor.dart";
import "package:starlink/queue/reconfig_cast.dart";
import "package:starlink/queue/shared_cast.dart";
import "package:starlink/queue/sky_cast.dart";
import "package:starlink/queue/tcp_cast.dart";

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
      yield* ref(
        [
          bbrSender.leave(duration: 1200.ms),
          tcpLesson.leave(duration: 1200.ms),
          closingRaised(1400.ms),
          questionRow.leave(duration: 1400.ms),
          reconfigTap.owner(1, 700.ms, curve: Curves.easeInOut).delayed(900.ms),
          [
            sharedPlane.to(
              closingPlaneAt.shift(sharedPlaneRise),
              Duration.zero,
            ),
            [
              sharedPlane.fadeIn(duration: 1800.ms, curve: Curves.linear),
              sharedPlane.to(closingPlaneAt, 1800.ms),
            ].all(),
          ].sequence().delayed(800.ms),
          sharedPlaneName(1, 800.ms, curve: Curves.easeOut).delayed(2400.ms),
          sharedSeatStreams
              .fadeIn(duration: 900.ms, curve: Curves.easeOut)
              .delayed(2300.ms),
        ].all(),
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
      yield SequencePerformerFactory(
        performers: ref(
          [
            sharedPlane.to(closingPlaneAside, 900.ms, curve: Curves.easeInOut),
            closingCall.slideIn(
              const Place.rect(ClosingAt.call),
              700.ms,
              offset: const Offset(0, 24),
              curve: Curves.easeOut,
            ),
            reconfigFlashSpan(0.25, 1000.ms, curve: Curves.easeInOut),
          ].all(),
        ),
      );
      yield* ref.waitFor(900.ms);
      // From rest the clock picks up to its pace in 1200 ms.
      final pace = _lingering.paceAt(now());
      yield* reconfigClockTo(
        ref,
        Gliding(now() + pace * 1.2 / 2, 1200.ms, curve: const Hermite(0, 2)),
      );
      ref.set(reconfigCourse, _lingering);
    });

    yield* ref.stage("thanks", (ref) sync* {
      ref.plan(const Duration(seconds: 10));
      ref.say("Thank you. Any questions?");

      // The clock slows to a stop as the view pulls back out to scene 2's
      // flight: the stage fades, the earth rises, scene 10's constellation
      // drifts down over it with its laser links, the plane links up to the
      // nearest satellite as when the talk began, and the thanks come in.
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
          closingPullBack(3200.ms),
          closingConstellationIn(1800.ms).delayed(1600.ms),
          closingBeam(1, 600.ms, curve: Curves.easeOut).delayed(3300.ms),
          closingThanks
              .slideIn(
                const Place.rect(ClosingAt.thanks),
                900.ms,
                offset: const Offset(0, 24),
                curve: Curves.easeOut,
              )
              .delayed(2600.ms),
        ].all(),
      );
    });
  }
}
