import "package:flutter/foundation.dart";
import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/src/render/solid_view.dart";
import "package:presentor_3d/src/shape.dart";
import "package:presentor_3d/src/space.dart";
import "package:presentor_3d/src/spot.dart";

/// A thing with depth that stands in a [Space]: an actor like every other,
/// that enters, moves, leaves, is part of a [Pose] and carries on between
/// slides, whose place is a [Spot].
///
/// ```dart
/// final unit = Solid(
///   "unit",
///   const Spot(960, 540, depth: 0),
///   (read) => const Shape.box(720, 300, 70, corner: 18, edge: 5, surface: steel),
///   space: room,
///   page: (context) => const UnitDrawing(),
///   parts: ports,
/// );
///
/// yield unit.enter();
/// yield unit.to(const Spot(960, 540, z: 200, tilt: 60, turn: -20), 1400.ms);
/// ```
///
/// While everything in its space lies flat and the camera faces the page, a
/// solid is an ordinary drawing: its [page], or the outline of its shape in
/// its own colour. It has a mesh and light only once something leaves the
/// page.
class Solid extends PlacedActor<Spot> {
  /// A solid called [name] that starts at [place] with the shape that
  /// [shape] works out. It stands in [space], or in the solid that names it
  /// in its [parts].
  ///
  /// With [follows] its place is worked out by a signal of its own, such as
  /// that of something that flies along while a story goes on, and [to] has
  /// nothing to move.
  Solid(
    String name,
    Spot place,
    this.shape, {
    this._follows,
    this.space,
    this.page,
    this.onTap,
    this.parts = const [],
    super.order,
  }) : super(name, place, tween: Spot.tween) {
    for (final part in parts) {
      if (part._whole != null || part.space != null) {
        throw ArgumentError(
          '"${part.name}" cannot be a part of "$name": it already stands in '
          '"${(part._whole ?? part.space)!.name}".',
        );
      }
      part._whole = this;
    }
  }

  final Signal<Spot>? _follows;

  @override
  Signal<Spot> get place => _follows ?? super.place;

  /// Works out its shape from the signals it reads, with its middle at the
  /// place of the solid. An equal shape keeps its mesh.
  final Shape Function(SignalReader read) shape;

  /// The space it stands in, or null for a part of another solid.
  final Space? space;

  /// What is printed on its upper side: any widget, laid out at the size of
  /// that side in pixels of the slide. It stays a live widget that takes
  /// clicks, also on a surface that is turned or bent. On a surface whose
  /// colour lets light through, what it leaves open lets light through too,
  /// as letters on a window do.
  ///
  /// It is built again when something it looks up changes: a signal or knob it
  /// watches, as in a [ConsumerBuilder], or what it takes from its context, such
  /// as the theme. A slide that is built again with the same solid leaves it as
  /// it is, so a variable it only closes over goes stale.
  final WidgetBuilder? page;

  /// What a click on it does, or on a part of it that does not take clicks
  /// itself, wherever it is and while it moves.
  final void Function(WidgetRef ref)? onTap;

  /// The solids that stand on it. They enter and leave with it and move
  /// along with it, and each has moves of its own on top.
  final List<Solid> parts;

  Solid? _whole;

  /// The solid this one is a part of, or null when it stands in a space.
  Solid? get whole => _whole;

  /// The space it stands in, on its own or with what it is a part of.
  ///
  /// Throws a [FlutterError] when it stands in none.
  @internal
  Space get room =>
      _whole?.room ??
      space ??
      (throw FlutterError(
        'The solid "$name" stands nowhere.\n'
        "Give it a space, or name it in the parts of another solid.",
      ));

  @override
  List<Actor> get members => [
    for (final part in parts) ...[part, ...part.members],
  ];

  /// The parts are there with it, unless a script hides one afterwards.
  @override
  Script? get arrival => parts.isEmpty
      ? null
      : [
          for (final part in parts) ...[
            part.presence(1, Duration.zero),
            ?part.arrival,
          ],
        ].all();

  @override
  Actor? standsIn(DerivedSignals signals) => _whole ?? room;

  /// Moves it to [place] in [duration], out of the move it may still be in
  /// ([Signal.flow]).
  @override
  Script to(Spot place, Duration duration, {Curve curve = const FlowCurve()}) =>
      this.place.flow(place, duration, builder: tween, curve: curve);

  @override
  Widget build(BuildContext context) => SolidView(this);
}
