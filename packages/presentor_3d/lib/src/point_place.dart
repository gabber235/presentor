import "package:flutter/rendering.dart";
import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/src/render/space_view.dart";
import "package:presentor_3d/src/solid.dart";
import "package:presentor_3d/src/space.dart";
import "package:vector_math/vector_math.dart" show Vector3;

/// Places for ordinary actors at a point of a solid.
extension SolidPointPlaces on Solid {
  /// The place of a flat actor, such as a label or a graph, whose [pivot]
  /// stays at the point [x], [y], [z] of this solid: pixels from its middle
  /// and its underside, in its own directions.
  ///
  /// The actor keeps facing the viewer and stays as sharp as anything on the
  /// slide. What stands nearer to the camera than the point covers it, unless
  /// it is [over] everything.
  ///
  /// ```dart
  /// final label = BoxActor("label", unit.point(0, -150, 80), drawLabel);
  /// ```
  Place point(
    double x,
    double y,
    double z, {
    Alignment pivot = Alignment.bottomCenter,
    Offset gap = Offset.zero,
    bool over = false,
  }) => SolidPoint(this, x, y, z, pivot, gap, over: over).inside(_space);

  Space get _space {
    var solid = this;
    while (solid.whole != null) {
      solid = solid.whole!;
    }
    return solid.space ??
        (throw FlutterError(
          'The solid "$name" stands in no space, so it has no points.',
        ));
  }
}

/// A point of a solid, see [SolidPointPlaces.point].
class SolidPoint extends ViewPlace {
  /// Creates the place at a point of [solid].
  const SolidPoint(
    this.solid,
    this.x,
    this.y,
    this.z,
    this.pivot,
    this.gap, {
    required this.over,
  });

  /// The solid it follows.
  final Solid solid;

  /// Pixels from the middle of the solid to the right.
  final double x;

  /// Pixels from the middle of the solid down its page.
  final double y;

  /// Pixels above its underside.
  final double z;

  /// Which point of the actor stands there.
  final Alignment pivot;

  /// How far the actor is moved on the slide from there.
  final Offset gap;

  /// Whether nothing covers it.
  final bool over;

  Projected? _seen(RenderBox view) =>
      RenderSpace.of(view)?.project(solid, Vector3(x, y, z));

  @override
  Offset? cornerIn(RenderBox view, Size own) {
    final seen = _seen(view);
    return seen == null ? null : seen.at + gap - pivot.alongSize(own);
  }

  @override
  void paintBefore(Canvas canvas, RenderBox view, Rect box) {
    if (over) return;
    final seen = _seen(view);
    if (seen == null) return;
    RenderSpace.of(view)!.paintNearer(canvas, seen.away);
  }

  @override
  bool operator ==(Object other) =>
      other is SolidPoint &&
      identical(other.solid, solid) &&
      other.x == x &&
      other.y == y &&
      other.z == z &&
      other.pivot == pivot &&
      other.gap == gap &&
      other.over == over;

  @override
  int get hashCode => Object.hash(solid, x, y, z, pivot, gap, over);
}
