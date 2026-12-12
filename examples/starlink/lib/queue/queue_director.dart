import "dart:math" as math;

import "package:flutter/foundation.dart" show mapEquals;
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:starlink/queue/queue_state.dart";

/// The signals one packet tile on screen is drawn from.
///
/// Positions are in slots: x 0 is the front slot and grows towards the
/// entrance, y 0 is the rail and grows downwards.
class PacketSprite {
  PacketSprite(String name, int index)
    : packet = Signal.constant(0, debugLabel: "${name}_sprite_${index}_packet"),
      x = Signal.constant(0.0, debugLabel: "${name}_sprite_${index}_x"),
      y = Signal.constant(0.0, debugLabel: "${name}_sprite_${index}_y"),
      opacity = Signal.constant(
        0.0,
        debugLabel: "${name}_sprite_${index}_opacity",
      ),
      stretchX = Signal.constant(1.0, debugLabel: "${name}_sprite_${index}_sx"),
      stretchY = Signal.constant(1.0, debugLabel: "${name}_sprite_${index}_sy"),
      turn = Signal.constant(0.0, debugLabel: "${name}_sprite_${index}_turn"),
      grey = Signal.constant(0.0, debugLabel: "${name}_sprite_${index}_grey"),
      since = Signal.constant(0.0, debugLabel: "${name}_sprite_${index}_since"),
      label = Signal.constant(1.0, debugLabel: "${name}_sprite_${index}_label"),
      flow = Signal.constant(0, debugLabel: "${name}_sprite_${index}_flow");

  /// The number of the packet shown, 0 for a tile that is free.
  final Signal<int> packet;
  final Signal<double> x;
  final Signal<double> y;
  final Signal<double> opacity;
  final Signal<double> stretchX;
  final Signal<double> stretchY;

  /// Rotation in radians.
  final Signal<double> turn;

  /// How far the tile has faded to grey, for a dropped packet.
  final Signal<double> grey;

  /// The [stopwatch] reading when the packet arrived; its label counts up
  /// from there.
  final Signal<double> since;

  /// How visible the tile's own waiting time label is; it hands over to a
  /// [PickupLabel] when the head takes the packet.
  final Signal<double> label;

  /// The flow of the packet shown, which picks its colour (see
  /// [PacketColours]).
  final Signal<int> flow;
}

/// The colour of a packet tile and its dots when the scene picks it, for
/// example by direction or by the flow the packet belongs to: one of the
/// slide's shape colours, lightened towards white by a positive [shade]
/// or deepened towards black by a negative one.
@immutable
class PacketTint {
  const PacketTint(this.shape, {this.shade = 0});

  final int shape;
  final double shade;

  Color of(SlideTheme slide) {
    final color = slide.shape(shape);
    return shade >= 0
        ? Color.lerp(color, Colors.white, shade)!
        : Color.lerp(color, Colors.black, -shade)!;
  }

  @override
  bool operator ==(Object other) =>
      other is PacketTint && other.shape == shape && other.shade == shade;

  @override
  int get hashCode => Object.hash(shape, shade);
}

/// How a queue colours its packets: by the flow each packet belongs to,
/// which is a fact of the packet ([Packet.flow]), while its colour is a
/// look of the queue. A flow without a tint of its own takes [rest], or
/// without that the colour of the packet's number.
///
/// Guarantees:
///
/// * A packet's colour follows from its flow, its number and this value
///   alone, so a change of colours shows on every tile and dot at once,
///   also on packets already queued or on their way out.
/// * [tween] blends two colourings tile by tile, so a change of colours
///   moves like any other look.
@immutable
class PacketColours {
  /// Each flow of [flows] in its tint, every other flow in [rest].
  const PacketColours(this.flows, {this.rest});

  /// Every packet in [tint], whichever flow it belongs to.
  const PacketColours.all(PacketTint tint) : this(const {}, rest: tint);

  /// Every packet in the colour of its number.
  static const numbered = PacketColours({});

  final Map<int, PacketTint> flows;
  final PacketTint? rest;

  /// The colour of the packet numbered [packet] of [flow].
  Color of(SlideTheme slide, {required int flow, required int packet}) =>
      (flows[flow] ?? rest)?.of(slide) ?? slide.shape(packet - 1);

  /// The way from [begin] to [end]: every packet's colour blends from the
  /// one to the other.
  static Tween<PacketColours> tween(PacketColours begin, PacketColours end) =>
      ClosureTween(
        begin: begin,
        end: end,
        closure: (t) => switch (t) {
          <= 0 => begin,
          >= 1 => end,
          _ => _Blend(begin, end, t),
        },
      );

  @override
  bool operator ==(Object other) =>
      other is PacketColours &&
      other is! _Blend &&
      mapEquals(other.flows, flows) &&
      other.rest == rest;

  @override
  int get hashCode => Object.hash(
    Object.hashAllUnordered([
      for (final MapEntry(:key, :value) in flows.entries)
        Object.hash(key, value),
    ]),
    rest,
  );
}

/// [from] [t] of the way to [to].
class _Blend extends PacketColours {
  const _Blend(this.from, this.to, this.t) : super(const {});

  final PacketColours from;
  final PacketColours to;
  final double t;

  @override
  Color of(SlideTheme slide, {required int flow, required int packet}) =>
      Color.lerp(
        from.of(slide, flow: flow, packet: packet),
        to.of(slide, flow: flow, packet: packet),
        t,
      )!;

  @override
  bool operator ==(Object other) =>
      other is _Blend && other.from == from && other.to == to && other.t == t;

  @override
  int get hashCode => Object.hash(from, to, t);
}

/// A sent packet travelling along the link as dots.
class Transmission {
  Transmission(String name, int index)
    : packet = Signal.constant(
        0,
        debugLabel: "${name}_transmission_${index}_packet",
      ),
      progress = Signal.constant(
        1.0,
        debugLabel: "${name}_transmission_${index}_p",
      ),
      flow = Signal.constant(
        0,
        debugLabel: "${name}_transmission_${index}_flow",
      );

  final Signal<int> packet;

  /// The flow of the packet whose dots these are, which picks their colour.
  final Signal<int> flow;

  /// From 0 as the first dot leaves the head to 1 once the last one has
  /// left the screen.
  final Signal<double> progress;

  bool isFree(AnimationRef ref) =>
      ref.read(packet) == 0 || ref.read(progress) >= 1;
}

/// The final waiting time of a packet the head picked up, left behind
/// where it was picked up while it rises and fades.
class PickupLabel {
  PickupLabel(String name, int index)
    : seconds = Signal.constant(
        0.0,
        debugLabel: "${name}_pickup_${index}_seconds",
      ),
      x = Signal.constant(0.0, debugLabel: "${name}_pickup_${index}_x"),
      lift = Signal.constant(0.0, debugLabel: "${name}_pickup_${index}_lift"),
      opacity = Signal.constant(
        0.0,
        debugLabel: "${name}_pickup_${index}_opacity",
      );

  final Signal<double> seconds;

  /// Where it was picked up, in slots.
  final Signal<double> x;

  /// How far it has risen, in slots.
  final Signal<double> lift;
  final Signal<double> opacity;
}

/// One queue of the deck as signals: its bookkeeping, and what it is drawn
/// from (its tiles, the dots on its link and its labels).
///
/// A lesson declares one per queue it shows and hands it to both the
/// [QueueDirector] that moves it and the view that draws it. Everything the
/// queue is lives here, so it carries over from one slide to the next and
/// comes back with a jump or a step back.
class QueueStage {
  QueueStage(
    this.name, {
    this.capacity = 8,
    this.unit = 1,
    this.numbered = true,
    double arrivalGap = 1,
    int? shown,
  }) : assert(shown == null || shown <= capacity, "shown exceeds capacity"),
       shown = shown ?? capacity,
       sprites = List.generate(
         2 * math.min(capacity, 2 * (shown ?? capacity)),
         (i) => PacketSprite(name, i),
       ),
       transmissions = List.generate(6, (i) => Transmission(name, i)),
       pickupLabels = List.generate(2, (i) => PickupLabel(name, i)),
       stopwatch = ClockSignal(debugLabel: "${name}_stopwatch"),
       waitLabels = Signal.constant(0.0, debugLabel: "${name}_wait_labels"),
       pickedUp = Signal<List<double>>.constant(
         const [],
         debugLabel: "${name}_picked_up",
       ),
       railPressure = Signal.constant(0.0, debugLabel: "${name}_pressure"),
       queue = Signal.constant(
         QueueState(capacity: capacity, arrivalGap: arrivalGap),
         debugLabel: "${name}_queue",
       ),
       chartClock = Signal.constant(0.0, debugLabel: "${name}_chart_clock");

  /// Names the signals, for debugging.
  final String name;

  /// The slots on the rail.
  final int capacity;

  /// How many real packets one tile stands for.
  final int unit;

  /// Whether tiles show their packet's number; a zoomed out queue, whose
  /// tiles stand for many packets each, leaves the numbers off.
  final bool numbered;

  /// The front slots the rail shows; the slots behind them are there for
  /// the queue but off the picture. A rail that shows fewer than its
  /// [capacity] fades out towards its far end instead of closing, and so
  /// do the tiles queued there, so the queue clearly goes on.
  ///
  /// Such a stage keeps tiles for a queue up to twice as long as it shows,
  /// and the director throws once a scene needs more.
  final int shown;

  /// Whether the queue goes on past the slots the rail [shown].
  bool get continues => shown < capacity;

  final List<PacketSprite> sprites;
  final List<Transmission> transmissions;
  final List<PickupLabel> pickupLabels;

  /// Presentation seconds, which the waiting time labels count from. A
  /// scene runs it by setting its speed.
  final ClockSignal stopwatch;

  /// How visible the waiting time labels are.
  final Signal<double> waitLabels;

  /// The waiting time each sent packet's label froze at as the head picked
  /// it up, in [stopwatch] seconds, oldest first: what the audience read
  /// as each packet left. The director appends to it; a scene only reads
  /// it.
  final Signal<List<double>> pickedUp;

  /// How hard packets push on a full rail, which makes it swell.
  final Signal<double> railPressure;

  /// The bookkeeping of the queue: who waits in it, its history and its
  /// clock. A tile shows the queued packet whose number it carries, and a
  /// tile with the number of a packet that is no longer queued is playing
  /// that packet's way out.
  final Signal<QueueState> queue;

  /// The queue clock as the chart shows it: it glides after the queue's
  /// clock, so the lines grow smoothly instead of jumping.
  final Signal<double> chartClock;
}

/// Where the head takes a packet in, in slots.
const headSlot = -1.6;

/// The beat a packet spends in the head before its dots leave.
const _sendBeat = Duration(milliseconds: 400);
const _transmit = Duration(milliseconds: 1200);

/// How long the squash of a landing packet takes.
const _landing = Duration(milliseconds: 290);

/// Changes the queue of a [QueueStage] and shows every change with hand
/// made choreography.
///
/// The queue and its tiles are the stage's signals; the director keeps no
/// bookkeeping of its own, so any scene can make one for a stage and carry
/// on with the queue as the scene before left it. Before showing a change
/// it checks that the tiles still match the queue and throws when they do
/// not, so a broken scene fails at once instead of animating nonsense.
class QueueDirector {
  QueueDirector(this.ref, this.stage, {this.tempo = 1});

  final AnimationRef ref;
  final QueueStage stage;

  /// The queue as it is now.
  QueueState get state => ref.read(stage.queue);

  /// What a full queue does with a newcomer from now on.
  DropPolicy? get policy => state.policy;
  set policy(DropPolicy policy) =>
      ref.update(stage.queue, (queue) => queue.withPolicy(policy));

  /// Queue seconds between two arrivals from now on.
  double get arrivalGap => state.arrivalGap;
  set arrivalGap(double gap) =>
      ref.update(stage.queue, (queue) => queue.withArrivalGap(gap));

  /// How much faster than normal every move plays, for a burst; the
  /// script may change it between moves.
  double tempo;

  /// Called with every change to the queue, as soon as its tiles are
  /// booked, for pictures that follow the queue besides its tiles.
  void Function(Change change)? onChange;

  Duration _ms(int milliseconds) =>
      Duration(microseconds: (milliseconds * 1000 / tempo).round());

  /// The glide of the chart clock still running, a move in flight and not
  /// part of the queue.
  PerformerFactory? _chartGlide;

  int get capacity => stage.capacity;

  /// Applies [operation] to the queue and returns what it did.
  Change _apply((QueueState, Change) Function(QueueState queue) operation) {
    final (next, change) = operation(state);
    ref.set(stage.queue, next);
    return change;
  }

  /// Where a new packet comes in: just behind the slots the rail shows, or
  /// behind the queue where it runs on past them.
  double get _spawn => math.max(stage.shown, state.packets.length) + 2.4;

  /// Where a packet stops when it bounces off the back of a full rail.
  double get _backWall => capacity.toDouble();

  /// Fills the queue with [count] packets of [flow] without animation.
  void fill(int count, {int flow = 0}) {
    for (var packet = 0; packet < count; packet++) {
      final change = _apply((queue) => queue.arrive(flow: flow));
      if (change is! Joined) {
        throw StateError("Filling met a full queue: $change");
      }
      final tile = _entering(change.packet);
      ref
        ..set(tile.x, _slot(change.slot))
        ..set(tile.opacity, 1.0);
    }
    ref.set(stage.chartClock, state.now);
  }

  /// A packet of [flow] arrives and is shown joining, bouncing or pushing.
  Iterable<Performer> arrive({
    Duration glide = const Duration(milliseconds: 900),
    int flow = 0,
  }) => _show(_apply((queue) => queue.arrive(flow: flow)), glide * (1 / tempo));

  /// Flow queuing lets the oldest waiting packet of [flow] skip ahead: it
  /// hops over the packets in front of it on a low arc and lands in the
  /// front slot while they each move back one. Nothing moves when that
  /// packet is already at the front or the flow has none queued.
  ///
  /// It moves the whole line, so nothing else may move the line while it
  /// plays.
  Iterable<Performer> skipAhead(int flow) =>
      _show(_apply((queue) => queue.skipAhead(flow)), Duration.zero);

  Iterable<Performer> _skip(Packet packet, int from) sync* {
    final tile = _tile(packet);
    final hop = _ms(850);
    final height = -0.75 - 0.08 * from;
    yield* ref(
      [
        tile.x(0, hop, curve: Curves.easeInOutCubic),
        [
          tile.y(height, hop * 0.5, curve: Curves.easeOutCubic),
          tile.y(0, hop * 0.5, curve: Curves.easeInCubic),
        ].sequence(),
        _moveUp(except: packet).delayed(_ms(250)),
      ].all(),
    );
    yield* ref(_land(tile));
  }

  /// How long a sent packet's dots take to leave along the link, from the
  /// moment the head has it.
  Duration get transmitTime => (_sendBeat + _transmit) * (1 / tempo);

  /// Packets arrive until every slot is taken, for a step that must open
  /// on a full rail even when the loop before it stopped just after a send.
  Iterable<Performer> refill() => pourIn();

  /// Packets stream in until every slot is taken, each starting [every]
  /// after the one before so their glides overlap, and returns once the
  /// last has landed. Each belongs to the flow [flows] gives its number
  /// ([QueueState.flowIn]).
  ///
  /// Only joins may overlap: a push or a send moves the whole line, so
  /// this stops before the queue is full enough for either.
  Iterable<Performer> pourIn({
    Duration every = const Duration(milliseconds: 280),
    Duration glide = const Duration(milliseconds: 650),
    List<int> flows = const [0],
  }) => pourWhile(() => true, every: every, glide: glide, flows: flows);

  /// Packets stream in as [pourIn] lets them, for as long as [goesOn] holds
  /// and a slot is free; [goesOn] is asked before every packet.
  Iterable<Performer> pourWhile(
    bool Function() goesOn, {
    Duration every = const Duration(milliseconds: 280),
    Duration glide = const Duration(milliseconds: 650),
    List<int> flows = const [0],
  }) sync* {
    while (!state.isFull && goesOn()) {
      yield SequencePerformerFactory(
        performers: arrive(glide: glide, flow: state.flowIn(flows)),
      );
      yield* ref.waitFor(every * (1 / tempo));
    }
    yield* ref.waitFor((glide + _landing) * (1 / tempo));
  }

  /// The front packet is taken off and sent, if there is one.
  Iterable<Performer> send() =>
      _show(_apply((queue) => queue.send()), Duration.zero);

  /// Active queue management drops a packet, if there is one: the front
  /// packet, or with [sparing] the oldest of another flow
  /// ([QueueState.discard]). It tips off the rail and falls away grey, as a
  /// head drop does, while the packets behind it move up.
  Iterable<Performer> discard({int? sparing}) =>
      _show(_apply((queue) => queue.discard(sparing: sparing)), Duration.zero);

  Iterable<Performer> _discard(Packet packet, int slot) sync* {
    final tile = _tile(packet);
    yield* ref(
      [
        tile.label(0, _ms(200)),
        tile.turn(-0.3, _ms(300), curve: Curves.easeOut),
        tile.y(-0.12, _ms(300), curve: Curves.easeOut),
      ].all(),
    );
    yield* ref(
      [
        tile.y(2.6, _ms(900), curve: Curves.easeInQuad),
        tile.x(_slot(slot) - 0.5, _ms(900), curve: Curves.easeOut),
        tile.turn(1.1, _ms(900), curve: Curves.easeIn),
        tile.opacity(0, _ms(900), curve: Curves.easeInCubic),
        tile.grey(1, _ms(400)),
        _moveUp().delayed(_ms(150)),
      ].all(),
    );
    _release(packet, tile);
  }

  /// Waits [duration] of presentation time; the queue clock only moves
  /// with arrivals and sends.
  Iterable<Performer> pause(Duration duration) => ref.waitFor(duration);

  /// Glides every tile to where the queue says its packet is and clears
  /// the tiles of packets that are gone, for the start of a step after the
  /// moves before it were cut off somewhere in the middle: by a loop that
  /// was cancelled, or by the slide before ending.
  Iterable<Performer> settle() sync* {
    final queued = {for (final packet in state.packets) packet.id};
    for (final tile in stage.sprites) {
      if (queued.contains(ref.read(tile.packet))) continue;
      ref
        ..set(tile.packet, 0)
        ..set(tile.opacity, 0.0);
    }
    _checkTiles();
    yield* ref(
      [
        for (final (slot, packet) in state.packets.indexed)
          ..._rest(_tile(packet), _slot(slot)),
      ].all(),
    );
  }

  /// Lets the dots that were cut off on the link travel on to its end at
  /// their own pace, next to whatever the script does after it. Cancelling
  /// a loop also cancels the dots it was sending, and so does the end of a
  /// slide.
  Iterable<Performer> finishSending() sync* {
    for (final transmission in stage.transmissions) {
      // A packet cut off before its first dot left is in flight as well.
      if (transmission.isFree(ref)) continue;
      final progress = ref.read(transmission.progress);
      yield SequencePerformerFactory(
        performers: ref(
          transmission.progress(
            1,
            Duration(milliseconds: (900 * (1 - progress)).round()),
            curve: Curves.linear,
          ),
        ),
      );
    }
  }

  List<Choreographer> _rest(PacketSprite tile, double x) => [
    tile.x(x, _ms(300)),
    tile.y(0, _ms(300)),
    tile.turn(0, _ms(300)),
    tile.opacity(1, _ms(300)),
    tile.stretchX(1, _ms(300)),
    tile.stretchY(1, _ms(300)),
    tile.grey(0, _ms(300)),
    tile.label(1, _ms(300)),
  ];

  /// Gives the packets of [change] their tiles at once, so tiles and queue
  /// agree even when the motion is cancelled before it starts, and returns
  /// that motion.
  Iterable<Performer> _show(Change change, Duration glide) {
    _checkTiles(change);
    if (change.arriving case final packet?) _entering(packet);
    onChange?.call(change);
    if (change case Bounced(:final packet)) {
      // A turned away packet never waits, so it has no time to show.
      ref.set(_entering(packet).label, 0.0);
    }
    return _motion(change, glide, _glideChart());
  }

  Iterable<Performer> _motion(
    Change change,
    Duration glide,
    PerformerFactory? chart,
  ) sync* {
    if (chart != null) yield chart;
    switch (change) {
      case Unchanged():
        return;
      case Joined(:final packet, :final slot):
        yield* ref(_enter(packet, _slot(slot), glide));
      case Bounced(:final packet):
        yield* _bounce(packet, glide);
      case Pushed(:final packet, :final slot, :final dropped):
        yield* _push(packet, slot, dropped, glide);
      case Sent(:final packet):
        yield* _send(packet);
      case Discarded(:final packet, :final slot):
        yield* _discard(packet, slot);
      case Skipped(:final packet, :final from):
        yield* _skip(packet, from);
    }
  }

  /// Glides [packet] in from the entrance and lands it at [x] with a small
  /// squash.
  Choreographer _enter(Packet packet, double x, Duration glide) {
    final tile = _tile(packet);
    return [
      [
        tile.x(x, glide, curve: Curves.easeInOutCubic),
        tile.opacity(1, _ms(250)),
      ].all(),
      _land(tile),
    ].sequence();
  }

  Choreographer _land(PacketSprite tile) => [
    [
      tile.stretchX(1.07, _ms(110), curve: Curves.easeOut),
      tile.stretchY(0.9, _ms(110), curve: Curves.easeOut),
    ].all(),
    [tile.stretchX(1, _ms(180)), tile.stretchY(1, _ms(180))].all(),
  ].sequence();

  Iterable<Performer> _bounce(Packet packet, Duration glide) sync* {
    final tile = _tile(packet);
    yield* ref(
      [
        tile.x(_backWall, glide * 0.7, curve: Curves.easeInCubic),
        tile.opacity(1, _ms(250)),
      ].all(),
    );
    yield* ref(
      [
        tile.x(_backWall + 1.4, _ms(950), curve: Curves.easeOutCubic),
        tile.y(2.6, _ms(950), curve: Curves.easeInQuad),
        tile.turn(-1.1, _ms(950), curve: Curves.easeIn),
        tile.opacity(0, _ms(950), curve: Curves.easeInCubic),
        tile.grey(1, _ms(400)),
      ].all(),
    );
    _release(packet, tile);
  }

  Iterable<Performer> _push(
    Packet packet,
    int slot,
    Packet dropped,
    Duration glide,
  ) sync* {
    final front = _tile(dropped);
    yield* ref(
      [
        front.label(0, _ms(200)),
        front.turn(-0.3, _ms(300), curve: Curves.easeOut),
        front.y(-0.12, _ms(300), curve: Curves.easeOut),
      ].all(),
    );
    yield* ref(
      [
        front.y(2.6, _ms(900), curve: Curves.easeInQuad),
        front.x(-0.5, _ms(900), curve: Curves.easeOut),
        front.turn(1.1, _ms(900), curve: Curves.easeIn),
        front.opacity(0, _ms(900), curve: Curves.easeInCubic),
        front.grey(1, _ms(400)),
        _moveUp(except: packet).delayed(_ms(150)),
        _enter(packet, _slot(slot), glide).delayed(_ms(150)),
      ].all(),
    );
    _release(dropped, front);
  }

  Iterable<Performer> _send(Packet packet) sync* {
    final tile = _tile(packet);
    yield _pickUpLabel(tile);
    yield* ref(
      [
        tile.x(headSlot, _ms(650), curve: Curves.easeInOutCubic),
        _moveUp().delayed(_ms(200)),
      ].all(),
    );
    ref.set(tile.opacity, 0.0);
    _release(packet, tile);

    final transmission = stage.transmissions.firstWhere(
      (transmission) => transmission.isFree(ref),
      orElse: () => throw StateError(
        "Packet ${packet.id} is sent while every transmission is in flight",
      ),
    );
    ref
      ..set(transmission.packet, packet.id)
      ..set(transmission.flow, ref.read(tile.flow))
      ..set(transmission.progress, 0.0);
    yield SequencePerformerFactory(
      performers: ref(
        transmission
            .progress(1, _transmit * (1 / tempo), curve: Curves.linear)
            .delayed(_sendBeat * (1 / tempo)),
      ),
    );
  }

  /// Freezes the waiting time of the packet on [tile] where the head picks
  /// it up, and lets that final time rise and fade there while the tile
  /// moves on without it.
  PerformerFactory _pickUpLabel(PacketSprite tile) {
    // The labels take turns, one per packet sent.
    final label =
        stage.pickupLabels[(state.sent - 1) % stage.pickupLabels.length];
    final seconds = ref.read(stage.stopwatch) - ref.read(tile.since);
    ref
      ..set(label.seconds, seconds)
      ..set(
        stage.pickedUp,
        List<double>.unmodifiable([...ref.read(stage.pickedUp), seconds]),
      )
      ..set(label.x, ref.read(tile.x))
      ..set(label.lift, 0.0)
      ..set(label.opacity, 1.0)
      ..set(tile.label, 0.0);
    return SequencePerformerFactory(
      performers: ref(
        [
          label.lift(0.7, _ms(900), curve: Curves.easeOutCubic),
          label.opacity(0, _ms(450), curve: Curves.easeIn).delayed(_ms(450)),
        ].all(),
      ),
    );
  }

  /// Every queued packet moves to its slot.
  Choreographer _moveUp({Packet? except}) => [
    for (final (slot, packet) in state.packets.indexed)
      if (packet != except) _tile(packet).x(_slot(slot), _ms(550)),
  ].all();

  /// Lets the chart clock glide to the queue's clock, ending the glide
  /// still running from the change before.
  PerformerFactory? _glideChart() {
    final running = _chartGlide;
    if (running != null) ref.cancel(running);
    final now = state.now;
    if (ref.read(stage.chartClock) == now) return null;
    return _chartGlide = SequencePerformerFactory(
      performers: ref(stage.chartClock(now, _ms(700), curve: Curves.easeOut)),
    );
  }

  /// The tile that shows [packet]; throws when it has none.
  PacketSprite _tile(Packet packet) => stage.sprites.firstWhere(
    (tile) => ref.read(tile.packet) == packet.id,
    orElse: () => throw StateError("$packet has no tile"),
  );

  /// The tile for [packet], a free one set up at the entrance when the
  /// packet is new.
  PacketSprite _entering(Packet packet) {
    for (final tile in stage.sprites) {
      if (ref.read(tile.packet) == packet.id) return tile;
    }
    final tile = stage.sprites.firstWhere(
      (tile) => ref.read(tile.packet) == 0,
      orElse: () => throw StateError("No free tile for $packet"),
    );
    ref
      ..set(tile.packet, packet.id)
      ..set(tile.x, _spawn)
      ..set(tile.y, 0.0)
      ..set(tile.opacity, 0.0)
      ..set(tile.turn, 0.0)
      ..set(tile.grey, 0.0)
      ..set(tile.stretchX, 1.0)
      ..set(tile.stretchY, 1.0)
      ..set(tile.since, ref.read(stage.stopwatch))
      ..set(tile.label, 1.0)
      ..set(tile.flow, packet.flow);
    return tile;
  }

  /// Frees [tile] once [packet] has played its way out on it, unless the
  /// tile was cleared meanwhile and shows another packet by now.
  void _release(Packet packet, PacketSprite tile) {
    if (ref.read(tile.packet) == packet.id) ref.set(tile.packet, 0);
  }

  /// Where [slot] rests on the rail; throws for a slot the rail lacks.
  double _slot(int slot) {
    if (slot < 0 || slot >= capacity) {
      throw StateError("Slot $slot is outside a rail of $capacity slots");
    }
    return slot.toDouble();
  }

  /// Checks that the tiles match the queue as [change] left it: no two
  /// tiles show the same packet, and every queued packet but the one
  /// arriving has a tile.
  void _checkTiles([Change change = const Unchanged()]) {
    final shown = <int>{};
    for (final tile in stage.sprites) {
      final id = ref.read(tile.packet);
      if (id != 0 && !shown.add(id)) {
        throw StateError("Packet $id is shown by two tiles");
      }
    }
    for (final packet in state.packets) {
      if (packet != change.arriving && !shown.contains(packet.id)) {
        throw StateError("$packet is queued but has no tile");
      }
    }
  }
}

extension on Change {
  /// The packet this change brings in, which has no tile yet.
  Packet? get arriving => switch (this) {
    Joined(:final packet) || Pushed(:final packet) => packet,
    Bounced() || Sent() || Discarded() || Skipped() || Unchanged() => null,
  };
}
