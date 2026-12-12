/// The cast of the stage the queue scenes share: the sky, the satellite,
/// the card its queues stand in and the card's label, as actors that stay
/// on stage from the scene that brings them on until a scene makes them
/// leave, and the poses they stand in.
///
/// A scene goes to a pose in one line and says nothing about a picture it
/// did not change:
///
/// ```dart
/// yield* ref(stagePair(1600.ms));
/// ```
///
/// A queue stands in the card, so it is given a place on the sky canvas
/// with `RailPlace.on` the card of the same pose.
library;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/style.dart";
import "package:starlink/queue/corner_chart.dart";
import "package:starlink/queue/question_chips.dart";
import "package:starlink/queue/sky_stage.dart";
import "package:starlink/queue/tap.dart";
import "package:starlink/sky/tile_planet.dart";

/// Where the roots of the stage draw among each other ([Actor.order]): the
/// sky behind everything, the satellite with its pointer beneath the card
/// the pointer ends at, charts above them, and the question row on top.
abstract final class SkyLayer {
  static const sky = -3;

  /// A world seen through the sky, such as scene 2's earth as the view
  /// pulls back: over the sky, which is on stage long before it, and
  /// behind the satellite and the card.
  static const world = sky;
  static const satellite = -2;
  static const card = -1;
  static const questions = 1;
}

/// Stage seconds: the lights of the satellite's router blink to it, and a
/// scene may let its own pictures shimmer to it. A scene runs it by
/// setting its speed.
final skyClock = ClockSignal(debugLabel: "sky_clock");

/// The sky behind the stage.
final sky = LayerActor(
  "sky",
  (context) => SkyBackground(area: Offset.zero & skyCanvas),
  order: SkyLayer.sky,
);

/// The card the queues stand in.
final skyCard = BoxActor(
  "card",
  const Place.rect(SkyStage.smallCard),
  (context) => CustomPaint(painter: _CardPainter(context.slide.surface)),
  order: SkyLayer.card,
);

/// The satellite the queues are on, with its pointer to [skyCard].
final satellite = SatelliteActor(
  "satellite",
  SkyStage.smallSatellite,
  card: skyCard,
  clock: skyClock,
  order: SkyLayer.satellite,
);

/// The name of the queue on [skyCard].
final cardLabel = CardLabelActor(
  "card label",
  "Download queue",
  const LabelPlace(SkyStage.smallLabel).on(SkyStage.smallCard),
  parent: skyCard,
);

/// The tap of the upload queue, at every scale the scenes show that queue
/// at.
final uploadTap = Tap("ul", base: 30);

/// The name of the upload queue: beside its rail while the card's heading
/// names another queue, and the heading once the card is the upload
/// queue's.
final uploadLabel = CardLabelActor(
  "upload label",
  "Upload queue",
  const LabelPlace(
    SkyZoom.pairLowerLabel,
    size: SkyZoom.labelSize,
    heading: 0,
  ).on(SkyZoom.pairCard),
  parent: skyCard,
);

/// The thumbnail of the one second chart in the corner, which the scenes
/// tick off (see [cornerChartChecks]).
final cornerChart = BoxActor(
  "corner chart",
  const Place.rect(cornerChartSlot),
  (context) => const CornerChart(),
);

/// The paper's questions, above everything else on the stage. It shows
/// [QuestionChips], which ends as the first question's small open card in
/// the question row.
final questionRow = LayerActor(
  "questions",
  (context) => const QuestionChips(),
  order: SkyLayer.questions,
);

/// The poses of the stage. Each names where the satellite, the card and
/// the card's label stand; a scene adds the places of its own queues with
/// [Pose.and].
///
/// The stage zoomed in on two queues, one above the other, with room for
/// a chart below the card: the card holds the upper queue alone.
final stagePair = Pose([
  satellite.at(SkyZoom.pairSatellite),
  skyCard.at(const Place.rect(SkyZoom.pairCard)),
  cardLabel.at(
    const LabelPlace(
      SkyZoom.pairLabel,
      size: SkyZoom.labelSize,
    ).on(SkyZoom.pairCard),
  ),
]);

/// [stagePair] with the card grown to hold the lower queue too.
final stagePairOfTwo = stagePair.and(
  Pose([
    skyCard.at(
      Place.rect(
        Rect.fromLTRB(
          SkyZoom.pairCard.left,
          SkyZoom.pairCard.top,
          SkyZoom.pairCard.right,
          SkyZoom.pairCard.bottom + SkyZoom.pairSecond,
        ),
      ),
    ),
  ]),
);

/// The stage at rest, with room for a chart below the card: the satellite
/// and the card of one queue across the slide. A scene adds the label that
/// is the card's heading at [stageWideHeading], and its queues.
final stageWide = Pose([
  satellite.at(SkyStage.satellite),
  skyCard.at(const Place.rect(SkyStage.card)),
]);

/// Where the card's heading stands on [stageWide].
final stageWideHeading = const LabelPlace(SkyStage.label).on(SkyStage.card);

/// [stageWide] with the card grown to hold a second queue below the
/// first.
final stageWideOfTwo = stageWide.and(
  Pose([
    skyCard.at(
      Place.rect(
        Rect.fromLTRB(
          SkyStage.card.left,
          SkyStage.card.top,
          SkyStage.card.right,
          SkyStage.card.bottom + SkyStage.second,
        ),
      ),
    ),
  ]),
);

/// The stage zoomed in on one queue of eight slots, for the steps in which
/// that queue is all there is to see: a taller card that reaches down into
/// the free room, under a larger heading (see [SkyZoom]).
final stageZoomed = Pose([
  satellite.at(SkyZoom.satellite),
  skyCard.at(const Place.rect(SkyZoom.card)),
  cardLabel.at(
    const LabelPlace(SkyZoom.label, size: SkyZoom.labelSize).on(SkyZoom.card),
  ),
]);

/// [stageWide] sitting lower, for a picture with nothing below the card:
/// the stage takes the room that is free (see [stageLowered]). What stands
/// in the card moves with it.
final stageLow = Pose([
  satellite.at(SkyStage.satellite + stageLowered(1)),
  skyCard.at(Place.rect(SkyStage.card.shift(stageLowered(1)))),
]);

/// The satellite with its pointer to the card its queues stand in.
///
/// Its place is its centre on the sky canvas. It fills the sky canvas, so
/// the pointer can run from the satellite to the left edge of [card] at
/// the satellite's height, wherever the world stands the card in each
/// frame: the pointer follows both as they move.
class SatelliteActor extends PlacedActor<Offset> {
  SatelliteActor(
    super.name,
    super.place, {
    required this.card,
    required this.clock,
    super.order,
  }) : wired = Signal.constant(0.0, debugLabel: "$name wired");

  /// The card the pointer ends at, an actor that stands in the world as
  /// the satellite does. Without the card drawn there is no pointer.
  final Actor card;

  /// The seconds the router's lights blink to.
  final ClockSignal clock;

  /// How far the satellite has flipped over into a router on a cable, from
  /// 0 to 1, for a scene that shows a normal wired link.
  final Signal<double> wired;

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) {
      final look = SkyLook.of(context);
      final at = ref.watch(place);
      final time = ref.watch(clock);
      final wired = ref.watch(this.wired);
      return ActorsPaint((canvas, size, rectOf) {
        if (rectOf(card) case final card?) {
          drawSkyPointer(
            canvas,
            look: look,
            satellite: at,
            cardLeft: card.left,
          );
        }
        drawSkyDevice(canvas, look: look, time: time, at: at, wired: wired);
      });
    },
  );
}

/// Where a queue's name stands: the left end of its middle line, its font
/// size, and how far it is the heading of the card rather than the name
/// beside one of several rails.
@immutable
class LabelPlace {
  const LabelPlace(this.at, {this.size = 26, this.heading = 1});

  final Offset at;
  final double size;

  /// From 0, a name beside its rail in the caption's colour, to 1, the
  /// card's heading in ink.
  final double heading;

  /// This place, given on the sky canvas, in the coordinates of [card].
  LabelPlace on(Rect card) =>
      LabelPlace(at - card.topLeft, size: size, heading: heading);

  static Tween<LabelPlace> tween(LabelPlace begin, LabelPlace end) =>
      ClosureTween(
        begin: begin,
        end: end,
        closure: (t) => LabelPlace(
          Offset.lerp(begin.at, end.at, t)!,
          size: begin.size + (end.size - begin.size) * t,
          heading: begin.heading + (end.heading - begin.heading) * t,
        ),
      );

  @override
  bool operator ==(Object other) =>
      other is LabelPlace &&
      other.at == at &&
      other.size == size &&
      other.heading == heading;

  @override
  int get hashCode => Object.hash(at, size, heading);
}

/// The name of a queue on the card it stands in, at a [LabelPlace] in the
/// card's coordinates.
class CardLabelActor extends PlacedActor<LabelPlace> {
  CardLabelActor(super.name, this.text, super.place, {Actor? parent})
    : _fill = Place.fill.inside(parent),
      super(tween: LabelPlace.tween);

  final String text;

  /// The box of the card it was made in, which it fills.
  final Place _fill;

  @override
  Place box(DerivedSignals signals) => _fill;

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) {
      final place = ref.watch(this.place);
      final slide = context.slide;
      final style = slide.caption.copyWith(fontWeight: FontWeight.w700);
      return CustomPaint(
        painter: _LabelPainter(
          text,
          style.copyWith(
            color: Color.lerp(style.color, slide.ink, place.heading),
            fontSize: place.size,
          ),
          place.at,
        ),
      );
    },
  );
}

class _CardPainter extends CustomPainter {
  _CardPainter(this.surface);

  final Color surface;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawRRect(
    RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(SkyStage.cardRadius),
    ),
    Paint()..color = surface,
  );

  @override
  bool shouldRepaint(_CardPainter old) => old.surface != surface;
}

class _LabelPainter extends CustomPainter {
  _LabelPainter(this.text, this.style, this.at);

  final String text;
  final TextStyle style;
  final Offset at;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawText(text, style, at);

  @override
  bool shouldRepaint(_LabelPainter old) =>
      old.text != text || old.style != style || old.at != at;
}
