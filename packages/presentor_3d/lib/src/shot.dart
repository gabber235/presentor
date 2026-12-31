import "dart:math";

import "package:collection/collection.dart";
import "package:flutter/animation.dart";
import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart" show FlowCurve;
import "package:presentor_3d/src/axes.dart";
import "package:presentor_3d/src/solid.dart";
import "package:presentor_3d/src/spot.dart";
import "package:vector_math/vector_math.dart"
    show Matrix4, Vector3, degrees2Radians;

part "shots/edits.dart";
part "shots/path.dart";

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

  /// This shot with the camera, and what it looks at, [x], [y] and [z] pixels
  /// further on: for a camera that shakes with what it stands on.
  Shot shifted(double x, double y, double z) => _ShiftedShot(this, x, y, z);

  /// This shot as something has it that stands at [place]: for a space around a
  /// thing that flies or drives, in which that thing stays where it is and the
  /// camera moves instead.
  ///
  /// ```dart
  /// follows: Signal.derived(
  ///   (signals) => flight.at(signals.read(time)).relativeTo(signals.read(plane)),
  ///   initialValue: flight.from,
  /// ),
  /// ```
  Shot relativeTo(Spot place) => _RelativeShot(this, place);

  /// Where the camera is for a picture of [size], when [around] gives the
  /// middle of a solid and how far it reaches from there, in the engine's
  /// axes.
  @internal
  Sight resolve(Size size, (Vector3, double)? Function(Solid solid) around);

  /// What there is to change in it, by name.
  @internal
  Map<String, double> get numbers;

  /// Whether it has [numbers] to change. One that is worked out from others
  /// has none.
  @internal
  bool get hasNumbers => true;

  /// This shot with other [numbers], all of them.
  @internal
  Shot having(Map<String, double> numbers);

  /// This shot from [turn] degrees further around what it shows and [tilt]
  /// degrees further from straight above, or null when it has one way to look.
  @internal
  Shot? orbited(double turn, double tilt) => null;

  /// This shot with what it shows [factor] times as large.
  @internal
  Shot closer(double factor);

  /// The point of the space in its middle, in pixels, or null when it follows
  /// a solid or shows all of the page.
  @internal
  (double, double, double)? get middle => null;

  /// This shot with the point [x], [y] in its [middle].
  @internal
  Shot around(double x, double y) => this;

  /// The path it is a moment of, or null when it is of none.
  @internal
  PathMoment? get moment => null;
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
    this.roll = 0,
  });

  /// Looks from [eye] at something [far] away.
  factory Sight.from(
    Vector3 eye, {
    required double far,
    required double turn,
    required double tilt,
    required double lens,
    double roll = 0,
  }) => Sight(
    middle: eye - engineWayAt(turn, tilt).scaled(far),
    turn: turn,
    tilt: tilt,
    height: heightAt(far, lens),
    lens: lens,
    roll: roll,
  );

  /// How much [lens] shows from the top to the bottom of the picture of what
  /// is [far] away.
  static double heightAt(double far, double lens) =>
      2 * far * tan(lens / 2 * degrees2Radians);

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

  /// Degrees the camera leans over to its right.
  final double roll;

  /// How far the camera is from [middle].
  double get distance => height / 2 / tan(lens / 2 * degrees2Radians);

  /// From [middle] to the camera.
  Vector3 get back => engineWayAt(turn, tilt);

  /// Where the camera is.
  Vector3 get eye => middle + back.scaled(distance);

  /// What is up in the picture.
  Vector3 get up {
    final level = engineWayAt(turn, tilt - 90);
    if (roll == 0) return level;
    return level.scaled(cosOf(roll)) + level.cross(back).scaled(sinOf(roll));
  }

  /// What is to the right in the picture.
  Vector3 get right => up.cross(back);

  /// This view from a place that is [by] further on.
  Sight shifted(Vector3 by) => Sight(
    middle: middle + by,
    turn: turn,
    tilt: tilt,
    height: height,
    lens: lens,
    roll: roll,
  );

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
      roll: mix(roll, other.roll),
    );
  }

  /// Where [point] is in a picture of [size] and how far from the camera, or
  /// null when it is behind the camera.
  (Offset, double)? project(Vector3 point, Size size) {
    final at = toCamera.transformed3(point);
    if (at.z > -1e-3) return null;
    final scale = size.height * distance / height;
    return (
      Offset(
        size.width / 2 + at.x / -at.z * scale,
        size.height / 2 - at.y / -at.z * scale,
      ),
      -at.z,
    );
  }

  /// The point that is seen at [at] in a picture of [size], on the plane
  /// through [through] that faces along [facing], or null when the plane is
  /// not to be seen there.
  Vector3? meet(
    Offset at,
    Size size, {
    required Vector3 through,
    required Vector3 facing,
  }) {
    final scale = size.height * distance / height;
    final way =
        right.scaled((at.dx - size.width / 2) / scale) +
        up.scaled((size.height / 2 - at.dy) / scale) -
        back;
    final along = way.dot(facing);
    if (along.abs() < 1e-3 * way.length) return null;
    final far = (through - eye).dot(facing) / along;
    return far <= 0 ? null : eye + way.scaled(far);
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

/// The camera goes no lower than nearly level with the page, and not over the
/// top to the other side.
double _tilted(double tilt) => tilt.clamp(0, 89);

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
  Map<String, double> get numbers => {
    if (part case final part?) ...{
      "x": part.center.dx,
      "y": part.center.dy,
      "width": part.width,
      "height": part.height,
    },
    "lens": lens,
  };

  @override
  Shot having(Map<String, double> numbers) => _PageShot(
    part: part == null
        ? null
        : Rect.fromCenter(
            center: Offset(numbers["x"]!, numbers["y"]!),
            width: numbers["width"]!,
            height: numbers["height"]!,
          ),
    lens: numbers["lens"]!,
  );

  @override
  Shot closer(double factor) => switch (part) {
    null => this,
    final part => _PageShot(
      part: Rect.fromCenter(
        center: part.center,
        width: part.width / factor,
        height: part.height / factor,
      ),
      lens: lens,
    ),
  };

  @override
  (double, double, double)? get middle => switch (part?.center) {
    null => null,
    final center => (center.dx, center.dy, 0),
  };

  @override
  Shot around(double x, double y) =>
      _PageShot(part: part?.shift(Offset(x, y) - part!.center), lens: lens);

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

  _SubjectShot _with({double? turn, double? tilt, double? fill}) =>
      _SubjectShot(
        subject,
        turn: turn ?? this.turn,
        tilt: tilt ?? this.tilt,
        fill: fill ?? this.fill,
        lens: lens,
      );

  @override
  Map<String, double> get numbers => {
    "turn": turn,
    "tilt": tilt,
    "fill": fill,
    "lens": lens,
  };

  @override
  Shot having(Map<String, double> numbers) => _SubjectShot(
    subject,
    turn: numbers["turn"]!,
    tilt: numbers["tilt"]!,
    fill: numbers["fill"]!,
    lens: numbers["lens"]!,
  );

  @override
  Shot orbited(double turn, double tilt) =>
      _with(turn: this.turn + turn, tilt: _tilted(this.tilt + tilt));

  @override
  Shot closer(double factor) => _with(fill: fill * factor);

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

  @override
  Map<String, double> get numbers => {
    "x": x,
    "y": y,
    "z": z,
    "turn": turn,
    "tilt": tilt,
    "height": height,
    "lens": lens,
  };

  @override
  Shot having(Map<String, double> numbers) => _PointShot(
    numbers["x"]!,
    numbers["y"]!,
    z: numbers["z"]!,
    turn: numbers["turn"]!,
    tilt: numbers["tilt"]!,
    height: numbers["height"]!,
    lens: numbers["lens"]!,
  );

  @override
  Shot orbited(double turn, double tilt) => having({
    ...numbers,
    "turn": this.turn + turn,
    "tilt": _tilted(this.tilt + tilt),
  });

  @override
  Shot closer(double factor) => having({...numbers, "height": height / factor});

  @override
  (double, double, double) get middle => (x, y, z);

  @override
  Shot around(double x, double y) => having({...numbers, "x": x, "y": y});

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
      height: Sight.heightAt(far, lens),
      lens: lens,
    );
  }

  @override
  Map<String, double> get numbers => {
    "x": from.$1,
    "y": from.$2,
    "z": from.$3,
    "to x": to.$1,
    "to y": to.$2,
    "to z": to.$3,
    "lens": lens,
  };

  @override
  Shot having(Map<String, double> numbers) => _ExactShot(
    (numbers["x"]!, numbers["y"]!, numbers["z"]!),
    to: (numbers["to x"]!, numbers["to y"]!, numbers["to z"]!),
    lens: numbers["lens"]!,
  );

  /// This shot with the camera [way] from what it looks at.
  Shot _at(Vector3 way) {
    final eye = enginePoint(to.$1, to.$2, to.$3) + way;
    return _ExactShot(
      (eye.x / unitsPerPixel, eye.z / unitsPerPixel, eye.y / unitsPerPixel),
      to: to,
      lens: lens,
    );
  }

  Vector3 get _way =>
      enginePoint(from.$1, from.$2, from.$3) - enginePoint(to.$1, to.$2, to.$3);

  @override
  Shot orbited(double turn, double tilt) {
    final way = _way;
    final now = atan2(way.x, way.z) / degrees2Radians;
    final high = acos((way.y / way.length).clamp(-1.0, 1.0)) / degrees2Radians;
    return _at(
      engineWayAt(now + turn, _tilted(high + tilt)).scaled(way.length),
    );
  }

  @override
  Shot closer(double factor) => _at(_way.scaled(1 / factor));

  @override
  (double, double, double) get middle => to;

  @override
  Shot around(double x, double y) => _ExactShot(
    (from.$1 + x - to.$1, from.$2 + y - to.$2, from.$3),
    to: (x, y, to.$3),
    lens: lens,
  );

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

/// A shot that is worked out from others, so that it has no numbers that
/// anyone could change.
abstract class _MadeShot extends Shot {
  const _MadeShot();

  @override
  bool get hasNumbers => false;

  @override
  Map<String, double> get numbers => throw _unnamed;

  @override
  Shot having(Map<String, double> numbers) => throw _unnamed;

  @override
  Shot closer(double factor) => throw _unnamed;

  static StateError get _unnamed =>
      StateError("A shot on the way has no numbers of its own");
}

class _ShiftedShot extends _MadeShot {
  const _ShiftedShot(this.shot, this.x, this.y, this.z);

  final Shot shot;
  final double x;
  final double y;
  final double z;

  @override
  Sight resolve(Size size, (Vector3, double)? Function(Solid solid) around) =>
      shot.resolve(size, around).shifted(enginePoint(x, y, z));

  @override
  PathMoment? get moment =>
      shot.moment?._seen((shot) => _ShiftedShot(shot, x, y, z));

  @override
  bool operator ==(Object other) =>
      other is _ShiftedShot &&
      other.shot == shot &&
      other.x == x &&
      other.y == y &&
      other.z == z;

  @override
  int get hashCode => Object.hash(shot, x, y, z);

  @override
  String toString() => "$shot, shifted by $x, $y, $z";
}

class _RelativeShot extends _MadeShot {
  const _RelativeShot(this.shot, this.place);

  final Shot shot;
  final Spot place;

  @override
  Sight resolve(Size size, (Vector3, double)? Function(Solid solid) around) {
    final from = place.toParent;
    final sight = shot.resolve(size, (solid) {
      final found = around(solid);
      if (found == null) return null;
      return (from.transformed3(found.$1), found.$2 * place.scale);
    });
    final into = Matrix4.inverted(from);
    Vector3 way(Vector3 way) => into.rotated3(way).normalized();
    final back = way(sight.back);
    final up = way(sight.up);
    final turn = atan2(back.x, back.z) / degrees2Radians;
    final tilt = acos(back.y.clamp(-1.0, 1.0)) / degrees2Radians;
    final level = engineWayAt(turn, tilt - 90);
    return Sight(
      middle: into.transformed3(sight.middle),
      turn: turn,
      tilt: tilt,
      height: sight.height / place.scale,
      lens: sight.lens,
      roll: atan2(up.dot(level.cross(back)), up.dot(level)) / degrees2Radians,
    );
  }

  @override
  PathMoment? get moment =>
      shot.moment?._seen((shot) => _RelativeShot(shot, place));

  @override
  bool operator ==(Object other) =>
      other is _RelativeShot && other.shot == shot && other.place == place;

  @override
  int get hashCode => Object.hash(shot, place);

  @override
  String toString() => "$shot, seen from $place";
}

class _BetweenShots extends _MadeShot {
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
