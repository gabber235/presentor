import "package:flutter/foundation.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// Where a [BoxActor] stands, as a name instead of a measurement: at a rect
/// ([RectPlace]), in a [Slot] that a page lays out, at a point or an
/// alignment of its parent's box at the size its view wants
/// ([SizedByView]), beside another actor ([BesidePlace]), a fixed way off
/// one of those ([shift]), in the box of a parent it names ([inside]), or
/// part of the way from one place to another ([BetweenPlaces]).
///
/// A place is a value in the actor's place signal, so the world at a
/// position holds it like any other signal: a jump and a step back restore
/// it exactly, and a deck is played without laying anything out. The
/// [World] that draws the actor works out where the place is on the canvas
/// each time it lays out and each time it draws.
///
/// ```dart
/// final byNetwork = Slot("by network");
///
/// card.at(byNetwork);
/// card.at(Place.rect(const Rect.fromLTWH(200, 100, 600, 400)));
/// card.at(byNetwork.shift(const Offset(-18, 0)));
/// tag.at(Place.beside(card, side: Alignment.bottomCenter));
/// computer.at(Place.align(Alignment.center).inside(card));
/// ```
sealed class Place {
  const Place();

  /// The place at [rect], in the coordinates of the actor's parent, or of
  /// the world without one.
  const factory Place.rect(Rect rect) = RectPlace;

  /// The place where the actor's view, at the size it wants to be, has its
  /// top left corner at [point], in the coordinates of the actor's parent.
  const factory Place.at(Offset point) = PointPlace;

  /// The place where the middle of the actor's view, at the size it wants
  /// to be, is at [point].
  const factory Place.centeredAt(Offset point) = PointPlace.centered;

  /// The place where the actor's view, at the size it wants to be, stands
  /// in its parent's box as [alignment] says, from -1 at the top or left to
  /// 1 at the bottom or right, so it keeps its place when the parent
  /// resizes.
  const factory Place.align(Alignment alignment) = AlignedPlace;

  /// The place next to [anchor], another actor with the same parent, on the
  /// side [side] points at and [gap] away, which follows the anchor in the
  /// same frame wherever it moves. See [BesidePlace].
  const factory Place.beside(Actor anchor, {Alignment side, double gap}) =
      BesidePlace;

  /// The place that fills the box of the actor's parent, or the world
  /// without one: where a layer or a page stands.
  static const Place fill = FillPlace._();

  /// This place moved by [offset], in the coordinates of the actor's
  /// parent, at the same size.
  Place shift(Offset offset);

  /// This place in the box of [parent], which the actor then stands in:
  /// it moves and fades with [parent] and is drawn over it. With a null
  /// [parent] the place is in the world itself. See [InsidePlace].
  ///
  /// ```dart
  /// final computer = BoxActor("computer", Place.centeredAt(spot).inside(network), view);
  /// yield computer.to(spotlight.inside(card), 1200.ms);
  /// ```
  Place inside(Actor? parent) => InsidePlace(parent, this);

  /// This place on the page of the slide that plays the move, for an actor
  /// declared before any page exists: it turns and leaves with that page.
  ///
  /// ```dart
  /// final board = BoxActor("board", boardSlot.onPage, view);
  /// Turn turn(AnimationRef ref) => Turn.slide(beside: [board.fadeIn()]);
  /// ```
  Place get onPage => inside(SlidePage.playing);

  /// This place with every page it names, [SlidePage.playing] or the page
  /// of an earlier slide, as [page]. An actor that enters stands on the
  /// page of the slide that enters it, and a move to [onPage] ends there.
  Place withPage(SlidePage page) => switch (this) {
    InsidePlace(:final parent, :final place)
        when identical(parent, SlidePage.playing) || parent is SlidePage =>
      place.inside(page),
    ShiftedPlace(:final place, :final offset) => ShiftedPlace(
      place.withPage(page),
      offset,
    ),
    BetweenPlaces(:final from, :final to, :final t, :final arc) =>
      BetweenPlaces(from.withPage(page), to.withPage(page), t, arc: arc),
    _ => this,
  };

  /// The actor an actor at [place] stands in, or null for the world. A move
  /// between places in two different actors stands in the world on its way.
  static Actor? parentOf(Place? place) => switch (place) {
    InsidePlace(:final parent) => parent,
    ShiftedPlace(:final place) => parentOf(place),
    BetweenPlaces(:final from, :final to) =>
      identical(parentOf(from), parentOf(to)) ? parentOf(from) : null,
    _ => null,
  };

  /// The place [t] of the way from [from] to [to]: [from] itself at 0 and
  /// [to] itself at 1, so a move that ends leaves the plain place behind.
  ///
  /// Between two rects it is a rect. With a slot at either end it is a
  /// [BetweenPlaces], which the world works out from where the slots are
  /// at that moment.
  ///
  /// With [arc] the middle of the actor swings along a quarter circle from
  /// one end to the other, as a [MaterialPointArcTween] does, instead of
  /// the straight line between them; the world works it out from where
  /// both ends are, so every such step is a [BetweenPlaces].
  static Place lerp(Place from, Place to, double t, {bool arc = false}) {
    if (t == 0 || from == to) return from;
    if (t == 1) return to;
    if (arc) return BetweenPlaces(from, to, t, arc: true);
    return switch ((from, to)) {
      (RectPlace(rect: final a), RectPlace(rect: final b)) => RectPlace(
        Rect.lerp(a, b, t)!,
      ),
      (final PointPlace a, final PointPlace b) when a.anchor == b.anchor =>
        PointPlace._(Offset.lerp(a.point, b.point, t)!, a.anchor),
      (AlignedPlace(alignment: final a), AlignedPlace(alignment: final b)) =>
        AlignedPlace(Alignment.lerp(a, b, t)!),
      (final InsidePlace a, final InsidePlace b)
          when identical(a.parent, b.parent) =>
        InsidePlace(a.parent, lerp(a.place, b.place, t)),
      (final ViewPlace a, final ViewPlace b) =>
        a.towards(b, t) ?? BetweenPlaces(from, to, t),
      _ => BetweenPlaces(from, to, t),
    };
  }

  /// The tween of a move from [begin] to [end], along an [arc] or not, see
  /// [lerp].
  static Tween<Place> tween(Place begin, Place end, {bool arc = false}) =>
      ClosureTween(
        begin: begin,
        end: end,
        closure: (t) => lerp(begin, end, t, arc: arc),
      );
}

/// The place that fills the box of the actor's parent, or the world, see
/// [Place.fill].
final class FillPlace extends Place {
  const FillPlace._();

  @override
  Place shift(Offset offset) => ShiftedPlace(this, offset);

  @override
  String toString() => "Place.fill";
}

/// The place at a fixed [rect], for an actor that no page lays out room
/// for.
final class RectPlace extends Place {
  /// Creates the place at [rect].
  const RectPlace(this.rect);

  /// Where it is, in the coordinates of the actor's parent, or of the world
  /// without one.
  final Rect rect;

  @override
  RectPlace shift(Offset offset) => RectPlace(rect.shift(offset));

  @override
  bool operator ==(Object other) => other is RectPlace && other.rect == rect;

  @override
  int get hashCode => rect.hashCode;

  @override
  String toString() => "RectPlace($rect)";
}

/// A place whose size is the size the actor's view wants to be, laid out
/// loosely in its parent's box: where only the position is named, as for
/// the parts of a board.
///
/// The view sizes itself, as a child of a [Stack] does, and the world
/// stands it where the place says, from the sizes of the same frame. A view
/// that grows by a signal moves its neighbours that stand beside it in the
/// same frame.
sealed class SizedByView extends Place {
  const SizedByView();

  @override
  Place shift(Offset offset) => ShiftedPlace(this, offset);
}

/// A place sized by its view that stands the view in its parent's box by a
/// rule of its own ([cornerIn]), from the size of that box and the size of
/// the view in the same frame: a point, an alignment, or the spot a layout
/// gives, such as a node of a graph (`GraphNodePlace`).
///
/// A place of a new kind extends this one and compares by value, so the
/// world knows it without knowing what it lays out.
abstract class LaidOutPlace extends SizedByView {
  /// Creates a laid out place.
  const LaidOutPlace();

  /// Where the top left corner of a view of size [own] stands in a parent
  /// box of size [parent], in the coordinates of that box.
  Offset cornerIn(Size parent, Size own);
}

/// A place in the picture that the actor it is in draws, such as a point of a
/// thing in a room with depth: the view of that actor works out where it is,
/// and draws over an actor at this place what stands before it.
///
/// It is always [inside] the actor whose view knows it. The world asks that
/// view while the frame is put together, after every layout and every paint
/// of that frame, so the actor is where the picture that is shown has the
/// point, also when that picture is drawn less often than the screen changes.
///
/// A place of a new kind extends this one and compares by value.
abstract class ViewPlace extends SizedByView {
  /// Creates a place that a view works out.
  const ViewPlace();

  /// Where the top left corner of an actor of size [own] stands in [view],
  /// the view of the actor this place is in, or null while the point is not
  /// in the picture, which leaves the actor out.
  Offset? cornerIn(RenderBox view, Size own);

  /// Draws on [canvas] what in the picture of [view] stands before an actor
  /// that covers [box]. The canvas and [box] are in the coordinates of
  /// [view], and what is drawn outside [box] does not show.
  void paintBefore(Canvas canvas, RenderBox view, Rect box) {}

  /// The place [t] of the way from here to [other], or null when only their
  /// spots on the canvas have a middle.
  ViewPlace? towards(ViewPlace other, double t) => null;
}

/// The place where the point of the view that [anchor] names is at
/// [point], see [Place.at] and [Place.centeredAt].
final class PointPlace extends LaidOutPlace {
  /// Creates the place with the top left corner of the view at [point].
  const PointPlace(this.point) : anchor = Alignment.topLeft;

  /// The place with the middle of the view at [point].
  const PointPlace.centered(this.point) : anchor = Alignment.center;

  const PointPlace._(this.point, this.anchor);

  /// Where the [anchor] of the view is, in the coordinates of the parent.
  final Offset point;

  /// Which point of the view stands at [point].
  final Alignment anchor;

  @override
  Offset cornerIn(Size parent, Size own) => point - anchor.alongSize(own);

  @override
  bool operator ==(Object other) =>
      other is PointPlace && other.point == point && other.anchor == anchor;

  @override
  int get hashCode => Object.hash(point, anchor);

  @override
  String toString() => "PointPlace($point, $anchor)";
}

/// The place where the view stands in its parent's box as [alignment]
/// says, see [Place.align].
final class AlignedPlace extends LaidOutPlace {
  /// Creates the place that stands the view at [alignment] in its parent.
  const AlignedPlace([this.alignment = Alignment.center]);

  /// Where in the parent's box the view stands.
  final Alignment alignment;

  @override
  Offset cornerIn(Size parent, Size own) =>
      alignment.inscribe(own, Offset.zero & parent).topLeft;

  @override
  bool operator ==(Object other) =>
      other is AlignedPlace && other.alignment == alignment;

  @override
  int get hashCode => alignment.hashCode;

  @override
  String toString() => "AlignedPlace($alignment)";
}

/// The spot of item [index] in a list of [items], actors that stand in the
/// same parent one after another along [axis]: the next spot in the list,
/// as large as the item's view wants to be.
///
/// The items share the parent's box with equal gaps before, between and
/// after them, each taking the share of its room that [rooms] gives it: 0
/// while it is gone, so the others stand as if it was not there, 1 once it
/// has its room. The world works every spot out from the sizes the items
/// have in the same frame:
///
/// ```
/// gap = (extent of the box - sum of share * extent of item) / (sum of shares + 1)
/// ```
///
/// An item stands centred on its room, which is `share * extent` long and
/// is followed by `share` of a gap, so room opens and closes around the
/// middle of the item while its share changes, and the items after it move
/// over. Across the axis every item is centred.
///
/// An item on its way in ([arrival]) is drawn spread from its group
/// ([Entrance.spread]), moved along the axis by
/// `spread * away * (centre of the item - anchor of its group)`, where the
/// anchor lies between the resting centres of the first and the last item
/// of the group ([Entrance.anchor]). Its box stays where it rests.
///
/// Guarantees:
///
/// * Nothing measured is stored: the same shares and arrivals in the same
///   box give the same spots, in the first frame as in any later one.
/// * An item that is not drawn takes no room, whatever its share.
final class ListSpot extends SizedByView {
  /// Creates the spot of item [index] of [items].
  const ListSpot({
    required this.items,
    required this.index,
    required this.rooms,
    required this.axis,
    this.arrival = Arrival.rest,
  });

  /// Every item of the list, in the order of their spots.
  final List<Actor> items;

  /// Which of [items] stands at this spot.
  final int index;

  /// The share of its room every item takes, in the order of [items].
  final List<double> rooms;

  /// The direction the items follow each other in.
  final Axis axis;

  /// Where the item at this spot is on its way in; its [Arrival.first] and
  /// [Arrival.last] are indices of [items].
  final Arrival arrival;

  @override
  bool operator ==(Object other) =>
      other is ListSpot &&
      identical(other.items, items) &&
      other.index == index &&
      listEquals(other.rooms, rooms) &&
      other.axis == axis &&
      other.arrival == arrival;

  @override
  int get hashCode => Object.hash(
    identityHashCode(items),
    index,
    Object.hashAll(rooms),
    axis,
    arrival,
  );

  @override
  String toString() => "ListSpot($index of ${items.length})";
}

/// The place next to [anchor], an actor with the same parent, on the side
/// [side] points at and [gap] away.
///
/// The point of the anchor's box that [side] names meets the opposite point
/// of the view, pushed [gap] further out along [side]: with
/// [Alignment.topCenter] the actor stands centred above the anchor, with
/// [Alignment.center] centred on it.
///
/// Guarantees:
///
/// * The world works the anchor's box out first, from the sizes and places
///   of the same frame, so the actor is never a frame behind its anchor,
///   also while the anchor moves without any signal of this actor changing.
/// * An anchor that is not on stage, or that has another parent, leaves
///   the actor without a place: it is not drawn, as an actor in a slot that
///   nothing shows. Places that name each other in a circle throw.
final class BesidePlace extends SizedByView {
  /// Creates the place on [side] of [anchor], [gap] away from it.
  const BesidePlace(
    this.anchor, {
    this.side = Alignment.topCenter,
    this.gap = 10,
  });

  /// The actor this place is next to.
  final Actor anchor;

  /// The side of [anchor] the actor stands on.
  final Alignment side;

  /// How far from [anchor] it stands, along [side].
  final double gap;

  /// Where a view of [size] stands next to an anchor whose box is
  /// [anchorBox].
  Offset cornerFor(Rect anchorBox, Size size) {
    final anchorPoint =
        anchorBox.topLeft +
        Offset(
          anchorBox.width * (side.x + 1) / 2,
          anchorBox.height * (side.y + 1) / 2,
        );
    final ownPoint = Offset(
      size.width * (-side.x + 1) / 2,
      size.height * (-side.y + 1) / 2,
    );
    return anchorPoint - ownPoint + Offset(gap * side.x, gap * side.y);
  }

  @override
  bool operator ==(Object other) =>
      other is BesidePlace &&
      identical(other.anchor, anchor) &&
      other.side == side &&
      other.gap == gap;

  @override
  int get hashCode => Object.hash(identityHashCode(anchor), side, gap);

  @override
  String toString() => "BesidePlace(${anchor.name}, $side, $gap)";
}

/// A named place that a page keeps free in its layout with a [SlotBox], for
/// an actor to stand in.
///
/// A slot is declared once, like a signal, and the object is its identity.
/// A page shows where it is, a script says which actor stands in it:
///
/// ```dart
/// final byNetwork = Slot("by network");
///
/// // build() of a slide: the slot is laid out like any widget
/// Row(children: [SlotBox(byNetwork, of: anne), const Network()])
///
/// // script()
/// yield anne.to(byNetwork, 600.ms);
/// ```
///
/// Guarantees:
///
/// * An actor in a slot is drawn exactly on the slot's box, wherever the
///   page's layout and the moves of the page (such as its entrance) put it
///   in that frame.
/// * A slot is where it is shown in the world that draws the actor. When
///   more than one actor on stage shows it, such as two pages during a
///   turn, the one drawn last counts.
/// * An actor whose place names a slot that nothing in its world shows is
///   not drawn, and takes no hits, until the slot shows. It is never drawn
///   at another place instead.
/// * A [steady] slot is where the page's layout puts it with the page at
///   rest: the moves of the page's turn ([SlidePage]) leave it in place, so
///   an actor in it stands still while the page slides or scales in under
///   it.
final class Slot extends Place {
  /// A slot called [name] in error messages, [steady] when the moves of the
  /// page that shows it leave it in place.
  Slot(this.name, {this.steady = false});

  /// What this slot is called when it is printed.
  final String name;

  /// Whether the slot is where its page lays it out at rest, also while
  /// the page turns: the running heading stands in a steady slot, so it
  /// stays still while the next page slides in under it and retypes.
  ///
  /// Only the page's own move is left out, which is its transition while
  /// it turns in; a move of the box inside the page, such as a part of the
  /// page that slides, still moves the slot.
  final bool steady;

  @override
  Place shift(Offset offset) => ShiftedPlace(this, offset);

  @override
  String toString() => 'Slot "$name"';
}

/// [place] in the box of [parent], see [Place.inside].
///
/// Guarantees:
///
/// * The actor stands in [parent] while its place is in it: it is laid out
///   in the parent's box, drawn over the parent among its other children,
///   and moves and fades with it. It is not drawn while [parent] is not on
///   stage.
/// * A move from a place in one actor to a place in another stands in the
///   world on its way, between where both ends are in each frame, so it
///   neither fades with the parent it leaves nor waits for the one it
///   joins. Once the move has ended it stands in the new parent.
/// * A [BoxActor.to] whose place names no parent keeps the parent the actor
///   stands in. A null [parent] names the world itself.
final class InsidePlace extends Place {
  /// Creates the place [place] inside the box of [parent].
  const InsidePlace(this.parent, this.place);

  /// The actor whose box [place] is in, or null for the world.
  final Actor? parent;

  /// Where in the box of [parent].
  final Place place;

  @override
  Place shift(Offset offset) => InsidePlace(parent, place.shift(offset));

  @override
  Place inside(Actor? parent) => InsidePlace(parent, place);

  @override
  bool operator ==(Object other) =>
      other is InsidePlace &&
      identical(other.parent, parent) &&
      other.place == place;

  @override
  int get hashCode => Object.hash(identityHashCode(parent), place);

  @override
  String toString() => "$place in ${parent?.name ?? "the world"}";
}

/// [place] moved by [offset], at the same size: where an actor starts when
/// it slides into a slot, or waits beside one.
final class ShiftedPlace extends Place {
  /// Creates the place [place] moved by [offset].
  const ShiftedPlace(this.place, this.offset);

  /// The place this one is beside.
  final Place place;

  /// How far from [place] it is, in the coordinates of the actor's parent.
  final Offset offset;

  @override
  Place shift(Offset offset) => ShiftedPlace(place, this.offset + offset);

  @override
  bool operator ==(Object other) =>
      other is ShiftedPlace && other.place == place && other.offset == offset;

  @override
  int get hashCode => Object.hash(place, offset);

  @override
  String toString() => "$place shifted by $offset";
}

/// The place [t] of the way from [from] to [to], which a move between two
/// places passes through when one of them is a slot.
///
/// The world works out both ends where they are in that frame and stands
/// the actor in between, in position and in size. So an actor on its way to
/// a slot of a page that is still sliding in heads for where the slot is at
/// that moment, and the two arrive together.
final class BetweenPlaces extends Place {
  /// Creates the place [t] of the way from [from] to [to], along an arc when [arc] is set.
  const BetweenPlaces(this.from, this.to, this.t, {this.arc = false});

  /// Where the move started.
  final Place from;

  /// Where the move ends.
  final Place to;

  /// How far along it is: 0 at [from], 1 at [to]. A curve that overshoots
  /// takes it outside that range.
  final double t;

  /// Whether the middle of the actor swings along a quarter circle from
  /// [from] to [to], as a [MaterialPointArcTween] does, instead of going
  /// straight.
  final bool arc;

  @override
  Place shift(Offset offset) => ShiftedPlace(this, offset);

  @override
  bool operator ==(Object other) =>
      other is BetweenPlaces &&
      other.from == from &&
      other.to == to &&
      other.t == t &&
      other.arc == arc;

  @override
  int get hashCode => Object.hash(from, to, t, arc);

  @override
  String toString() => "$t from $from to $to${arc ? " along an arc" : ""}";
}
