import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:starlink/queue/question_chips.dart";
import "package:starlink/queue/queue_actor.dart";
import "package:starlink/queue/queue_director.dart";
import "package:starlink/queue/reconfig_cast.dart";
import "package:starlink/queue/shared_cast.dart";
import "package:starlink/queue/sky_cast.dart";
import "package:starlink/queue/sky_stage.dart";
import "package:starlink/queue/tcp_cast.dart";
import "package:starlink/sounds.dart";

/// The wide tap both connections share, in Mbps: what scene 7 earned.
const _wide = 340.0;

/// Two connections take turns on the full queue behind the wide tap: each
/// sends a whole queue's worth, then stops, and the other starts at once.
/// Every move plays a quarter faster than normal at the base rate, as in
/// scene 7, on a rail that stays calm.
const _turns = Flooding(
  tempo: 1.25,
  pressure: 0,
  flows: [
    ...[bigFlow, bigFlow, bigFlow, bigFlow, bigFlow, bigFlow, bigFlow, bigFlow],
    ...[callFlow, callFlow, callFlow, callFlow],
    ...[callFlow, callFlow, callFlow, callFlow],
  ],
);

/// The turns stop and the line drains quickly.
const _drain = Draining(tempo: 6, every: Duration(milliseconds: 40));

/// Both flows at once on a short line, one packet in three the smaller
/// flow's, as in scene 7 half again faster than normal.
const _light = Sharing(
  flows: [callFlow, bigFlow, bigFlow],
  line: 1,
  tempo: 1.5,
  glide: Duration(milliseconds: 900),
  gap: Duration(milliseconds: 400),
  lull: Duration(milliseconds: 700),
);

/// The same mix on a longer line, so the download always shows more packets
/// than the smaller flow, whose packets hop ahead with flow queuing. The
/// busy steps play faster: at the base tempo a round takes too long to show
/// a hop or a drop.
const _hopping = Sharing(
  flows: [callFlow, bigFlow, bigFlow],
  line: 5,
  hops: callFlow,
  tempo: 2.5,
);

/// Two packets arrive for every one sent at the shared buffer, so every
/// round it drops its front packet, whoever owns it: a hopping packet of
/// the smaller flow too.
const _dropping = Sharing(
  flows: [callFlow, bigFlow, bigFlow],
  line: 7,
  surplus: 1,
  hops: callFlow,
  tempo: 2,
  glide: Duration(milliseconds: 700),
);

/// The upload's queue management keeps the line short and drops only the
/// big flow's packets, as they leave the front.
const _upload = Sharing(
  flows: [bigFlow, callFlow, bigFlow],
  line: 3,
  surplus: 1,
  hops: callFlow,
  protects: callFlow,
  tempo: 1.5,
  glide: Duration(milliseconds: 700),
  gap: Duration(milliseconds: 300),
);

/// On the plane, the queue is full again behind the wide tap, every
/// packet in its seat's colour.
const _plane = Flooding(tempo: 1.25, pressure: 0);

/// The note of each flow's packets, so the ear tells them apart as the
/// colours do.
int _noteOf(int flow) => flow == callFlow ? 7 : 4;

/// How far the download queue shows while the upload queue is the story.
const _dimmed = dimmedOpacity;

/// Scene 11: how flows share the queue (§4.2, §4.5, Figure 10). The tap
/// belongs to the dish, whichever connection fills the queue; flow queuing
/// lets a small flow skip ahead, but the full buffer drops its front packet
/// whoever owns it; on the upload, drops are per flow. On the plane, every
/// passenger shares the one dish, tap and buffer.
///
/// It plays on the stage as scene 10 leaves it: the chart, the clock and
/// the corner chart make way and the stage zooms in on the download queue,
/// which two flows now share. It ends on that queue at rest on the card,
/// full again, above the plane.
///
/// Every step names the traffic its queues get; the queues play on by
/// themselves until the next click.
class SharedQueueSlide extends Slide {
  const SharedQueueSlide();

  @override
  String get id => "SharedQueueSlide";

  @override
  String get label => "One tap, one buffer";

  /// Its queues and its plane play on between clicks while the presenter
  /// talks.
  @override
  bool get movesWhileWaiting => true;

  @override
  bool get hasFooter => false;

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    final down = reconfigQueue;
    final up = sharedUpQueue;
    var sounding = <LoopPerformerFactory>[];
    Iterable<Performer> hear(List<LoopPerformerFactory> cues) sync* {
      sounding.forEach(ref.cancel);
      sounding = cues;
      yield* cues;
    }

    yield* ref.stage("taking_turns", (ref) sync* {
      ref.plan(const Duration(seconds: 13));
      ref.say(
        "Now for our second question: how do flows share the queue? Let's start with the tap. Here we have two connections taking turns. One stops, and the other one starts.",
      );

      // The second question takes over first. Then the tap opens wide again,
      // scene 10's chart and clock make way and the stage zooms in on the
      // queue so the question has its room.
      ref
        ..set(down.colours, sharedDownColours)
        ..set(down.traffic, _turns);
      yield* ref.beat(
        "question",
        700.ms,
        (time) => questionSharing(1, time, curve: Curves.linear),
        marks: const {"lands": .42},
        sounds: [Sounds.pop.at("lands")],
      );
      yield* hear([
        down.cueJoins(ref, note: _noteOf),
        down.cueSends(ref, note: _noteOf),
      ]);
      yield* ref.beat(
        "zoom_queue",
        1700.ms,
        (time) => [
          for (final actor in [reconfigChart, reconfigClock, cornerChart])
            actor.leave(duration: time * (9 / 17), curve: Curves.easeInOut),
          sharedZoomed(time * (14 / 17)).delayed(time * (3 / 17)),
          reconfigTap.rate(_wide, time * (12 / 17), curve: Curves.easeInOut),
          sharedTurnNames
              .fadeIn(duration: time * (6 / 17), curve: Curves.easeOut)
              .delayed(time * (11 / 17)),
        ].all(),
        marks: const {"fastest": 10 / 17},
        sounds: [Sounds.whoosh.at("fastest")],
      );
    });

    yield* ref.stage("dish_tap", (ref) sync* {
      yield* hear(const []);
      ref.plan(const Duration(seconds: 10));
      ref.say(
        "And look, the tap stays wide open. So the tap doesn't belong to your connection. It belongs to the dish.",
      );

      yield* ref(
        tcpTapGlow.to(tcpTapGlowAt(SkyZoom.queue, SkyZoom.card), Duration.zero),
      );
      yield ref(
        Beat(
          "highlight_tap",
          600.ms,
          (time) => tcpTapGlow.fadeIn(duration: time, curve: Curves.easeOut),
          marks: const {"glow": .33},
          sounds: [Sounds.click.at("glow")],
        ),
      );
      yield* ref.beat(
        "owner",
        3200.ms,
        (time) => reconfigTap
            .owner(1, time * (7 / 32), curve: Curves.easeOut)
            .delayed(time * (25 / 32)),
        marks: {"dish": 27 / 32},
        sounds: [Sounds.pop.at("dish")],
      );
    });

    yield* ref.stage("two_flows", (ref) sync* {
      ref.plan(const Duration(seconds: 9));
      ref.say(
        "Now let's run two flows at the same time on the downlink. One big download, and one smaller flow.",
      );

      // The turns stop and the line drains quickly; once it is short, every
      // packet leaves soon, whichever flow owns it.
      ref.set(down.traffic, _drain);
      yield* ref.beat(
        "flow_names",
        1.seconds,
        (time) => [
          tcpTapGlow.leave(duration: time * .7, curve: Curves.easeInOut),
          sharedTurnNames.leave(duration: time * .4, curve: Curves.easeIn),
          sharedFlowNames
              .fadeIn(duration: time * .6, curve: Curves.easeOut)
              .delayed(time * .4),
        ].all(),
        marks: const {"lit": .6},
        sounds: [Sounds.click.at("lit")],
      );
      yield* ref.waitUntil(() => down.isDownTo(ref, 1));
      ref.set(down.traffic, _light);
    });

    yield* ref.stage("jump_the_line", (ref) sync* {
      ref.plan(const Duration(seconds: 11));
      ref.say(
        "The smaller flow's packets get to jump the line. They only wait about 12 milliseconds, while the download waits 77.",
      );

      ref.set(down.traffic, _hopping);
      yield down.cueHops(ref);
      yield* ref.beat(
        "show_delays",
        1400.ms,
        (time) => sharedDelays(
          1,
          time * (6 / 14),
          curve: Curves.easeOut,
        ).delayed(time * (8 / 14)),
        marks: {"labels": 10 / 14},
        sounds: [Sounds.pop.at("labels")],
      );
    });

    yield* ref.stage("shared_buffer", (ref) sync* {
      ref.plan(const Duration(seconds: 11));
      ref.say(
        "But they still share one buffer. So when it fills up, the packet at the front gets dropped, no matter whose it is.",
      );

      ref.set(down.traffic, _dropping);
      yield* hear([
        down.cueJoins(ref, note: _noteOf),
        down.cueSends(ref, note: _noteOf, after: 210.ms),
        down.cueDrops(ref, note: _noteOf),
        down.cueHops(ref),
      ]);
    });

    yield* ref.stage("uplink", (ref) sync* {
      ref.plan(const Duration(seconds: 10));
      ref.say(
        "On the uplink, it's different. There, drops happen per flow, so the smaller flow is protected.",
      );

      // The stage zooms back out and the card grows for the upload queue,
      // while the download steps back.
      up
        ..fill(ref, 2)
        ..fill(ref, 1, flow: callFlow);
      ref.set(up.traffic, _upload);
      yield* hear([
        up.cueJoins(ref, note: _noteOf),
        up.cueSends(ref, note: _noteOf),
        up.cueDrops(ref, note: _noteOf),
        up.cueHops(ref),
      ]);
      yield* ref.beat(
        "show_upload",
        1200.ms,
        (time) => [
          sharedLowOfTwo(time * .75),
          sharedFlowNames.leave(duration: time * .75).delayed(time * .25),
          sharedUploadIn(time * .75).delayed(time * .25),
          down.presence(_dimmed, time * .75, curve: Curves.easeInOut),
        ].all(),
        marks: const {"fastest": .33},
        sounds: [Sounds.whoosh.at("fastest")],
      );
    });

    yield* ref.stage("one_buffer", (ref) sync* {
      yield* hear(const []);
      ref.plan(const Duration(seconds: 11));
      ref.say(
        "So back on that plane, every passenger shares one dish, one tap, and one buffer.",
      );

      // The upload queue goes and the card shrinks back. Every packet takes
      // the colour of its seat, the line fills, and the plane rises below the
      // card with the link fanning out from its roof to every seat.
      ref
        ..set(up.traffic, const Resting())
        ..set(down.traffic, _plane);
      yield* ref(
        [
          sharedUploadOut(900.ms),
          down.presence(1, 900.ms, curve: Curves.easeInOut),
          // The stage makes way for the plane as it rises in below.
          sharedRaised(1500.ms),
          Beat(
            "plane",
            1800.ms,
            (time) => sharedPlane.slideIn(
              sharedPlaneAt,
              time,
              offset: sharedPlaneRise,
            ),
            sounds: const [Sounds.plane],
          ).delayed(300.ms),
          sharedSeatStreams
              .fadeIn(duration: 900.ms, curve: Curves.easeOut)
              .delayed(1500.ms),
          down.recolour(PacketColours.numbered, 900.ms).delayed(1500.ms),
        ].all(),
      );
      yield* ref.waitUntil(() => down.isFull(ref));
      yield* ref.beat(
        "check_answer",
        2400.ms,
        (time) => questionSharingAnswered(
          1,
          time * .375,
          curve: Curves.easeInOut,
        ).delayed(time * .625),
        marks: {"check": .87},
        sounds: [Sounds.check.at("check")],
      );
    });
  }
}
