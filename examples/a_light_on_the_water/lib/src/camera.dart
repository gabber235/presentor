import "dart:math";

import "package:presentor_3d/presentor_3d.dart";

import "pace.dart";
import "space.dart";

/// A camera in the cabin at [eye]: [bearing] degrees to the right of ahead,
/// [tilt] up from level, with a lens of [lens] degrees, looking at what is
/// [far] metres away.
Shot _inCabin(V3 eye, double bearing, double tilt, double lens, double far) {
  final b = bearing * pi / 180;
  final t = tilt * pi / 180;
  (double, double, double) onSlide(V3 at) => switch (spot(at)) {
    (final x, final y, final z) => (plane.x + x, plane.y + y, z),
  };
  return Shot.from(
    onSlide(eye),
    to: onSlide(eye + V3(sin(b) * cos(t), cos(b) * cos(t), sin(t)) * far),
    lens: lens,
  );
}

/// The one camera of the film. It is one path from the first picture to the
/// last. What it sees changes on the way; the path does not know.
final path = ShotPath(
  _inCabin(const V3(-.085, -1.0, 1.05), -19.2, 5.7, 40, 1.6),
  [
    // At the light ahead.
    ShotLeg(
      3.2,
      6.6,
      _inCabin(const V3(-.05, -.985, 1.055), -13.5, 1.6, 38, 1.6),
    ),
    // At the fuel gauges.
    ShotLeg(7.5, 5.6, _inCabin(const V3(.17, -.86, .84), 15.5, -31.5, 21, .58)),
    // Over the side, and along the wing.
    ShotLeg(11.6, 6.2, _inCabin(const V3(-.30, -.76, .92), -20, -33, 46, 1.4)),
    ShotLeg(14.6, 5.4, _inCabin(const V3(-.34, -.79, .91), -33, -20, 50, 1.4)),
    // At the one point of light.
    ShotLeg(
      16.6,
      7.2,
      _inCabin(const V3(-.07, -.94, 1.00), -11.5, .9, 32, 1.6),
    ),
  ],
  curve: const Settling(),
);
