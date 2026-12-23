/// A queue as an actor on the stage's card, and the traffic it plays by
/// itself.
///
/// A scene says what traffic a queue gets by setting [QueueActor.traffic];
/// the queue plays it for as long as it is on stage, also while the scene
/// waits and in the scenes after it:
///
/// ```dart
/// ref.set(downQueue.traffic, const Flooding(tempo: 1.25));
/// yield* ref.waitUntil(() => downQueue.isFull(ref));
/// ...
/// ref.set(downQueue.traffic, const Draining());
/// ```
library;

import "dart:math" as math;

import "package:flutter/foundation.dart" show listEquals;
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:starlink/burst/rail_zoom.dart";
import "package:starlink/queue/queue_director.dart";
import "package:starlink/queue/queue_state.dart";
import "package:starlink/queue/queue_view.dart";
import "package:starlink/queue/sky_stage.dart";
import "package:starlink/queue/tap.dart";
import "package:starlink/sounds.dart";

/// What arrives at a queue and how its link sends, as a value a scene
/// names. A [QueueActor] plays it round after round.
@immutable
sealed class Traffic {
  const Traffic();
}

/// Nothing arrives and nothing is sent.
class Resting extends Traffic {
  const Resting();
}

/// A sender well below what the link carries. A round: one packet arrives,
/// the link sends it straight on, and the rail stays empty for [pause].
class Trickling extends Traffic {
  const Trickling({
    this.tempo = 1,
    this.glide = const Duration(milliseconds: 1400),
    this.pause = const Duration(milliseconds: 1600),
  });

  /// How much faster than normal every move plays.
  final double tempo;

  /// How long a packet takes to glide in at tempo 1.
  final Duration glide;
  final Duration pause;

  @override
  bool operator ==(Object other) =>
      other is Trickling &&
      other.tempo == tempo &&
      other.glide == glide &&
      other.pause == pause;

  @override
  int get hashCode => Object.hash(tempo, glide, pause);
}

/// A sender above what the link carries. Its first round pours packets in,
/// one every [every], until the queue is full; every round after that, the
/// link rests [gap], sends one packet, and one more arrives in its place.
///
/// The link follows the queue's tap: [gap] is the rest at the tap's base
/// rate, shorter as the tap opens, and every move plays that much faster
/// too. A queue without a tap sends as at the base rate. A round whose rest
/// ends while the tap's connection is down ([Tap.isDown]) sends nothing:
/// the full queue holds what it has, and the next round rests again.
///
/// The packets that arrive belong to [flows] in turn, by their number
/// ([QueueState.flowIn]): `[0, 0, 1]` sends one packet in three of flow 1,
/// eight of one flow and then eight of the other take turns.
///
/// Under active queue management the full queue also drops: every
/// [dropEvery]th send, counted from the queue's first, the queue drops
/// the front packet once the round's packet has arrived, and one more
/// arrives in its place.
class Flooding extends Traffic {
  const Flooding({
    this.tempo = 1,
    this.every = const Duration(milliseconds: 280),
    this.glide = const Duration(milliseconds: 650),
    this.gap = const Duration(milliseconds: 300),
    this.pressure = 1,
    this.flows = const [0],
    this.dropEvery,
  }) : assert(dropEvery == null || dropEvery > 0, "drops come every so often");

  /// The flows the arriving packets belong to, in turn.
  final List<int> flows;

  /// How many sends the queue management lets pass for every drop, or
  /// null for a queue that never drops.
  final int? dropEvery;

  /// How much faster than normal every move plays at the tap's base rate.
  final double tempo;
  final Duration every;

  /// How long a packet takes to glide in at tempo 1.
  final Duration glide;
  final Duration gap;

  /// How hard the packets push on the full rail, which swells and breathes
  /// with it: from 0, a rail that stays as it is, to 1.
  final double pressure;

  @override
  bool operator ==(Object other) =>
      other is Flooding &&
      other.tempo == tempo &&
      other.every == every &&
      other.glide == glide &&
      other.gap == gap &&
      other.pressure == pressure &&
      listEquals(other.flows, flows) &&
      other.dropEvery == dropEvery;

  @override
  int get hashCode => Object.hash(
    tempo,
    every,
    glide,
    gap,
    pressure,
    Object.hashAll(flows),
    dropEvery,
  );
}

/// Nothing arrives any more. A round: the link sends the front packet and
/// rests [every]; an empty rail stays as it is.
class Draining extends Traffic {
  const Draining({
    this.tempo = 8,
    this.every = const Duration(milliseconds: 150),
  });

  /// How much faster than normal every move plays.
  final double tempo;
  final Duration every;

  @override
  bool operator ==(Object other) =>
      other is Draining && other.tempo == tempo && other.every == every;

  @override
  int get hashCode => Object.hash(tempo, every);
}

/// A sender above what the link carries, at a queue that has not begun to
/// drop. A round: [surplus] packets arrive, one after the other, and the
/// link sends one. Once the queue holds [until] packets it stays as it is.
class Growing extends Traffic {
  const Growing({
    required this.until,
    this.tempo = 1,
    this.surplus = 4,
    this.glide = const Duration(milliseconds: 650),
  });

  /// The packets in the queue at which nothing arrives any more.
  final int until;

  /// How much faster than normal every move plays.
  final double tempo;

  /// The packets that arrive for every one the link sends.
  final int surplus;

  /// How long a packet takes to glide in at tempo 1.
  final Duration glide;

  @override
  bool operator ==(Object other) =>
      other is Growing &&
      other.until == until &&
      other.tempo == tempo &&
      other.surplus == surplus &&
      other.glide == glide;

  @override
  int get hashCode => Object.hash(until, tempo, surplus, glide);
}

/// A sender above what the link carries, at a queue under active queue
/// management, which drops packets from the front on purpose, more often
/// the fuller the queue is.
///
/// A queue shorter than [low] first fills up to it in one round: packets
/// pour in, one every [every], and one arrival in [stray] costs a drop.
/// Every round after that, two packets arrive and the link sends one, and
/// the queue management drops none while the queue is at [low], one every
/// other round while it fills, and two a round from [high] on until it is
/// back at [low] ([QueueActor.shedding]), so the queue breathes between
/// the two. A queue far above [high] comes down at twice the tempo, with
/// more drops the further above it is.
class Managed extends Traffic {
  const Managed({
    required this.low,
    required this.high,
    this.tempo = 1,
    this.every = const Duration(milliseconds: 280),
    this.glide = const Duration(milliseconds: 650),
    this.stray = 5,
  }) : assert(low < high, "the queue needs room to breathe");

  /// The packets in the queue at which drops stop, and at which they take
  /// over.
  final int low;
  final int high;

  /// How much faster than normal every move plays.
  final double tempo;
  final Duration every;

  /// How long a packet takes to glide in at tempo 1.
  final Duration glide;

  /// While the queue fills up to [low], one arrival in this many costs a
  /// drop.
  final int stray;

  /// The drops of one round at a queue of [packets], which sheds or not
  /// as [shedding] says, in a round after an [odd] or an even number of
  /// sends.
  int drops(int packets, {required bool shedding, required bool odd}) {
    if (shedding) return packets > high + 2 ? 2 + (packets - high) ~/ 4 : 2;
    if (packets <= low) return 0;
    return odd ? 1 : 0;
  }

  @override
  bool operator ==(Object other) =>
      other is Managed &&
      other.low == low &&
      other.high == high &&
      other.tempo == tempo &&
      other.every == every &&
      other.glide == glide &&
      other.stray == stray;

  @override
  int get hashCode => Object.hash(low, high, tempo, every, glide, stray);
}

/// A sender at what the link carries. A round: the link rests [gap], sends
/// one packet, and one arrives in its place, so the queue keeps the length
/// it has and nothing drops.
///
/// The link follows the queue's tap, as under [Flooding]: [gap] is the
/// rest at the tap's base rate, and the moves play faster as the tap
/// opens, up to [quicken] times.
class Steady extends Traffic {
  const Steady({
    this.tempo = 1,
    this.gap = const Duration(milliseconds: 900),
    this.glide = const Duration(milliseconds: 650),
    this.quicken = 1.6,
  });

  /// How much faster than normal every move plays at the tap's base rate.
  final double tempo;
  final Duration gap;

  /// How long a packet takes to glide in at tempo 1.
  final Duration glide;

  /// The most an open tap speeds the moves up.
  final double quicken;

  @override
  bool operator ==(Object other) =>
      other is Steady &&
      other.tempo == tempo &&
      other.gap == gap &&
      other.glide == glide &&
      other.quicken == quicken;

  @override
  int get hashCode => Object.hash(tempo, gap, glide, quicken);
}

/// A sender above what the link carries, at a queue that is full and has
/// to drop. Its first round pours packets in, one every [every], until
/// the queue is full. Every round after that, one more packet arrives and
/// the queue drops as [drop] says: tail drop turns the newcomer away, head
/// drop lets it in and throws the oldest out. The queue rests [hold], the
/// link sends one packet and one arrives in its place, and it rests
/// [lull].
///
/// Both rests give way at once when the traffic changes.
class Overflowing extends Traffic {
  const Overflowing(
    this.drop, {
    this.tempo = 1,
    this.every = const Duration(milliseconds: 280),
    this.pour = const Duration(milliseconds: 650),
    this.glide = const Duration(milliseconds: 900),
    this.hold = const Duration(milliseconds: 1100),
    this.lull = const Duration(milliseconds: 1100),
    this.pressure = 1,
  });

  /// Which packet a full queue drops.
  final DropPolicy drop;

  /// How much faster than normal every move plays.
  final double tempo;
  final Duration every;

  /// How long a packet takes to glide in at tempo 1: while the queue
  /// fills, and once it is full.
  final Duration pour;
  final Duration glide;
  final Duration hold;
  final Duration lull;

  /// How hard the packets push on the full rail, as under [Flooding].
  final double pressure;

  @override
  bool operator ==(Object other) =>
      other is Overflowing &&
      other.drop == drop &&
      other.tempo == tempo &&
      other.every == every &&
      other.pour == pour &&
      other.glide == glide &&
      other.hold == hold &&
      other.lull == lull &&
      other.pressure == pressure;

  @override
  int get hashCode =>
      Object.hash(drop, tempo, every, pour, glide, hold, lull, pressure);
}

/// Several flows sharing one queue, which keeps a [line] of packets.
///
/// The packets that arrive belong to [flows] in turn, by their number
/// ([QueueState.flowIn]), so each flow sends at its own share of the rate.
/// A queue shorter than [line] first fills up to it in one round: packets
/// pour in, one every [every]. Every round after that, 1 + [surplus]
/// packets arrive, the queue rests [gap], the link sends one, and the queue
/// rests [lull]; a [surplus] above 0 pushes the queue to drop.
///
/// What it shows of the sharing:
///
/// * [hops]: with flow queuing, a packet of this flow skips ahead to the
///   front as soon as it has landed, so it leaves next.
/// * [protects]: with drops per flow, the queue management keeps the line
///   at [line] after every send, discarding the oldest packet of another
///   flow than this one. Only when every waiting packet belongs to this
///   flow, because it alone sends faster than the link, does its own front
///   packet go ([QueueState.discard]). Without it the flows share one
///   buffer: a full queue drops its front packet, whoever owns it (head
///   drop, §4.5).
class Sharing extends Traffic {
  const Sharing({
    required this.flows,
    required this.line,
    this.surplus = 0,
    this.hops,
    this.protects,
    this.tempo = 1,
    this.every = const Duration(milliseconds: 280),
    this.glide = const Duration(milliseconds: 650),
    this.gap = const Duration(milliseconds: 150),
    this.lull = Duration.zero,
  });

  /// The flows the arriving packets belong to, in turn.
  final List<int> flows;

  /// The packets the queue holds between two rounds.
  final int line;

  /// The packets that arrive every round beyond the one the link sends.
  final int surplus;

  /// The flow whose packets skip ahead, or null without flow queuing.
  final int? hops;

  /// The flow whose packets the queue management discards only when no
  /// other flow has one waiting, or null for one buffer shared by every
  /// flow.
  final int? protects;

  /// How much faster than normal every move plays.
  final double tempo;
  final Duration every;

  /// How long a packet takes to glide in at tempo 1.
  final Duration glide;
  final Duration gap;
  final Duration lull;

  @override
  bool operator ==(Object other) =>
      other is Sharing &&
      listEquals(other.flows, flows) &&
      other.line == line &&
      other.surplus == surplus &&
      other.hops == hops &&
      other.protects == protects &&
      other.tempo == tempo &&
      other.every == every &&
      other.glide == glide &&
      other.gap == gap &&
      other.lull == lull;

  @override
  int get hashCode => Object.hash(
    Object.hashAll(flows),
    line,
    surplus,
    hops,
    protects,
    tempo,
    every,
    glide,
    gap,
    lull,
  );
}

/// A loss based sender of [flow] that backs off at every drop (CUBIC), at
/// a queue under active queue management: the queue empties, fills and
/// drops, again and again.
///
/// A round is one stretch of that loop, found from the queue alone:
///
/// * An empty queue rests [rest] while the sender grows again, then the
///   sender pours packets in, one every [glide], until it is full.
/// * A full queue rests [hold], then the queue management drops its front
///   packet, and it rests [lull] while the drop reaches the sender.
/// * Any other queue is draining: the sender has backed off, so the link
///   sends one packet and rests [gap].
///
/// The link follows the queue's tap: [gap] is the rest at the tap's base
/// rate and the sends play faster as the tap opens, as under [Flooding].
/// The rests of an empty and a full queue give way at once when the
/// traffic changes.
class Sawtooth extends Traffic {
  const Sawtooth({
    required this.flow,
    this.tempo = 1,
    this.glide = const Duration(milliseconds: 650),
    this.gap = const Duration(milliseconds: 150),
    this.rest = const Duration(milliseconds: 1200),
    this.hold = Duration.zero,
    this.lull = Duration.zero,
  });

  /// The flow the arriving packets belong to.
  final int flow;

  /// How much faster than normal every move plays at the tap's base rate.
  final double tempo;

  /// How long a packet takes to glide in at tempo 1, and how far apart
  /// the packets that fill the queue arrive.
  final Duration glide;
  final Duration gap;
  final Duration rest;
  final Duration hold;
  final Duration lull;

  @override
  bool operator ==(Object other) =>
      other is Sawtooth &&
      other.flow == flow &&
      other.tempo == tempo &&
      other.glide == glide &&
      other.gap == gap &&
      other.rest == rest &&
      other.hold == hold &&
      other.lull == lull;

  @override
  int get hashCode => Object.hash(flow, tempo, glide, gap, rest, hold, lull);
}

/// A burst: far more packets than the queue holds, all at once, while the
/// link sends nothing. A round pours packets in, one every [every], until
/// the queue is full; every round after that one more arrives and the
/// queue drops as [drop] says. Once the queue has taken in its packet
/// numbered [packets], counted from the first it ever got, nothing arrives
/// any more and it stays as it is.
class Bursting extends Traffic {
  const Bursting({
    required this.packets,
    this.drop = DropPolicy.head,
    this.tempo = 1,
    this.every = const Duration(milliseconds: 280),
    this.pour = const Duration(milliseconds: 650),
    this.glide = const Duration(milliseconds: 900),
  });

  /// The number of the last packet of the burst.
  final int packets;

  /// Which packet a full queue drops.
  final DropPolicy drop;

  /// How much faster than normal every move plays.
  final double tempo;
  final Duration every;

  /// How long a packet takes to glide in at tempo 1: while the queue
  /// fills, and once it is full.
  final Duration pour;
  final Duration glide;

  @override
  bool operator ==(Object other) =>
      other is Bursting &&
      other.packets == packets &&
      other.drop == drop &&
      other.tempo == tempo &&
      other.every == every &&
      other.pour == pour &&
      other.glide == glide;

  @override
  int get hashCode => Object.hash(packets, drop, tempo, every, pour, glide);
}

/// A queue that stands in the stage's card: the picture of [stage] at a
/// [RailPlace] in the card's coordinates, its link cut off where the card
/// ends and its rail at the place's [RailPlace.cut], playing its [traffic]
/// by itself.
///
/// Guarantees:
///
/// * It plays one round of its traffic after the other, each move starting
///   exactly where the one before ended, so a talk plays the same at any
///   frame rate.
/// * A change of [traffic] never cuts a move: the round in flight plays to
///   its end, and the next round is of the new traffic. Only the rests of
///   a [Trickling], an [Overflowing] and a [Sawtooth] round, and a queue
///   with nothing to do, give way at once.
/// * The queue carries its traffic from one slide into the next. After a
///   jump, a step back or the end of a slide, which cut the round in
///   flight, it first brings its tiles to rest where the queue says they
///   are, then plays on.
/// * It plays from [traffic], [moving], [shedding], its tap and the queue
///   of [stage] alone, so
///   the same world always plays on the same way.
/// * The stopwatch of [stage] runs for as long as the queue is on stage.
class QueueActor extends PlacedActor<RailPlace> {
  QueueActor(
    super.name,
    this.stage,
    super.place, {
    this.tap,
    PacketColours colours = PacketColours.numbered,
    Actor? parent,
  }) : _fill = Place.fill.inside(parent),
       colours = Signal.constant(colours, debugLabel: "$name colours"),
       traffic = Signal<Traffic>.constant(
         const Resting(),
         debugLabel: "$name traffic",
       ),
       moving = Signal.constant(false, debugLabel: "$name moving"),
       shedding = Signal.constant(false, debugLabel: "$name shedding"),
       super(tween: RailPlace.tween);

  /// The box of the parent it was made in, which it fills.
  final Place _fill;

  @override
  Place box(DerivedSignals signals) => _fill;

  /// The queue's bookkeeping and the tiles it is drawn from.
  final QueueStage stage;

  /// How fast the link drains the queue, drawn along the link, or null
  /// for a plain link.
  final Tap? tap;

  /// How its packets are coloured by the flows they belong to: a look a
  /// scene changes like any other, which every packet follows at once.
  /// Change it with [recolour].
  final Signal<PacketColours> colours;

  /// Blends the colours of every packet to [colours] in [duration].
  Choreographer recolour(
    PacketColours colours,
    Duration duration, {
    Curve curve = Curves.easeInOut,
  }) => SignalTweenChoreographer.constant(
    signal: this.colours,
    end: colours,
    duration: duration,
    builder: PacketColours.tween,
    curve: curve,
  );

  /// The traffic the queue gets. A scene sets it; the queue follows.
  final Signal<Traffic> traffic;

  /// Whether a move of the queue plays: packets on their way in or out.
  /// False while it rests between two moves and while it has nothing to
  /// do. The queue keeps it; a scene only reads it.
  final Signal<bool> moving;

  /// Whether the queue management of a [Managed] queue is bringing it
  /// down: from the round that finds it at [Managed.high] until the round
  /// that finds it back at [Managed.low]. The queue keeps it; a scene only
  /// reads it.
  final Signal<bool> shedding;

  /// The waiting time labels count from the stage's stopwatch. The queue
  /// is its one writer: it runs while the queue is on stage and stops when
  /// the queue leaves.
  @override
  List<ClockSignal> get clocks => [stage.stopwatch];

  /// Whether at least [packets] wait and every one of them has landed.
  bool holds(AnimationRef ref, int packets) =>
      ref.read(stage.queue).packets.length >= packets && !ref.read(moving);

  /// Whether every slot is taken and every packet has landed.
  bool isFull(AnimationRef ref) =>
      ref.read(stage.queue).isFull && !ref.read(moving);

  /// Whether nothing waits and the last packet has left the rail.
  bool isEmpty(AnimationRef ref) =>
      ref.read(stage.queue).packets.isEmpty && !ref.read(moving);

  /// Whether the queue [isEmpty] and the dots of the last packet have left
  /// along the link, so nothing of a packet is left to see.
  bool isClear(AnimationRef ref) =>
      isEmpty(ref) &&
      stage.transmissions.every((transmission) => transmission.isFree(ref));

  /// Whether the queue has dropped at least [packets] since its first, and
  /// the latest of those drops has played out.
  bool hasDropped(AnimationRef ref, int packets) =>
      ref.read(stage.queue).dropped >= packets && !ref.read(moving);

  /// The note of a queue of [packets] ([Sounds.join]): a step for each
  /// packet of a queue of eight, and as high when full however long it is.
  /// A rail that goes on out of sight counts as full at [full] packets.
  int noteOf(int packets, {int? full}) =>
      (packets / (full ?? stage.capacity) * NotedSound.full).round().clamp(
        packets > 0 ? 1 : 0,
        NotedSound.full,
      );

  /// Cues every packet that lands in its slot from now on, for as long as
  /// the queue keeps the traffic it has now: a beat `arrivals/join` in the
  /// scope of [ref] as it touches its slot, on the note of that slot.
  /// Yield it next to the scene; it moves nothing.
  ///
  /// With [note] every flow has a note of its own instead. With [times] it
  /// cues only the first ones, and with [stride] only one in so many, for
  /// a queue that fills too fast to count.
  LoopPerformerFactory cueJoins(
    AnimationRef ref, {
    int Function(int flow)? note,
    int? times,
    int stride = 1,
  }) => _cue(
    ref,
    "arrivals",
    "join",
    times: times,
    stride: stride,
    events: (ref) => [
      for (final (slot, packet) in ref.read(stage.queue).packets.indexed)
        if (_tileOf(ref, packet.id) case final tile?
            when (ref.read(tile.x) - slot).abs() < 0.02)
          (packet.id, note?.call(packet.flow) ?? noteOf(slot + 1)),
    ],
    // The line moves up as the front leaves, by at most a slot or so; only
    // a packet further out is still on its way in.
    before: [
      for (final (slot, packet) in ref.read(stage.queue).packets.indexed)
        if (_tileOf(ref, packet.id) case final tile?
            when ref.read(tile.x) - slot < 1.5)
          packet.id,
    ],
    sound: Sounds.join.on,
  );

  /// Cues the steps a long queue grows by until it holds [full] packets, for
  /// one that fills too fast to count: a beat `growth/step` as it reaches
  /// each next note ([noteOf]).
  LoopPerformerFactory cueSteps(AnimationRef ref, {required int full}) {
    int note() => noteOf(ref.read(stage.queue).packets.length, full: full);
    var reached = note();
    return ref.loopScript("growth", (ref) sync* {
      yield* ref.waitUntil(() => note() > reached);
      reached = note();
      yield ref(
        Beat(
          "step",
          100.ms,
          Choreographer.wait,
          sounds: [Sounds.join.on(reached)],
        ),
      );
    }, times: NotedSound.full - reached);
  }

  /// Cues every packet that leaves through the tap from now on, as
  /// [cueJoins] cues the ones that land: a beat `transmissions/send` as its
  /// dots fly out, on the note of how full the queue was. It sounds [after]
  /// its first dot leaves, clear of the packet that lands at the back at the
  /// same time; a queue whose dots are gone sooner than that takes zero.
  /// [sound] is what a packet that leaves sounds like.
  LoopPerformerFactory cueSends(
    AnimationRef ref, {
    int Function(int flow)? note,
    int? times,
    int stride = 1,
    Duration after = const Duration(milliseconds: 120),
    SoundKind Function(int note)? sound,
  }) => _cue(
    ref,
    "transmissions",
    "send",
    times: times,
    stride: stride,
    after: after,
    // The packets behind it on the rail tell how full the queue was: the
    // next one may be out of the queue already, on its way to the tap.
    events: (ref) => [
      for (final link in stage.transmissions)
        if (ref.read(link.packet) case final packet
            when packet != 0 && ref.read(link.progress) > 0)
          (
            packet,
            note?.call(ref.read(link.flow)) ??
                noteOf(
                  {
                    packet,
                    for (final waiting in ref.read(stage.queue).packets)
                      waiting.id,
                    for (final tile in stage.sprites)
                      if (ref.read(tile.grey) == 0) ref.read(tile.packet),
                  }.where((other) => other >= packet).length,
                ),
          ),
    ],
    sound: sound ?? Sounds.send.on,
  );

  /// Cues every packet the queue drops from now on, as [cueJoins] cues the
  /// ones that land: a beat `drops/fall` as the packet starts to fall, on
  /// the note of how full the queue was, or as it hits the back of a full
  /// queue when that turns it away. [full] is where a long queue counts as
  /// full ([noteOf]), [sound] what a drop sounds like. With [byStep] only
  /// the first drop on each note sounds, so a long queue that shrinks steps
  /// down instead of counting its packets.
  LoopPerformerFactory cueDrops(
    AnimationRef ref, {
    int Function(int flow)? note,
    int? full,
    int? times,
    int stride = 1,
    bool byStep = false,
    SoundKind Function(int note)? sound,
  }) => _cue(
    ref,
    "drops",
    "fall",
    times: times,
    stride: stride,
    events: (ref) => [
      for (final tile in stage.sprites)
        if (ref.read(tile.packet) case final packet
            when packet != 0 && ref.read(tile.grey) > 0)
          if (note?.call(ref.read(tile.flow)) ??
                  noteOf(ref.read(stage.queue).packets.length + 1, full: full)
              case final note)
            (byStep ? note : packet, note),
    ],
    sound: sound ?? Sounds.drop.on,
  );

  /// Cues every packet that skips ahead to the front for as long as the
  /// queue keeps the traffic it has now, for their sounds: each a beat
  /// `hops/hop` in the scope of [ref]. Yield it next to the scene; it moves
  /// nothing.
  LoopPerformerFactory cueHops(AnimationRef ref) => _cue(
    ref,
    "hops",
    "hop",
    after: 150.ms,
    events: (ref) => switch (ref.read(stage.queue).packets) {
      [final front, final next, ...] when front.id > next.id => [(front.id, 0)],
      _ => const [],
    },
    sound: (_) => Sounds.swish,
  );

  PacketSprite? _tileOf(AnimationRef ref, int packet) => stage.sprites
      .where((tile) => ref.read(tile.packet) == packet)
      .firstOrNull;

  /// A beat [beat] for every packet that [events] names, with its note,
  /// and did not name before, until the queue's traffic changes. The packets
  /// of [before] count as named. Rounds never wait for the beat of the one
  /// before, so packets that follow each other closely all sound.
  LoopPerformerFactory _cue(
    AnimationRef ref,
    String name,
    String beat, {
    required List<(int, int)> Function(AnimationRef ref) events,
    required SoundKind Function(int note) sound,
    List<int> before = const [],
    int? times,
    int stride = 1,
    Duration after = Duration.zero,
  }) {
    final playing = ref.read(traffic);
    final seen = {...before, for (final (packet, _) in events(ref)) packet};
    final waiting = <int>[];
    var counted = 0;
    var over = false;
    return ref.loopScript(name, (ref) sync* {
      yield* ref.waitUntil(() {
        over = over || ref.read(traffic) != playing;
        if (over) return false;
        for (final (packet, note) in events(ref)) {
          if (seen.add(packet) && counted++ % stride == 0) waiting.add(note);
        }
        return waiting.isNotEmpty;
      });
      yield ref(
        Beat(
          beat,
          100.ms,
          Choreographer.wait,
          sounds: [sound(waiting.removeAt(0))],
        ).delayed(after),
      );
    }, times: times);
  }

  /// Whether at least [packets] have arrived since its first, and the
  /// latest of them has landed or been turned away.
  bool hasTaken(AnimationRef ref, int packets) =>
      ref.read(stage.queue).nextId > packets && !ref.read(moving);

  /// Whether at most [packets] wait and the latest move has ended.
  bool isDownTo(AnimationRef ref, int packets) =>
      ref.read(stage.queue).packets.length <= packets && !ref.read(moving);

  /// Puts [packets] of [flow] in the queue at once, without a move, for a
  /// queue that comes on stage holding them. The queue must have room for
  /// them.
  void fill(AnimationRef ref, int packets, {int flow = 0}) =>
      QueueDirector(ref, stage).fill(packets, flow: flow);

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) {
      final place = ref.watch(this.place);
      final box = place.box(stage.shown);
      // A cut past the rail's own end shows a shorter rail, which ends at
      // the cut as rounded as its own end. A cut at or before that end
      // hides only what stands left of the rail, such as a packet coming
      // in, so it cuts nothing on the card.
      final short = place.cut > place.railLeft(stage.shown);
      final cut = short ? place.cut : math.min(place.cut, 0.0);
      return ClipRRect(
        borderRadius: BorderRadius.circular(SkyStage.cardRadius),
        // The picture is drawn in a window that starts at the cut.
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: cut,
              top: 0,
              right: 0,
              bottom: 0,
              child: ClipRect(
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fromRect(
                      rect: box.translate(-cut, 0),
                      child: QueueView(
                        stage,
                        tap: tap,
                        colours: ref.watch(colours),
                        railFrom: short ? place.cut - box.left : null,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    },
  );

  @override
  Iterable<Performer> behaviour(AnimationRef ref) sync* {
    final director = QueueDirector(ref, stage);
    bool changedFrom(Traffic traffic) => ref.read(this.traffic) != traffic;
    int arriving(List<int> flows) => ref.read(stage.queue).flowIn(flows);

    // Each step of a move is made when the one before it has ended, as it
    // reads the queue it finds then.
    Iterable<Performer> move(List<Iterable<Performer> Function()> steps) sync* {
      ref.set(moving, true);
      for (final step in steps) {
        yield* step();
      }
      ref.set(moving, false);
    }

    ref.set(stage.stopwatch.speed, 1.0);

    // The move a jump or the end of a slide cut off comes to rest first.
    yield* director.finishSending();
    if (ref.read(moving)) yield* move([director.settle]);

    PerformerFactory? breath;
    while (true) {
      final traffic = ref.read(this.traffic);
      final queue = ref.read(stage.queue);

      // A flooded rail swells and breathes once it is full; any other
      // rail lets go before it plays on.
      final swell = switch (traffic) {
        Flooding(:final pressure) ||
        Overflowing(:final pressure) when queue.isFull => pressure,
        _ => 0.0,
      };
      if (swell > 0) {
        if (breath == null) {
          yield breath = ref.loop(
            "breath",
            () => [
              stage.railPressure(swell, 700.ms, curve: Curves.easeInOutSine),
              stage.railPressure(
                0.4 * swell,
                700.ms,
                curve: Curves.easeInOutSine,
              ),
            ].sequence(),
          );
        }
      } else {
        if (breath case final breathing?) ref.cancel(breathing);
        breath = null;
        if (ref.read(stage.railPressure) > 0) {
          yield* ref(stage.railPressure(0, 400.ms));
        }
      }

      switch (traffic) {
        case Resting():
          yield* ref.waitUntil(() => changedFrom(traffic));
        case Trickling(:final tempo, :final glide, :final pause):
          director.tempo = tempo;
          yield* move([
            if (queue.packets.isEmpty) () => director.arrive(glide: glide),
            director.send,
          ]);
          yield* ref.waitFor(pause, unless: () => changedFrom(traffic));
        case Flooding(
          :final tempo,
          :final every,
          :final glide,
          :final gap,
          :final flows,
        ):
          final width = tap?.width(ref) ?? 1;
          director.tempo = tempo * width;
          if (!queue.isFull) {
            yield* move([
              () => director.pourIn(every: every, glide: glide, flows: flows),
            ]);
          } else {
            yield* director.pause(gap * (1 / width));
            // A link that is down when the rest ends carries nothing.
            if (!(tap?.isDown(ref) ?? false)) {
              final drops = traffic.dropEvery;
              final dropping = drops != null && queue.sent % drops == drops - 1;
              yield* move([
                director.send,
                () => director.arrive(glide: glide, flow: arriving(flows)),
                if (dropping) ...[
                  director.discard,
                  () => director.arrive(glide: glide, flow: arriving(flows)),
                ],
              ]);
            }
          }
        case Sawtooth(:final flow, :final tempo, :final glide):
          bool changed() => changedFrom(traffic);
          final width = tap?.width(ref) ?? 1;
          if (queue.packets.isEmpty) {
            yield* ref.waitFor(traffic.rest, unless: changed);
            if (!changed()) {
              director.tempo = tempo;
              yield* move([
                () =>
                    director.pourIn(every: glide, glide: glide, flows: [flow]),
              ]);
            }
          } else if (queue.isFull) {
            yield* ref.waitFor(traffic.hold, unless: changed);
            if (!changed()) {
              director.tempo = tempo;
              yield* move([director.discard]);
              yield* ref.waitFor(traffic.lull, unless: changed);
            }
          } else {
            director.tempo = tempo * width;
            yield* move([director.send]);
            yield* director.pause(traffic.gap * (1 / width));
          }
        case Sharing(:final line, :final flows, :final tempo, :final glide):
          director.tempo = tempo;
          if (traffic.protects == null && queue.policy != DropPolicy.head) {
            director.policy = DropPolicy.head;
          }
          int waiting() => ref.read(stage.queue).packets.length;
          if (waiting() < line) {
            yield* move([
              () => director.pourWhile(
                () => waiting() < line,
                every: traffic.every,
                glide: glide,
                flows: flows,
              ),
            ]);
          } else {
            final hops = traffic.hops;
            final protects = traffic.protects;
            yield* move([
              for (var packet = 0; packet <= traffic.surplus; packet++) ...[
                () => director.arrive(glide: glide, flow: arriving(flows)),
                if (hops != null) () => director.skipAhead(hops),
              ],
            ]);
            yield* director.pause(traffic.gap);
            yield* move([
              director.send,
              if (protects != null)
                () sync* {
                  while (waiting() > line) {
                    yield* director.discard(sparing: protects);
                  }
                },
            ]);
            yield* director.pause(traffic.lull);
          }
        case Draining(:final tempo, :final every):
          if (queue.packets.isEmpty) {
            yield* ref.waitUntil(() => changedFrom(traffic));
          } else {
            director.tempo = tempo;
            yield* move([director.send]);
            yield* director.pause(every);
          }
        case Growing(:final until, :final tempo, :final surplus, :final glide):
          bool room() => ref.read(stage.queue).packets.length < until;
          if (!room()) {
            yield* ref.waitUntil(() => changedFrom(traffic));
          } else {
            director.tempo = tempo;
            yield* move([
              for (var packet = 0; packet < surplus; packet++)
                () => room() ? director.arrive(glide: glide) : const [],
              () => room() ? director.send() : const [],
            ]);
          }
        case Managed(:final low, :final tempo, :final every, :final glide)
            when queue.packets.length < low:
          director.tempo = tempo;
          yield* move([
            () sync* {
              while (ref.read(stage.queue).packets.length < low) {
                yield SequencePerformerFactory(
                  performers: director.arrive(glide: glide),
                );
                yield* director.pause(every * (1 / tempo));
                final arrived = ref.read(stage.queue).nextId - 1;
                if (arrived % traffic.stray == traffic.stray - 1) {
                  // A drop moves the whole line, so the joins land first.
                  yield* director.pause(950.ms * (1 / tempo));
                  yield* director.discard();
                }
              }
              yield* director.pause(1000.ms * (1 / tempo));
            },
          ]);
        case Managed(:final low, :final high, :final tempo, :final glide):
          final packets = queue.packets.length;
          final sheds =
              packets >= high || (packets > low && ref.read(shedding));
          ref.set(shedding, sheds);
          final drops = traffic.drops(
            packets,
            shedding: sheds,
            odd: queue.sent.isOdd,
          );
          director.tempo = packets > high ? tempo * 2 : tempo;
          yield* move([
            () => director.arrive(glide: glide),
            if (drops >= 1) director.discard,
            director.send,
            () => director.arrive(glide: glide),
            for (var drop = 1; drop < drops; drop++) director.discard,
          ]);
        case Steady(:final tempo, :final gap, :final glide, :final quicken):
          final width = tap?.width(ref) ?? 1;
          director.tempo = tempo * width.clamp(1.0, quicken);
          yield* director.pause(gap * (1 / width));
          yield* move([director.send, () => director.arrive(glide: glide)]);
        case Overflowing(:final drop, :final tempo, :final glide):
          director.tempo = tempo;
          if (queue.policy != drop) director.policy = drop;
          if (!queue.isFull) {
            yield* move([
              () => director.pourIn(every: traffic.every, glide: traffic.pour),
            ]);
          } else {
            bool changed() => changedFrom(traffic);
            yield* move([() => director.arrive(glide: glide)]);
            yield* ref.waitFor(traffic.hold, unless: changed);
            if (!changed()) {
              yield* move([director.send, () => director.arrive(glide: glide)]);
              yield* ref.waitFor(traffic.lull, unless: changed);
            }
          }
        case Bursting(:final packets, :final drop, :final tempo, :final glide):
          bool arriving() => ref.read(stage.queue).nextId <= packets;
          if (!arriving()) {
            yield* ref.waitUntil(() => changedFrom(traffic));
          } else {
            director.tempo = tempo;
            if (queue.policy != drop) director.policy = drop;
            yield* move([
              if (queue.isFull)
                () => director.arrive(glide: glide)
              else
                () => director.pourWhile(
                  arriving,
                  every: traffic.every,
                  glide: traffic.pour,
                ),
            ]);
          }
      }
    }
  }
}
