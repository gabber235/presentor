import "dart:math";

import "space.dart";

/// A camera set up by hand: where it stands, where it points and how high its
/// picture is. Angles are in degrees; [bearing] is a compass bearing and
/// [tilt] is up from level.
class View {
  const View(this.eye, this.bearing, this.tilt, this.field, [this.roll = 0]);

  /// Looks at [target] from [far] away.
  View.at(
    V3 target,
    double far,
    this.bearing,
    this.tilt,
    this.field, [
    this.roll = 0,
  ]) : eye = target - _way(bearing, tilt) * far;

  /// What [lens] sees, with its bearing counted on from [near].
  factory View.through(Lens lens, double near) {
    final way = lens.ahead;
    final own = atan2(way.x, way.y) * 180 / pi;
    final bearing = own + 360 * ((near - own) / 360).round();
    final b = bearing * pi / 180;
    final level = V3(cos(b), -sin(b), 0);
    return View(
      lens.eye,
      bearing,
      asin(way.z) * 180 / pi,
      2 * atan(540 / lens.focal) * 180 / pi,
      atan2(lens.right.dot(way.cross(level)), lens.right.dot(level)) * 180 / pi,
    );
  }

  /// The first view, moved on to each next one by its share.
  static View mix(List<(View, double)> views) {
    var view = views.first.$1;
    for (final (next, share) in views.skip(1)) {
      if (share > 0) view = view.towards(next, share);
    }
    return view;
  }

  final V3 eye;
  final double bearing;
  final double tilt;
  final double field;
  final double roll;

  static V3 _way(double bearing, double tilt) {
    final b = bearing * pi / 180;
    final t = tilt * pi / 180;
    return V3(sin(b) * cos(t), cos(b) * cos(t), sin(t));
  }

  V3 get ahead => _way(bearing, tilt);

  View towards(View o, double t) => View(
    eye.towards(o.eye, t),
    bearing + (o.bearing - bearing) * t,
    tilt + (o.tilt - tilt) * t,
    field + (o.field - field) * t,
    roll + (o.roll - roll) * t,
  );

  View moved(V3 by) => View(eye + by, bearing, tilt, field, roll);

  Lens get lens {
    final b = bearing * pi / 180;
    final way = ahead;
    final side = V3(cos(b), -sin(b), 0).turned(way, roll * pi / 180);
    return Lens(eye, side, side.cross(way), way, 540 / tan(field * pi / 360));
  }
}
