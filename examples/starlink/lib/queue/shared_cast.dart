/// The cast of scene 11, how flows share the queue: the flows and their
/// colours, the smaller upload queue that joins on the grown card, the
/// names of the flows under each rail, the plane below the card with the
/// streams to its seats, and the poses they stand in on the stage scene 10
/// leaves.
///
/// A queue shared by several flows names which flow each packet belongs
/// to in its traffic; how a flow looks is the queue's [QueueActor.colours]:
///
/// ```dart
/// ref
///   ..set(reconfigQueue.colours, sharedDownColours)
///   ..set(reconfigQueue.traffic, const Flooding(flows: [bigFlow, callFlow]));
/// yield* ref(reconfigQueue.recolour(PacketColours.numbered, 900.ms));
/// ```
library;

import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/style.dart";
import "package:starlink/burst/rail_zoom.dart";
import "package:starlink/queue/queue_actor.dart";
import "package:starlink/queue/queue_director.dart";
import "package:starlink/queue/reconfig_cast.dart";
import "package:starlink/queue/reconfiguration.dart";
import "package:starlink/queue/sky_cast.dart";
import "package:starlink/queue/sky_stage.dart";
import "package:starlink/sky/flight_art.dart";

/// The flows: the big download (or upload) and the smaller one. In the
/// first steps they are the two connections that take turns.
const bigFlow = 0;
const callFlow = 1;

/// The big flow keeps scene 10's colour on the download and the upload
/// colour on the upload; the smaller flow is green on both, so the two
/// flows never look alike.
const _bigDown = PacketTint(0);
const _callDown = PacketTint(2);
const _bigUp = PacketTint(4);
const _callUp = PacketTint(2);

/// The download queue's colours while it is shared by two flows.
const sharedDownColours = PacketColours({
  bigFlow: _bigDown,
  callFlow: _callDown,
});

/// Where the scene's parts sit, in sky canvas units.
abstract final class SharedAt {
  /// The card once it has narrowed, clear of the question cards, and its
  /// queue with the rail on the same line as before.
  static const card = Rect.fromLTWH(440, 250, 1090, 370);
  static const queue = Rect.fromLTWH(470, 366.5, 1040, 208);

  /// The flows' names under the download rail.
  static const names = Offset(470, 556);

  /// The upload queue's size next to the download queue's, how far below
  /// the download rail it stands beyond touching it, and how much the card
  /// grows to hold it.
  static const upScale = 0.6;
  static const upGap = 80.0;
  static const upGrowth = SkyStage.second + upGap;

  /// The plane below the card: its centre and how many sky units one plane
  /// unit takes, and how far below its place it starts its rise.
  static const plane = Offset(1000, 905);
  static const planeScale = 1.7;
  static const planeRise = 240.0;

  /// The radome on the plane's roof, in the plane's own units.
  static const radome = Offset(40, -30);
}

/// The smaller upload queue that joins on the grown card: below the
/// download queue, flush with its right edge, in the upload colours.
final sharedUplink = QueueStage("sq_ul", numbered: false);
final sharedUpQueue = QueueActor(
  "shared upload queue",
  sharedUplink,
  _upPlace,
  colours: const PacketColours({bigFlow: _bigUp, callFlow: _callUp}),
  parent: skyCard,
);

/// The box of the upload queue's picture on the canvas, with the stage at
/// rest.
final _upBox = Rect.fromLTWH(
  SharedAt.queue.right - SharedAt.queue.width * SharedAt.upScale,
  SharedAt.queue.top + SharedAt.queue.height * 0.62 + SharedAt.upGap,
  SharedAt.queue.width * SharedAt.upScale,
  SharedAt.queue.height * SharedAt.upScale,
);
final _upRail = RailPlace.ofBox(_upBox, 8);
final _upPlace = _upRail.on(SharedAt.card);

/// How far below its place everything of the upload queue comes in from
/// and leaves to.
const _upDrop = Offset(0, 40);

/// The two connections that take turns, by name under the download rail,
/// each with a tile of its colour.
final sharedTurnNames = _names(
  "connection names",
  const _Names(
    big: (_bigDown, "connection 1", ""),
    call: (_callDown, "connection 2", ""),
  ),
);

/// The download and the smaller flow under the download rail, with the
/// paper's delays for them.
final sharedFlowNames = _names(
  "flow names",
  const _Names(
    big: (_bigDown, "download", "77 ms"),
    call: (_callDown, "smaller flow", "12 ms"),
    delays: true,
  ),
);

/// The upload and the smaller flow under the upload rail. The paper gives
/// no delays for the upload flows, only that the smaller one's stays low
/// within its fair share.
final sharedUpNames = _names(
  "upload flow names",
  const _Names(
    big: (_bigUp, "upload", ""),
    call: (_callUp, "smaller flow", ""),
  ),
  place: _upNamesAt,
);

/// How far the delays of [sharedFlowNames] have faded in.
final sharedDelays = Signal.constant(0.0, debugLabel: "sq_delays");

/// The names of the upload queue beside its rail.
final _upLabel = LabelPlace(
  // The middle of a line of the caption's height, 18 above the rail.
  Offset(SkyStage.label.dx, _upRail.head.dy - 18 + 26 * 1.25 / 2),
  heading: 0,
).on(SharedAt.card);

/// The room a row of names takes at its normal size, which it fills from
/// its top left corner.
const _namesRoom = Size(900, 48);

/// A row of names with its top left corner at [at] on the canvas, with the
/// stage at rest, drawn [scale] times as large, in the card's coordinates.
Place _namesAt(Offset at, double scale) =>
    Place.rect((at - SharedAt.card.topLeft) & (_namesRoom * scale));

/// The flows' names under the download rail at rest, and on the stage
/// zoomed in on that queue.
final _namesRest = _namesAt(SharedAt.names, 1);
final _namesZoomed = Place.rect(
  (SkyZoom.names - SkyZoom.card.topLeft) & (_namesRoom * SkyZoom.namesScale),
);

/// Every place of a row of names is [_namesRoom] scaled, so its box has the
/// room's aspect and the fit fills it from corner to corner.
BoxActor _names(String name, _Names names, {Place? place}) => BoxActor(
  name,
  place ?? _namesZoomed,
  (context) => SizedBox.fromSize(
    size: _namesRoom,
    child: Align(alignment: Alignment.topLeft, child: names),
  ),
  fit: BoxFit.contain,
  parent: skyCard,
);

/// How far the dots of [sharedSeatStreams] have flowed, a unit a second at
/// full speed.
final sharedSeatFlow = ClockSignal(debugLabel: "sq_seat_flow");

/// The plane's own seconds, which it bobs to.
final sharedPlaneSway = ClockSignal(debugLabel: "sq_plane_sway");

/// How far the plane's nose turns from level, in radians: negative climbs.
final sharedPlaneTilt = Signal.constant(0.0, debugLabel: "sq_plane_tilt");

/// How far the plane's name shows below it, and how far it bobs as in
/// scene 2's flight, from 0 to 1.
final sharedPlaneName = Signal.constant(0.0, debugLabel: "sq_plane_name");
final sharedPlaneBob = Signal.constant(0.0, debugLabel: "sq_plane_bob");

/// How the streams to the plane's seats flow, as a value a scene names.
/// [sharedSeatStreams] plays it.
@immutable
sealed class SeatFeed {
  const SeatFeed();
}

/// The streams flow at full speed.
class Streaming extends SeatFeed {
  const Streaming();
}

/// The streams flow as fast as the reconfigured link delivers at the
/// second Starlink's clock shows ([ReconfiguredLink.received]), at full
/// speed at [full] Mbps, so they stall while the connection breaks.
class Delivered extends SeatFeed {
  const Delivered({this.full = 340});

  final double full;

  @override
  bool operator ==(Object other) => other is Delivered && other.full == full;

  @override
  int get hashCode => full.hashCode;
}

/// How the streams to the plane's seats flow. A scene sets it; the streams
/// follow.
final sharedSeatFeed = Signal<SeatFeed>.constant(
  const Streaming(),
  debugLabel: "sq_seat_feed",
);

/// How far the plane reaches either side of its centre, in its own units:
/// its nose with its outline is 216 from it, also as the plane tilts.
const _planeReach = 220.0;

/// The box the plane stands in, around its centre: room for the plane
/// and for its name below it, on the sky canvas: the box of
/// [sharedPlaneAt].
final sharedPlaneBox = Rect.fromCenter(
  center: SharedAt.plane,
  width: 2 * _planeReach * SharedAt.planeScale,
  height: 420,
);

/// The plane of scene 2 below the card, drawn as large as its box:
/// [SharedAt.planeScale] in a box the size of [sharedPlaneAt]. Its box
/// holds all it draws, its name too, as far as it tilts in these scenes
/// and as far as it bobs.
///
/// Guarantees:
///
/// * It is the one writer of [sharedPlaneSway]: the plane's seconds run for
///   as long as it is on stage.
final sharedPlane = BoxActor(
  "plane",
  sharedPlaneAt,
  (context) => const _Plane(),
  clocks: [sharedPlaneSway],
  behaviour: (ref) sync* {
    ref.set(sharedPlaneSway.speed, 1.0);
  },
);

/// The streams from the end of [reconfigQueue]'s link to every seat of
/// [sharedPlane]: one link down to the radome on the plane's roof, then
/// each seat's own short arc over the roof to its window, with dots
/// flowing along them as [sharedSeatFeed] says.
///
/// It stands where the streams run, so a scene only brings it on and takes
/// it off; it follows the card, the queue and the plane by itself:
///
/// ```dart
/// yield* ref(sharedSeatStreams.fadeIn(duration: 900.ms));
/// yield* ref(sharedPlane.to(somewhereElse, 1200.ms)); // the streams follow
/// yield* ref(sharedSeatStreams.leave(duration: 300.ms));
/// ```
///
/// Guarantees:
///
/// * It fills the sky canvas, and draws the streams from where the world
///   stands [skyCard] and [sharedPlane] in each frame, where
///   [reconfigQueue] stands in the card and how far the plane bobs, so they
///   follow all three, also while they move.
/// * It is the one writer of [sharedSeatFlow]: the streams flow as
///   [sharedSeatFeed] says, read every 50 ms under [Delivered], for as long
///   as they are on stage. It plays from the feed and Starlink's clock
///   alone, so the feed carries into the next slide.
/// * It shares the plane's order, so it draws right over the plane when it
///   comes on stage after it, and under whatever comes on after both.
final sharedSeatStreams = SeatStreams._();

/// The actor of [sharedSeatStreams].
class SeatStreams extends Actor {
  SeatStreams._() : super("seat streams");

  @override
  Widget build(BuildContext context) => const _SeatStreamsView();

  @override
  List<ClockSignal> get clocks => [sharedSeatFlow];

  @override
  Iterable<Performer> behaviour(AnimationRef ref) sync* {
    while (true) {
      final feed = ref.read(sharedSeatFeed);
      bool changed() => ref.read(sharedSeatFeed) != feed;
      switch (feed) {
        case Streaming():
          ref.set(sharedSeatFlow.speed, 1.0);
          yield* ref.waitUntil(changed);
        case Delivered(:final full):
          while (!changed()) {
            final at = ref.read(reconfigTime);
            ref.set(
              sharedSeatFlow.speed,
              reconfiguredLink.received(at - 1, at).valueAt(at) / full,
            );
            yield* ref.waitFor(_feedStep, unless: changed);
          }
      }
    }
  }
}

/// How often the streams read how fast the link delivers.
const _feedStep = Duration(milliseconds: 50);

/// Where the seat streams run, on the sky canvas: from [from], where the
/// download link leaves the queue's picture, to the windows of a level
/// plane centred on [plane] and drawn [scale] times its own size.
@immutable
class _StreamsAt {
  const _StreamsAt(this.from, this.plane, this.scale);

  /// Where the streams run with the card at [card], the queue at [rail] in
  /// it, and the plane's box at [plane], bobbing [bob] in its own units.
  factory _StreamsAt.of({
    required Rect card,
    required RailPlace rail,
    required Rect plane,
    required Offset bob,
  }) {
    final scale = sharedPlaneScaleIn(plane.size);
    // The link leaves the queue's picture at the right end of its box, on
    // the rail's middle line.
    return _StreamsAt(
      card.topLeft + rail.head + Offset(rail.box(8).right - rail.head.dx, 0),
      plane.center + bob * scale,
      scale,
    );
  }

  final Offset from;
  final Offset plane;
  final double scale;

  /// Every seat's stream, on the sky canvas.
  List<Path> get paths => FlightArt.seatPaths(
    from: from,
    radome: plane + SharedAt.radome * scale,
    plane: plane,
    scale: scale,
  );
}

/// The picture of [sharedSeatStreams], on the sky canvas it fills.
class _SeatStreamsView extends ConsumerWidget {
  const _SeatStreamsView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final look = SkyLook.of(context);
    final rail = ref.watch(reconfigQueue.place);
    final bob = sharedPlaneBobAt(
      ref.watch(sharedPlaneSway),
      ref.watch(sharedPlaneBob),
    );
    final flow = ref.watch(sharedSeatFlow);
    return ActorsPaint((canvas, size, rectOf) {
      final card = rectOf(skyCard);
      final plane = rectOf(sharedPlane);
      if (card == null || plane == null) return;
      final at = _StreamsAt.of(card: card, rail: rail, plane: plane, bob: bob);
      FlightArt(
        look,
        time: flow,
        screen: at.scale,
      ).seatStreams(canvas, at.paths, flow: flow);
    });
  }
}

/// How far the plane bobs from its place at its second [time], at [bob]
/// (see [sharedPlaneBob]), in the plane's own units: as in scene 2.
Offset sharedPlaneBobAt(double time, double bob) =>
    Offset(0, math.sin(time * 1.9) * 6 * bob);

/// How many sky units one plane unit takes for the plane standing in a
/// box of [size].
double sharedPlaneScaleIn(Size size) =>
    SharedAt.planeScale * size.width / sharedPlaneBox.width;

/// Where the plane's name stands: below it, where there is room, rather
/// than above it as in scene 2.
const _nameAt = Offset(0, 96);

/// Where the plane comes in from: below its place.
const sharedPlaneRise = Offset(0, SharedAt.planeRise);

/// The place of the plane.
final sharedPlaneAt = Place.rect(sharedPlaneBox);

/// The stage zoomed in on the download queue while it is all there is to
/// see, its names under the rail.
final sharedZoomed = stageZoomed.and(
  Pose([
    reconfigQueue.at(SkyZoom.queue.on(SkyZoom.card)),
    sharedTurnNames.at(_namesZoomed),
    sharedFlowNames.at(_namesZoomed),
  ]),
);

/// The narrowed card on the lowered stage, grown to hold the upload queue
/// below the download queue.
final sharedLowOfTwo = _narrowed(
  low: stageLowered(1),
  card: Rect.fromLTRB(
    SharedAt.card.left,
    SharedAt.card.top,
    SharedAt.card.right,
    SharedAt.card.bottom + SharedAt.upGrowth,
  ),
);

/// The narrowed card of one queue on the stage at rest, with room for the
/// plane below.
final sharedRaised = _narrowed(low: Offset.zero, card: SharedAt.card);

Pose _narrowed({required Offset low, required Rect card}) => Pose([
  satellite.at(SkyStage.satellite + low),
  skyCard.at(Place.rect(card.shift(low))),
  cardLabel.at(const LabelPlace(SkyStage.label).on(SharedAt.card)),
  reconfigQueue.at(RailPlace.ofBox(SharedAt.queue, 8).on(SharedAt.card)),
  sharedTurnNames.at(_namesRest),
  sharedFlowNames.at(_namesRest),
]);

/// The upload queue with its name and its flows' names in their places,
/// and a little below them, where they come in from and leave to.
final _upIn = Pose([
  sharedUpQueue.at(_upPlace),
  uploadLabel.at(_upLabel),
  sharedUpNames.at(_upNamesAt),
]);
final _upBelow = Pose([
  sharedUpQueue.at(RailPlace(_upPlace.head + _upDrop, _upPlace.pitch)),
  uploadLabel.at(LabelPlace(_upLabel.at + _upDrop, heading: 0)),
  sharedUpNames.at(_upNamesAt.shift(_upDrop)),
]);
final _upNamesAt = _namesAt(
  Offset(_upBox.left + _upBox.width * 0.2, _upRail.head.dy + 36),
  1,
);
final _upGroup = <Actor>[sharedUpQueue, uploadLabel, sharedUpNames];

/// The upload queue, its name and its flows' names come in from a little
/// below their places in [duration].
Choreographer sharedUploadIn(Duration duration) => [
  _upBelow(Duration.zero),
  [
    for (final actor in _upGroup) actor.fadeIn(duration: duration),
    _upIn(duration),
  ].all(),
].sequence();

/// The upload queue, its name and its flows' names leave to a little below
/// their places in [duration].
Choreographer sharedUploadOut(Duration duration) => [
  for (final actor in _upGroup) actor.leave(duration: duration),
  _upBelow(duration),
].all();

/// The picture of [sharedPlane]: the plane at the middle of its box.
class _Plane extends ConsumerWidget {
  const _Plane();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final slide = context.slide;
    return CustomPaint(
      painter: _PlanePainter(
        look: SkyLook.of(context),
        tilt: ref.watch(sharedPlaneTilt),
        name: ref.watch(sharedPlaneName),
        bob: sharedPlaneBobAt(
          ref.watch(sharedPlaneSway),
          ref.watch(sharedPlaneBob),
        ),
        label: slide.label.copyWith(
          color: slide.shape(0),
          letterSpacing: 1.6,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _PlanePainter extends CustomPainter {
  _PlanePainter({
    required this.look,
    required this.tilt,
    required this.name,
    required this.bob,
    required this.label,
  });

  final SkyLook look;
  final double tilt;
  final double name;

  /// How far the plane stands from the middle of its box, in its units.
  final Offset bob;
  final TextStyle label;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = sharedPlaneScaleIn(size);
    final centre = size.center(Offset.zero) + bob * scale;
    canvas
      ..save()
      ..translate(centre.dx, centre.dy)
      ..scale(scale);
    // No part of the plane drifts or flows, so it needs no time.
    FlightArt(look, time: 0, screen: scale).plane(
      canvas,
      Offset.zero,
      tilt,
      Offset.zero,
      alpha: 1,
      glow: 0,
      // The name shows once the plane is past 0.6 of its arrival.
      arrival: 0.6 + 0.4 * name,
      label: label,
      labelAt: _nameAt,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PlanePainter old) =>
      old.look != look ||
      old.tilt != tilt ||
      old.name != name ||
      old.bob != bob ||
      old.label != label;
}

/// The two flows of a queue by name, each with a tile of its shade, and
/// with [delays] their mean delays as [sharedDelays] fades them in: on the
/// download, the paper's 12 ms for a 150 Mbps flow against 77 ms for the
/// 250 Mbps download (§4.5).
class _Names extends ConsumerWidget {
  const _Names({required this.big, required this.call, this.delays = false});

  /// Each flow's shade, name and delay.
  final (PacketTint, String, String) big;
  final (PacketTint, String, String) call;
  final bool delays;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final slide = context.slide;
    final shown = delays ? ref.watch(sharedDelays) : 0.0;
    Widget flow((PacketTint, String, String) flow) => Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 12,
      children: [
        Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: flow.$1.of(slide),
            borderRadius: BorderRadius.circular(6),
          ),
        ),
        Text(flow.$2, style: slide.body.copyWith(fontSize: 24)),
        if (flow.$3.isNotEmpty)
          Opacity(
            opacity: shown,
            child: Text(
              flow.$3,
              style: slide.code.copyWith(
                fontSize: 24,
                fontWeight: FontWeight.w700,
                color: slide.ink,
              ),
            ),
          ),
      ],
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 40,
      children: [flow(big), flow(call)],
    );
  }
}
