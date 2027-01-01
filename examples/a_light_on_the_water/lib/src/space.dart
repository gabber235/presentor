import "dart:math";

import "package:presentor_3d/presentor_3d.dart" show Spot;

/// A place or a direction: x east or right, y north or ahead, z up.
class V3 {
  const V3(this.x, this.y, this.z);

  static const zero = V3(0, 0, 0);
  static const up = V3(0, 0, 1);

  final double x;
  final double y;
  final double z;

  V3 operator +(V3 o) => V3(x + o.x, y + o.y, z + o.z);
  V3 operator -(V3 o) => V3(x - o.x, y - o.y, z - o.z);
  V3 operator *(double k) => V3(x * k, y * k, z * k);
  V3 operator -() => V3(-x, -y, -z);

  double dot(V3 o) => x * o.x + y * o.y + z * o.z;

  V3 cross(V3 o) => V3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x);

  double get length => sqrt(dot(this));

  V3 get unit => this * (1 / max(length, 1e-12));

  V3 towards(V3 o, double t) => this + (o - this) * t;

  /// Turned by [angle] around [axis], which has length one.
  V3 turned(V3 axis, double angle) {
    final c = cos(angle);
    final s = sin(angle);
    return this * c + axis.cross(this) * s + axis * (axis.dot(this) * (1 - c));
  }
}

/// Where a solid stands and how it is turned: [right], [ahead] and [up] are
/// its own directions in the world.
class Stance {
  const Stance(
    this.place, {
    this.right = const V3(1, 0, 0),
    this.ahead = const V3(0, 1, 0),
    this.up = V3.up,
    this.size = 1,
  });

  /// Flying at [heading], clockwise from north, with the nose up by [pitch]
  /// and the right wing down by [bank]. All angles are in radians.
  factory Stance.flying(
    V3 place, {
    double heading = 0,
    double pitch = 0,
    double bank = 0,
    double size = 1,
  }) {
    final level = V3(sin(heading), cos(heading), 0);
    final side = V3(cos(heading), -sin(heading), 0);
    final ahead = level.turned(side, pitch);
    final right = side.turned(ahead, bank);
    return Stance(
      place,
      right: right,
      ahead: ahead,
      up: right.cross(ahead),
      size: size,
    );
  }

  /// Moves things that were made around [rest] along to where [now] is.
  factory Stance.moving(Stance rest, Stance now) {
    V3 turned(V3 way) => now.way(rest.wayInside(way));
    return Stance(
      now.place - turned(rest.place),
      right: turned(const V3(1, 0, 0)),
      ahead: turned(const V3(0, 1, 0)),
      up: turned(V3.up),
    );
  }

  final V3 place;
  final V3 right;
  final V3 ahead;
  final V3 up;
  final double size;

  V3 at(V3 own) => place + way(own) * size;

  V3 way(V3 own) => right * own.x + ahead * own.y + up * own.z;

  V3 inside(V3 world) => wayInside(world - place) * (1 / size);

  V3 wayInside(V3 world) =>
      V3(world.dot(right), world.dot(ahead), world.dot(up));

  /// This stance as something has it that stands in [other].
  Stance within(Stance other) => Stance(
    other.inside(place),
    right: other.wayInside(right),
    ahead: other.wayInside(ahead),
    up: other.wayInside(up),
    size: size / other.size,
  );

  /// This stance with the change that a place on the slide gets by [change],
  /// as something has it that stands in [other]. It moves and turns around what
  /// is up there.
  Stance movedFor(Spot change, Stance other) {
    if (change == const Spot(0, 0)) return this;
    final angle = -change.turn * pi / 180;
    return Stance(
      place + other.way(V3(change.x * .001, -change.y * .001, change.z * .001)),
      right: right.turned(other.up, angle),
      ahead: ahead.turned(other.up, angle),
      up: up.turned(other.up, angle),
      size: size * change.scale,
    );
  }

  /// The other way round: how what it stands in stands in this.
  Stance get inverse => const Stance(V3.zero).within(this);

  /// Where a solid stands that stands so in the plane.
  Spot get onSlide {
    final (x, y, z) = spot(place);
    return Spot(
      plane.x + x,
      plane.y + y,
      z: z,
      turn: atan2(ahead.x, ahead.y) * 180 / pi,
      tilt: asin(ahead.z.clamp(-1.0, 1.0)) * 180 / pi,
      roll: -atan2(right.z, up.z) * 180 / pi,
      scale: size,
    );
  }
}

/// The one lens of the film: a place, a direction and a focal length in
/// pixels of the 1920 by 1080 canvas.
class Lens {
  const Lens(this.eye, this.right, this.up, this.ahead, this.focal);

  /// Looks from [eye] at [target], [field] degrees high, leaning [roll]
  /// radians to the right.
  factory Lens.look(V3 eye, V3 target, {double field = 40, double roll = 0}) {
    final ahead = (target - eye).unit;
    final side = ahead.cross(V3.up).unit;
    final right = side.turned(ahead, roll);
    return Lens(
      eye,
      right,
      right.cross(ahead),
      ahead,
      540 / tan(field * pi / 360),
    );
  }

  final V3 eye;
  final V3 right;
  final V3 up;
  final V3 ahead;
  final double focal;

  double depth(V3 at) => (at - eye).dot(ahead);

  /// Where [at] lands on the canvas; it has to be in front of the lens.
  Point<double> project(V3 at) {
    final way = at - eye;
    final scale = focal / way.dot(ahead);
    return Point(960 + way.dot(right) * scale, 540 - way.dot(up) * scale);
  }

  /// This lens, which stood in [stance], in the world around it.
  Lens outside(Stance stance) => Lens(
    stance.at(eye),
    stance.way(right),
    stance.way(up),
    stance.way(ahead),
    focal,
  );

  /// This lens with everything seen through it standing in [stance].
  Lens inside(Stance stance) => Lens(
    stance.inside(eye),
    stance.wayInside(right),
    stance.wayInside(up),
    stance.wayInside(ahead),
    focal,
  );
}

/// The plane is drawn at a pixel for every millimetre, with its nose up the
/// slide and its middle where the pilot sits.
const plane = Spot(960, -460);

/// A place in the plane, in metres to the right, ahead and up, as its solids
/// have it.
(double, double, double) spot(V3 at) =>
    (at.x * 1000, -at.y * 1000, at.z * 1000);
