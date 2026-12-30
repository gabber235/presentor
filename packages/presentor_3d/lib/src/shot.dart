import "dart:math";

import "package:flutter/animation.dart";
import "package:flutter/foundation.dart";
import "package:presentor_3d/src/axes.dart";
import "package:presentor_3d/src/solid.dart";
import "package:vector_math/vector_math.dart"
    show Matrix4, Vector3, degrees2Radians;

/// What the camera of a space shows: a subject, how large it is in the
/// picture and from where it is seen.
///
/// A shot names what to keep in the picture rather than where the camera
/// hangs, so it holds when the subject moves and in a picture of another
/// shape: [Shot.of] a solid, [Shot.at] a point of the slide or the [page]
/// itself. [Shot.from] hangs the camera at an exact point instead.
///
/// ```dart
/// yield room.look(Shot.of(unit, tilt: 65, turn: 20, fill: .6), 3.seconds);
/// ```
@immutable
sealed class Shot {
  const Shot();

  /// The page from straight above, so that the slide in a space of its own
  /// size looks as if it had no depth. With [part] that part of the page
  /// fills the picture.
  const factory Shot.page({Rect? part, double lens}) = _PageShot;

  /// [subject] from [turn] degrees around it and [tilt] degrees from
  /// straight above the page, filling the share [fill] of the picture. The
  /// camera follows it wherever it moves.
  const factory Shot.of(
    Solid subject, {
    double turn,
    double tilt,
    double fill,
    double lens,
  }) = _SubjectShot;

  /// The point [x], [y], [z] from [turn] and [tilt], as in [Shot.of], with
  /// [height] pixels of the slide in the height of the picture there.
  const factory Shot.at(
    double x,
    double y, {
    required double height,
    double z,
    double turn,
    double tilt,
    double lens,
  }) = _PointShot;

  /// From exactly the point [from] towards the point [to], each as x, y and
  /// z of the slide.
  const factory Shot.from(
    (double, double, double) from, {
    required (double, double, double) to,
    double lens,
  }) = _ExactShot;

  /// The lens of a shot that names none, in degrees from the top to the
  /// bottom of the picture.
  static const usualLens = 32.0;

  /// The shot [t] of the way from [a] to [b]. Both ends are worked out where
  /// their subjects are at that moment, so a move towards a solid that moves
  /// itself arrives with it.
  static Shot lerp(Shot a, Shot b, double t) => switch (t) {
    0 => a,
    1 => b,
    _ => _BetweenShots(a, b, t),
  };

  /// The tween of a move from [begin] to [end].
  static Tween<Shot> tween(Shot begin, Shot end) =>
      _ShotTween(begin: begin, end: end);

  /// Where the camera is for a picture of [size], when [around] gives the
  /// middle of a solid and how far it reaches from there, in the engine's
  /// axes.
  @internal
  Sight resolve(Size size, (Vector3, double)? Function(Solid solid) around);
}

/// A [Shot] worked out for one picture, in the engine's axes: the point it
/// looks at, from where, and how much of the space it shows there.
@internal
@immutable
class Sight {
  /// Creates a view of [middle].
  const Sight({
    required this.middle,
    required this.turn,
    required this.tilt,
    required this.height,
    required this.lens,
  });

  /// The point in the middle of the picture.
  final Vector3 middle;

  /// Degrees around the page.
  final double turn;

  /// Degrees from straight above the page.
  final double tilt;

  /// How much of the space the height of the picture shows at [middle].
  final double height;

  /// Degrees from the top to the bottom of the picture.
  final double lens;

  /// How far the camera is from [middle].
  double get distance => height / 2 / tan(lens / 2 * degrees2Radians);

  /// From [middle] to the camera.
  Vector3 get back => engineWayAt(turn, tilt);

  /// Where the camera is.
  Vector3 get eye => middle + back.scaled(distance);

  /// What is up in the picture.
  Vector3 get up => engineWayAt(turn, tilt - 90);

  /// This view and [other] mixed, [t] of the way. The height grows by equal
  /// factors, which looks like an even pace towards or away from something.
  Sight towards(Sight other, double t) {
    double mix(double a, double b) => a + (b - a) * t;
    return Sight(
      middle: middle + (other.middle - middle).scaled(t),
      turn: mix(turn, other.turn),
      tilt: mix(tilt, other.tilt),
      height: height * pow(other.height / height, t),
      lens: mix(lens, other.lens),
    );
  }

  /// From the engine's axes to those of the camera, which looks along -z.
  Matrix4 get toCamera {
    final z = back;
    final y = up;
    final x = y.cross(z);
    final eye = this.eye;
    return Matrix4(
      x.x,
      y.x,
      z.x,
      0, //
      x.y,
      y.y,
      z.y,
      0, //
      x.z,
      y.z,
      z.z,
      0, //
      -x.dot(eye),
      -y.dot(eye),
      -z.dot(eye),
      1,
    );
  }
}

class _PageShot extends Shot {
  const _PageShot({this.part, this.lens = Shot.usualLens});

  final Rect? part;
  final double lens;

  @override
  Sight resolve(Size size, (Vector3, double)? Function(Solid solid) around) {
    final part = this.part ?? (Offset.zero & size);
    final aspect = size.isEmpty ? 1.0 : size.width / size.height;
    return Sight(
      middle: enginePoint(part.center.dx, part.center.dy, 0),
      turn: 0,
      tilt: 0,
      height: max(part.height, part.width / aspect) * unitsPerPixel,
      lens: lens,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is _PageShot && other.part == part && other.lens == lens;

  @override
  int get hashCode => Object.hash(part, lens);

  @override
  String toString() => "Shot.page(${part ?? "all of it"})";
}

class _SubjectShot extends Shot {
  const _SubjectShot(
    this.subject, {
    this.turn = 0,
    this.tilt = 60,
    this.fill = .5,
    this.lens = Shot.usualLens,
  });

  final Solid subject;
  final double turn;
  final double tilt;
  final double fill;
  final double lens;

  @override
  Sight resolve(Size size, (Vector3, double)? Function(Solid solid) around) {
    final found = around(subject);
    if (found == null) return const _PageShot().resolve(size, around);
    final (middle, reach) = found;
    final aspect = size.isEmpty ? 1.0 : size.width / size.height;
    return Sight(
      middle: middle,
      turn: turn,
      tilt: tilt,
      height: 2 * reach / min(1, aspect) / fill,
      lens: lens,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is _SubjectShot &&
      identical(other.subject, subject) &&
      other.turn == turn &&
      other.tilt == tilt &&
      other.fill == fill &&
      other.lens == lens;

  @override
  int get hashCode => Object.hash(subject, turn, tilt, fill, lens);

  @override
  String toString() =>
      "Shot.of(${subject.name}, turn: $turn, tilt: $tilt, fill: $fill)";
}

class _PointShot extends Shot {
  const _PointShot(
    this.x,
    this.y, {
    required this.height,
    this.z = 0,
    this.turn = 0,
    this.tilt = 60,
    this.lens = Shot.usualLens,
  });

  final double x;
  final double y;
  final double z;
  final double height;
  final double turn;
  final double tilt;
  final double lens;

  @override
  Sight resolve(Size size, (Vector3, double)? Function(Solid solid) around) =>
      Sight(
        middle: enginePoint(x, y, z),
        turn: turn,
        tilt: tilt,
        height: height * unitsPerPixel,
        lens: lens,
      );

  List<double> get _values => [x, y, z, height, turn, tilt, lens];

  @override
  bool operator ==(Object other) =>
      other is _PointShot && listEquals(other._values, _values);

  @override
  int get hashCode => Object.hashAll(_values);

  @override
  String toString() =>
      "Shot.at($x, $y, z: $z, height: $height, turn: $turn, tilt: $tilt)";
}

class _ExactShot extends Shot {
  const _ExactShot(this.from, {required this.to, this.lens = Shot.usualLens});

  final (double, double, double) from;
  final (double, double, double) to;
  final double lens;

  @override
  Sight resolve(Size size, (Vector3, double)? Function(Solid solid) around) {
    final eye = enginePoint(from.$1, from.$2, from.$3);
    final middle = enginePoint(to.$1, to.$2, to.$3);
    final back = eye - middle;
    final far = back.length;
    return Sight(
      middle: middle,
      turn: atan2(back.x, back.z) / degrees2Radians,
      tilt: acos((back.y / far).clamp(-1.0, 1.0)) / degrees2Radians,
      height: 2 * far * tan(lens / 2 * degrees2Radians),
      lens: lens,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is _ExactShot &&
      other.from == from &&
      other.to == to &&
      other.lens == lens;

  @override
  int get hashCode => Object.hash(from, to, lens);

  @override
  String toString() => "Shot.from($from, to: $to)";
}

class _BetweenShots extends Shot {
  const _BetweenShots(this.a, this.b, this.t);

  final Shot a;
  final Shot b;
  final double t;

  @override
  Sight resolve(Size size, (Vector3, double)? Function(Solid solid) around) =>
      a.resolve(size, around).towards(b.resolve(size, around), t);

  @override
  bool operator ==(Object other) =>
      other is _BetweenShots && other.a == a && other.b == b && other.t == t;

  @override
  int get hashCode => Object.hash(a, b, t);

  @override
  String toString() => "$t from $a to $b";
}

class _ShotTween extends Tween<Shot> {
  _ShotTween({super.begin, super.end});

  @override
  Shot lerp(double t) => Shot.lerp(begin!, end!, t);
}
