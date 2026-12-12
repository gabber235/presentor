/// Queue pictures placed on the sky canvas by where their head stands, and
/// the zoom that turns one queue picture into another of a different
/// length without a cut.
library;

import "dart:math" as math;
import "dart:ui";

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:starlink/queue/queue_director.dart";
import "package:starlink/queue/queue_view.dart";
import "package:starlink/queue/tap.dart";

/// Where a queue picture stands on the sky canvas: the head's intake on
/// the rail's middle line, and how far apart its slots are.
///
/// Two pictures of different lengths at the same place share their head,
/// their front slot and every slot after it, so one can stand in for the
/// other.
///
/// A picture may be cut off on its left, at [cut], so a long rail can
/// stand in for a short one and be uncovered as it moves on:
///
/// ```dart
/// final short = place.showing(8);
/// yield* ref(queue.to(long, 1800.ms));
/// ```
@immutable
class RailPlace {
  const RailPlace(this.head, this.pitch, {this.cut = 0});

  /// The place of a `QueueView` of [capacity] slots laid out in [box].
  factory RailPlace.ofBox(Rect box, int capacity) {
    final pitch = box.width / (capacity + 8);
    return RailPlace(
      Offset(
        box.left + (capacity + 4.5) * pitch,
        box.top + box.width * 0.42 / 3.2,
      ),
      pitch,
    );
  }

  final Offset head;
  final double pitch;

  /// The x left of which a queue that stands here is not drawn, in the
  /// coordinates [head] is in. The default cuts nothing that is on the
  /// canvas or on the card.
  final double cut;

  /// This place with the picture cut off behind its front [slots] slots,
  /// where a rail of that many slots ends.
  RailPlace showing(int slots) => RailPlace(head, pitch, cut: railLeft(slots));

  /// This place with the picture cut off left of [x].
  RailPlace cutAt(double x) => RailPlace(head, pitch, cut: x);

  /// The box a `QueueView` of [capacity] slots fills to stand here.
  Rect box(int capacity) {
    final width = (capacity + 8) * pitch;
    final height = width / 3.2;
    return Rect.fromLTWH(
      head.dx - (capacity + 4.5) * pitch,
      head.dy - height * 0.42,
      width,
      height,
    );
  }

  /// The horizontal centre of [slot]; 0 is the front.
  double slotX(double slot) => head.dx - (slot + 1.6) * pitch;

  /// The left edge of the rail of a picture of [capacity] slots.
  double railLeft(int capacity) => slotX(capacity - 0.5 + 0.08);

  /// [t] of the way from here to [other]: the head and the [cut] move
  /// straight, the pitch changes by the same factor in every equal
  /// stretch, so a zoom feels even.
  RailPlace towards(RailPlace other, double t) => RailPlace(
    Offset.lerp(head, other.head, t)!,
    pitch * math.pow(other.pitch / pitch, t),
    cut: lerpDouble(cut, other.cut, t)!,
  );

  /// This place, given on the sky canvas, in the coordinates of [card]:
  /// where a queue that stands in the card has to stand to be seen here.
  RailPlace on(Rect card) =>
      RailPlace(head - card.topLeft, pitch, cut: cut - card.left);

  /// The way from [begin] to [end] a queue takes when it moves (see
  /// [towards]).
  static Tween<RailPlace> tween(RailPlace begin, RailPlace end) => ClosureTween(
    begin: begin,
    end: end,
    closure: (t) => begin.towards(end, t),
  );

  @override
  bool operator ==(Object other) =>
      other is RailPlace &&
      other.head == head &&
      other.pitch == pitch &&
      other.cut == cut;

  @override
  int get hashCode => Object.hash(head, pitch, cut);
}

/// One queue picture to draw at a [place]: its stage and its tap.
@immutable
class RailShot {
  const RailShot(this.stage, this.place, {this.tap});

  final QueueStage stage;
  final RailPlace place;
  final Tap? tap;

  /// The picture at [at] instead of its own place, for a child of a
  /// [Stack] laid out on the sky canvas.
  Widget at(RailPlace at, {Key? key}) => Positioned.fromRect(
    key: key,
    rect: at.box(stage.shown),
    child: QueueView(stage, tap: tap),
  );

  /// The picture at its own place.
  Widget get shown => at(place);
}

/// A short queue picture, [near], turning into a longer one, [far], as
/// [zoom] runs from 0 to 1, and back as it runs back.
///
/// [far] takes over at [near]'s place, and in one move the picture zooms
/// to [far]'s place while the rail is uncovered from [near]'s back end
/// towards the left edge of [clip], so the rail lengthens as it zooms. Both stages must be empty while the
/// zoom is between its ends, since the two pictures only match without
/// packets. Lay it out as a child of a [Stack] on the sky canvas.
class RailZoom extends StatelessWidget {
  const RailZoom({
    required this.near,
    required this.far,
    required this.zoom,
    required this.clip,
    super.key,
  });

  final RailShot near;
  final RailShot far;
  final double zoom;

  /// The card the picture stays inside, its link cut off at the card's
  /// edge; the longer rail is uncovered within it.
  final Rect clip;

  @override
  Widget build(BuildContext context) {
    if (zoom <= 0) return _inside(clip, near.stage, near.place, near.tap);
    if (zoom >= 1) return _inside(clip, far.stage, far.place, far.tap);
    final travel = Curves.easeInOutCubic.transform(zoom);
    final wipe = travel;
    final place = near.place.towards(far.place, travel);
    // A rail longer than the card is cut off at the card's left edge.
    final left = math.max(
      clip.left,
      lerpDouble(place.railLeft(near.stage.shown), clip.left, wipe)!,
    );
    final window = Rect.fromLTRB(left, clip.top, clip.right, clip.bottom);
    return _inside(window, far.stage, place, far.tap);
  }

  /// The picture of [stage] at [place], cut off outside [window], so its
  /// link ends at the card's edge.
  Widget _inside(Rect window, QueueStage stage, RailPlace place, Tap? tap) =>
      Positioned.fromRect(
        rect: window,
        child: ClipRect(
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fromRect(
                rect: place.box(stage.shown).shift(-window.topLeft),
                child: QueueView(stage, tap: tap),
              ),
            ],
          ),
        ),
      );
}

/// The style of a queue's name on the stage's card.
TextStyle cardLabelStyle(BuildContext context) =>
    context.slide.caption.copyWith(fontWeight: FontWeight.w700, fontSize: 26);

/// How tall a queue's name on the card is, so a name drawn as a widget can
/// stand exactly where the stage's painter centres its own.
double cardLabelHeight(BuildContext context) =>
    cardLabelStyle(context).measure("Queue").height;

/// A queue's name on the card, its top at [top] and its left edge at
/// [left], in [color], faded by [opacity]; a child of a [Stack] on the sky
/// canvas.
///
/// It is painted the way the stage's painter paints its label, so the two
/// match to the pixel and one can take over from the other.
class CardLabel extends StatelessWidget {
  const CardLabel(
    this.text, {
    required this.left,
    required this.top,
    required this.color,
    this.opacity = 1,
    this.size = 26,
    super.key,
  });

  final String text;
  final double left;
  final double top;
  final Color color;
  final double opacity;

  /// The label's font size, larger on a zoomed in card.
  final double size;

  @override
  Widget build(BuildContext context) => Positioned(
    left: left,
    top: top,
    child: CustomPaint(
      painter: _CardLabelPainter(
        text,
        cardLabelStyle(context).copyWith(
          color: color.withValues(alpha: color.a * opacity.clamp(0.0, 1.0)),
          fontSize: size,
        ),
      ),
    ),
  );
}

class _CardLabelPainter extends CustomPainter {
  _CardLabelPainter(this.text, this.style);

  final String text;
  final TextStyle style;

  @override
  void paint(Canvas canvas, Size size) =>
      canvas.drawText(text, style, Offset.zero, anchor: Alignment.topLeft);

  @override
  bool shouldRepaint(_CardLabelPainter old) =>
      old.text != text || old.style != style;
}
