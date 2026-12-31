import "dart:math";

import "package:flutter/animation.dart";
import "package:flutter/foundation.dart";
import "package:presentor_3d/src/axes.dart";
import "package:vector_math/vector_math.dart" show Matrix4, degrees2Radians;

/// Where a solid stands in its space, or in the solid it is a part of: its
/// middle at [x], [y] of the slide and its underside [z] above the page.
///
/// ```dart
/// unit.to(const Spot(960, 540, tilt: 60, turn: -20), 1200.ms);
/// ```
@immutable
class Spot {
  /// Creates the spot at [x], [y], [z] above the page.
  const Spot(
    this.x,
    this.y, {
    this.z = 0,
    this.turn = 0,
    this.tilt = 0,
    this.roll = 0,
    this.scale = 1,
    this.depth = 1,
  });

  /// The spot at [x], [y], [z] of something that stands up from a surface
  /// facing the way [out], as a knob does on the front of a radio.
  factory Spot.facing(
    double x,
    double y,
    double z, {
    required (double, double, double) out,
  }) {
    final (across, down, high) = out;
    final aside = sqrt(across * across + down * down);
    return Spot(
      x,
      y,
      z: z,
      turn: aside == 0 ? 0 : atan2(-across, down) / degrees2Radians,
      tilt: atan2(aside, high) / degrees2Radians,
    );
  }

  /// The spot [t] of the way from [a] to [b], each value on its own.
  factory Spot.lerp(Spot a, Spot b, double t) {
    if (t == 1) return b;
    double mix(double a, double b) => a + (b - a) * t;
    return Spot(
      mix(a.x, b.x),
      mix(a.y, b.y),
      z: mix(a.z, b.z),
      turn: mix(a.turn, b.turn),
      tilt: mix(a.tilt, b.tilt),
      roll: mix(a.roll, b.roll),
      scale: mix(a.scale, b.scale),
      depth: mix(a.depth, b.depth),
    );
  }

  /// Pixels of the slide from the left.
  final double x;

  /// Pixels of the slide from the top.
  final double y;

  /// Pixels out of the page, towards the viewer.
  final double z;

  /// Degrees around the way out of the page, clockwise as seen on the slide.
  final double turn;

  /// Degrees its far edge is lifted: at 90 it stands upright and what was its
  /// top faces the lower edge of the slide.
  final double tilt;

  /// Degrees its right edge is lowered.
  final double roll;

  /// How large it is, 1 for its own size.
  final double scale;

  /// How much of its height it has: at 0 it lies in the page as a flat
  /// drawing, at 1 it is as high as its shape.
  final double depth;

  /// This spot with some values replaced.
  Spot copyWith({
    double? x,
    double? y,
    double? z,
    double? turn,
    double? tilt,
    double? roll,
    double? scale,
    double? depth,
  }) => Spot(
    x ?? this.x,
    y ?? this.y,
    z: z ?? this.z,
    turn: turn ?? this.turn,
    tilt: tilt ?? this.tilt,
    roll: roll ?? this.roll,
    scale: scale ?? this.scale,
    depth: depth ?? this.depth,
  );

  /// This spot moved, turned and grown by [change], which leaves it as it is
  /// when it is `Spot(0, 0)`. Use it to let Studio change a place that is
  /// worked out:
  ///
  /// ```dart
  /// final aside = kite.spotKnob("aside", const Spot(0, 0));
  ///
  /// final kite = Solid(
  ///   "kite",
  ///   ...
  ///   follows: Signal.derived(
  ///     (signals) => flight(signals.read(time)).changed(signals.read(aside)),
  ///     initialValue: flight(0),
  ///   ),
  /// );
  /// ```
  Spot changed(Spot change) => Spot(
    x + change.x,
    y + change.y,
    z: z + change.z,
    turn: turn + change.turn,
    tilt: tilt + change.tilt,
    roll: roll + change.roll,
    scale: scale * change.scale,
    depth: depth * change.depth,
  );

  /// The change that makes this spot out of [other] ([changed]).
  @internal
  Spot changeOf(Spot other) => Spot(
    x - other.x,
    y - other.y,
    z: z - other.z,
    turn: turn - other.turn,
    tilt: tilt - other.tilt,
    roll: roll - other.roll,
    scale: other.scale == 0 ? 1 : scale / other.scale,
    depth: other.depth == 0 ? 1 : depth / other.depth,
  );

  /// The tween of a move from [begin] to [end].
  static Tween<Spot> tween(Spot begin, Spot end) =>
      _SpotTween(begin: begin, end: end);

  /// From the engine's axes about the solid to those about what it stands in.
  Matrix4 get toParent => Matrix4.identity()
    ..setTranslation(enginePoint(x, y, z))
    ..rotateY(-turn * degrees2Radians)
    ..rotateX(tilt * degrees2Radians)
    ..rotateZ(-roll * degrees2Radians)
    ..scaleByDouble(scale, scale * (depth < flat ? flat : depth), scale, 1);

  /// Where the point [x], [y], [z] of a solid that stands here is, in pixels of
  /// what it stands in.
  (double, double, double) carry(double x, double y, double z) {
    final at = toParent.transformed3(enginePoint(x, y, z));
    return (at.x / unitsPerPixel, at.z / unitsPerPixel, at.y / unitsPerPixel);
  }

  /// From the slide about the solid to the slide about what it stands in, as
  /// seen from straight above.
  Matrix4 get onPage {
    final m = toParent.storage;
    return Matrix4(
      m[0],
      m[2],
      0,
      0, //
      m[8],
      m[10],
      0,
      0, //
      0,
      0,
      1,
      0, //
      x,
      y,
      0,
      1,
    );
  }

  /// The depth of a solid that lies in the page: a shape without any height
  /// has no sides that light could fall on.
  static const flat = .001;

  List<double> get _values => [x, y, z, turn, tilt, roll, scale, depth];

  @override
  bool operator ==(Object other) =>
      other is Spot && listEquals(other._values, _values);

  @override
  int get hashCode => Object.hashAll(_values);

  @override
  String toString() =>
      "Spot($x, $y, z: $z, turn: $turn, tilt: $tilt, roll: $roll, "
      "scale: $scale, depth: $depth)";
}

class _SpotTween extends Tween<Spot> {
  _SpotTween({super.begin, super.end});

  @override
  Spot lerp(double t) => Spot.lerp(begin!, end!, t);
}
