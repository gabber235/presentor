import "dart:math" as math;

import "package:flutter/foundation.dart";
import "package:flutter/rendering.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// Room in a layout for a part that comes and goes: how much of its size
/// along [axes] the part takes ([share]), from 0 (closed: along those axes
/// the layout stands as if the part was not there) to 1 (open: the part has
/// its room).
///
/// A room knows its part: how it arrives ([enter]) and how it goes
/// ([leave]). A page keeps the room with a [RoomBox], and a script shows
/// and hides the part, which only ever arrives where it rests:
///
/// ```dart
/// final _tableRoom = Room("table", enter: _compare.enter());
///
/// // build: Column(children: [address, RoomBox(_tableRoom, child: table)])
/// yield* ref(_tableRoom.show(800.ms));
/// ```
///
/// While the room opens or closes, what stands around it glides aside or
/// back: the address above the table steps up from the middle as the
/// table's room opens. Several rooms that change together, with parts
/// arriving and leaving, are one [RoomChange]; [show] and [hide] are its
/// simplest case, and every [ItemList] shows and hides its items with one.
class Room {
  /// The room of the part called [name] along [axes], open from the start
  /// when [open] is true, whose part arrives on [enter] and goes on
  /// [leave].
  Room(
    String name, {
    this.axes = const {Axis.vertical},
    bool open = false,
    this.enter,
    this.leave,
  }) : assert(axes.isNotEmpty, "A room opens along at least one axis"),
       share = Signal.constant(open ? 1.0 : 0.0, debugLabel: "$name room");

  /// The directions the room opens in: a vertical room makes the part's
  /// height, a horizontal one its width, and one along both its size.
  final Set<Axis> axes;

  /// How much of its room the part takes, from 0 (gone) to 1 (there).
  final Signal<double> share;

  /// How the part arrives, played by [show] once the room looks there.
  final Choreographer? enter;

  /// How the part goes, played by [hide] while the room closes.
  final Choreographer? leave;

  /// Opens the room in [duration], and the part arrives ([enter]) once the
  /// room looks there, or straight away when the room is open already; see
  /// [RoomChange].
  ArrivingChoreographer show(Duration duration) => [this].show(duration);

  /// The part goes ([leave]) while the room closes in [duration], so what
  /// stands around it glides back; see [RoomChange].
  ArrivingChoreographer hide(Duration duration) => [this].hide(duration);
}

/// Opens and closes several rooms together.
extension RoomsExtension on Iterable<Room> {
  /// Opens these rooms together in [duration], and their parts arrive once
  /// the rooms look there, as [Room.show] does for one.
  RoomChange show(Duration duration) => RoomChange(
    {for (final room in this) room: 1},
    duration: duration,
    arriving: [for (final room in this) ?room.enter],
  );

  /// Closes these rooms together in [duration] while their parts go, as
  /// [Room.hide] does for one: `[_bookRoom, _bubbleRoom].hide(900.ms)`.
  RoomChange hide(Duration duration) => RoomChange(
    {for (final room in this) room: 0},
    duration: duration,
    leaving: [for (final room in this) ?room.leave],
  );
}

/// Rooms of one layout changing together: every room in [shares] goes to
/// its share, while the [leaving] parts go and the [arriving] parts come.
///
/// The order is owned here, so every part arrives only where it rests:
///
/// * The rooms move in [duration] on a glide ([Spring]), and take no time
///   when none of them changes, as nothing has to move aside.
/// * The [leaving] parts go from the start, while their rooms close.
/// * The [arriving] parts start once the rooms look there ([Spring.there]),
///   and straight away when the rooms take no time.
///
/// The change looks there once its rooms do and every arriving part that
/// says when it looks there (an [ArrivingChoreographer]) has.
///
/// ```dart
/// yield* ref(
///   RoomChange(
///     {_bookRoom: 0, _bubbleRoom: 0},
///     duration: 900.ms,
///     leaving: [_book.popOut(300.ms)],
///   ),
/// );
/// // the same, with the parts the rooms know
/// yield* ref([_bookRoom, _bubbleRoom].hide(900.ms));
/// ```
class RoomChange extends ArrivingChoreographer {
  /// The rooms in [shares] going to their share in [duration], with the
  /// [leaving] parts going and the [arriving] parts coming.
  const RoomChange(
    this.shares, {
    required this.duration,
    this.arriving = const [],
    this.leaving = const [],
  });

  /// The share every room ends at.
  final Map<Room, double> shares;

  /// How long the rooms take when they move.
  final Duration duration;

  /// The parts that come, once the rooms look there.
  final List<Choreographer> arriving;

  /// The parts that go, from the start.
  final List<Choreographer> leaving;

  static const _curve = Spring();

  /// How long the rooms take from where they stand at [ref]: no time when
  /// every room is at its share already.
  Duration _travel(AnimationRef ref) =>
      shares.entries.any(
        (room) => ref.signals.read(room.key.share) != room.value,
      )
      ? duration
      : Duration.zero;

  Duration _start(AnimationRef ref) => _travel(ref) * Spring.there;

  @override
  Duration arrival(AnimationRef ref) {
    final arrived = [
      for (final part in arriving)
        if (part is ArrivingChoreographer) part.arrival(ref),
    ].fold(Duration.zero, (latest, part) => part > latest ? part : latest);
    return _start(ref) + arrived;
  }

  @override
  Performer generate(AnimationRef ref) {
    final travel = _travel(ref);
    return [
      for (final MapEntry(key: room, value: to) in shares.entries)
        room.share(to, travel, curve: _curve),
      ...leaving,
      for (final part in arriving) part.delayed(travel * Spring.there),
    ].all().generate(ref);
  }
}

/// The part of a room in a layout, as large along the room's axes as it
/// has opened: the [child] is laid out at its own size and takes its share
/// of it, standing at [alignment] in what it takes.
///
/// [RoomBox.share] takes a share that follows from other state, and
/// [RoomBox] the share of a [Room]. Across the axes the [child] gets the
/// constraints the box gets, so a part that fills the height of a row
/// keeps filling it, and a closed room still takes the part's size across
/// its axes. With [clip], the part is cut at the edges of its room until
/// the room looks there, the moment a [Room.show] lets the part arrive, so
/// the part's entrance can reach past its edges. With [fade], the part
/// fades with the share.
sealed class RoomBox extends StatelessWidget {
  /// The part of [room], showing [child].
  const factory RoomBox(
    Room room, {
    required Widget child,
    AlignmentGeometry alignment,
    bool clip,
    bool fade,
    Key? key,
  }) = _RoomOf;

  /// A part that takes [share] of its room along [axes], for a room whose
  /// share follows from other state rather than a [Room] of its own: a
  /// line of code that a diff adds, a column of a board that grows, a
  /// label that unfolds with its card.
  const factory RoomBox.share(
    double share, {
    required Set<Axis> axes,
    required Widget child,
    AlignmentGeometry alignment,
    bool clip,
    bool fade,
    Key? key,
  }) = _Shared;

  const RoomBox._({
    required this.child,
    this.alignment = Alignment.topCenter,
    this.clip = false,
    this.fade = false,
    super.key,
  });

  /// Where the part stands in the room it takes.
  final AlignmentGeometry alignment;

  /// Whether the part is cut at the edges of its room until the room
  /// looks there.
  final bool clip;

  /// Whether the part fades with the share: invisible in a closed room,
  /// fully there in an open one.
  final bool fade;

  /// The part that takes the room.
  final Widget child;

  /// How far a room has opened when it looks there: a glide ([Spring]) has
  /// come nine tenths of the way by [Spring.there], when [RoomChange] lets
  /// the parts arrive.
  static const _looksThere = 0.9;
}

class _Shared extends RoomBox {
  const _Shared(
    this.share, {
    required this.axes,
    required super.child,
    super.alignment,
    super.clip,
    super.fade,
    super.key,
  }) : super._();

  final double share;
  final Set<Axis> axes;

  @override
  Widget build(BuildContext context) => ClipRect(
    clipBehavior: clip && share < RoomBox._looksThere
        ? Clip.hardEdge
        : Clip.none,
    child: _Opening(
      share: share,
      axes: axes,
      alignment: alignment.resolve(Directionality.maybeOf(context)),
      child: fade
          ? Opacity(opacity: share.clamp(0.0, 1.0), child: child)
          : child,
    ),
  );
}

class _RoomOf extends RoomBox {
  const _RoomOf(
    this.room, {
    required super.child,
    super.alignment,
    super.clip,
    super.fade,
    super.key,
  }) : super._();

  final Room room;

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) => RoomBox.share(
      ref.watch(room.share),
      axes: room.axes,
      alignment: alignment,
      clip: clip,
      fade: fade,
      child: child,
    ),
  );
}

class _Opening extends SingleChildRenderObjectWidget {
  const _Opening({
    required this.share,
    required this.axes,
    required this.alignment,
    super.child,
  });

  final double share;
  final Set<Axis> axes;
  final Alignment alignment;

  @override
  _RenderOpening createRenderObject(BuildContext context) =>
      _RenderOpening(share: share, axes: axes, alignment: alignment);

  @override
  void updateRenderObject(BuildContext context, _RenderOpening renderObject) {
    renderObject
      ..share = share
      ..axes = axes
      ..alignment = alignment;
  }
}

/// Lays its child out at any size up to the incoming limit along [axes]
/// and with the incoming constraints across them, and takes [share] of the
/// child's extent along [axes].
class _RenderOpening extends RenderShiftedBox {
  _RenderOpening({
    required double share,
    required Set<Axis> axes,
    required Alignment alignment,
  }) : _share = share,
       _axes = axes,
       _alignment = alignment,
       super(null);

  double get share => _share;
  double _share;
  set share(double value) {
    if (value == _share) return;
    _share = value;
    markNeedsLayout();
  }

  Set<Axis> get axes => _axes;
  Set<Axis> _axes;
  set axes(Set<Axis> value) {
    if (setEquals(value, _axes)) return;
    _axes = value;
    markNeedsLayout();
  }

  Alignment get alignment => _alignment;
  Alignment _alignment;
  set alignment(Alignment value) {
    if (value == _alignment) return;
    _alignment = value;
    markNeedsLayout();
  }

  bool get _wide => _axes.contains(Axis.horizontal);
  bool get _tall => _axes.contains(Axis.vertical);

  /// The share of the child's extent the box takes along [axis].
  double _along(Axis axis) => _axes.contains(axis) ? math.max(0, _share) : 1;

  BoxConstraints _childConstraints(BoxConstraints constraints) => constraints
      .copyWith(minWidth: _wide ? 0 : null, minHeight: _tall ? 0 : null);

  Size _sizeFor(Size child) => Size(
    child.width * _along(Axis.horizontal),
    child.height * _along(Axis.vertical),
  );

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final child = this.child;
    if (child == null) return constraints.smallest;
    return constraints.constrain(
      _sizeFor(child.getDryLayout(_childConstraints(constraints))),
    );
  }

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    child.layout(_childConstraints(constraints), parentUsesSize: true);
    size = constraints.constrain(_sizeFor(child.size));
    (child.parentData! as BoxParentData).offset = _alignment.alongOffset(
      Offset(size.width - child.size.width, size.height - child.size.height),
    );
  }

  @override
  double computeMinIntrinsicWidth(double height) =>
      (child?.getMinIntrinsicWidth(height) ?? 0) * _along(Axis.horizontal);

  @override
  double computeMaxIntrinsicWidth(double height) =>
      (child?.getMaxIntrinsicWidth(height) ?? 0) * _along(Axis.horizontal);

  @override
  double computeMinIntrinsicHeight(double width) =>
      (child?.getMinIntrinsicHeight(width) ?? 0) * _along(Axis.vertical);

  @override
  double computeMaxIntrinsicHeight(double width) =>
      (child?.getMaxIntrinsicHeight(width) ?? 0) * _along(Axis.vertical);
}
