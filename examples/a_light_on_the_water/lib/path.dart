import "dart:math";

import "pace.dart";
import "space.dart";
import "view.dart";

/// A camera described by what it looks at: a [target], how far it is and from
/// which side it is seen. A camera that moves from one aim to another goes
/// round in an arc and comes closer at an even pace, which a [View] that goes
/// in a straight line does not.
class Aim {
  const Aim(
    this.target,
    this.reach,
    this.bearing,
    this.tilt,
    this.field, [
    this.roll = 0,
  ]);

  /// [view] of something [far] away.
  Aim.of(View view, double far)
    : this(
        view.eye + view.ahead * far,
        log(far),
        view.bearing,
        view.tilt,
        view.field,
        view.roll,
      );

  /// Looks at [target] from [far] away.
  Aim.from(V3 target, double far, double bearing, double tilt, double field)
    : this(target, log(far), bearing, tilt, field);

  final V3 target;

  /// The logarithm of the distance.
  final double reach;
  final double bearing;
  final double tilt;
  final double field;
  final double roll;

  View get view => View.at(target, exp(reach), bearing, tilt, field, roll);

  /// This aim, which was taken in [stance], in the world around it. [stance]
  /// stands level, and what it turns by is counted from 0 to 360 degrees.
  Aim outside(Stance stance) => Aim(
    stance.at(target),
    reach,
    bearing + atan2(stance.ahead.x, stance.ahead.y) * 180 / pi % 360,
    tilt,
    field,
    roll,
  );

  Aim _plus(Aim to, Aim from, double share) => Aim(
    target + (to.target - from.target) * share,
    reach + (to.reach - from.reach) * share,
    bearing + (to.bearing - from.bearing) * share,
    tilt + (to.tilt - from.tilt) * share,
    field + (to.field - from.field) * share,
    roll + (to.roll - from.roll) * share,
  );
}

/// On the way to a view: when the camera leaves for it and how long it takes.
/// The view itself may move, such as one from behind a plane.
class Leg {
  const Leg(this.start, this.length, this.to);

  final double start;
  final double length;
  final Aim Function(double now) to;

  double share(double now) => settle((now - start) / length);
}

/// One camera on one path through views that were set up by hand.
///
/// Every [Leg] adds its own part of the way to all before it, so the next one
/// can leave long before the last one has arrived: the camera passes through
/// the view between them without stopping, and comes to rest where no next leg
/// has started. Speed and acceleration never jump, whatever overlaps.
class CameraPath {
  const CameraPath(this.from, this.legs);

  final Aim Function(double now) from;

  /// In the order in which they start.
  final List<Leg> legs;

  /// Seconds by which the look is ahead of the body.
  static const _lead = .16;

  /// Degrees of lean for every degree the look turns in a second.
  static const _lean = .075;
  static const _feels = .5;

  Aim _at(double now, double until) {
    var aim = from(now);
    var before = aim;
    for (final leg in legs) {
      if (until <= leg.start) break;
      final next = leg.to(now);
      aim = aim._plus(next, before, leg.share(until));
      before = next;
    }
    return aim;
  }

  /// What the camera looks at at [now].
  Aim aim(double now, double waiting) => Drift(waiting).on(_at(now, now));

  /// Where the camera is at [now], with [waiting] seconds of slow [Drift].
  View at(double now, double waiting) {
    final drift = Drift(waiting);
    final body = drift.on(_at(now, now));
    final look = drift.on(_at(now, now + _lead));
    final turning =
        (_at(now, now + _feels).bearing - _at(now, now - _feels).bearing) /
        (2 * _feels);
    return View(
      body.view.eye,
      look.bearing,
      look.tilt,
      look.field,
      look.roll + turning * _lean,
    );
  }
}

/// What a camera in the hand of someone who stands still does: it never quite
/// stops. It depends on the time that really passes, not on the story, so it
/// goes on while the film waits.
class Drift {
  const Drift(this.seconds);

  final double seconds;

  static const _gathers = 6.0;

  double _wave(double often, double from) =>
      .62 * sin(seconds * often + from) +
      .38 * sin(seconds * often * .57 + from * 2.3);

  Aim on(Aim aim) {
    final much = settle(seconds / _gathers);
    if (much == 0) return aim;
    final far = exp(aim.reach) * much;
    return Aim(
      aim.target +
          V3(_wave(.43, .4), _wave(.37, 2.1), _wave(.51, 4.0)) * (.007 * far),
      aim.reach + .010 * much * _wave(.33, 1.2),
      aim.bearing + .42 * much * _wave(.47, 2.9),
      aim.tilt + .26 * much * _wave(.39, .9),
      aim.field,
      aim.roll + .22 * much * _wave(.41, 5.1),
    );
  }
}
