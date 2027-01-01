import "dart:math";

import "package:vector_math/vector_math.dart";

/// How many of the engine's units one pixel of the slide is. The engine's
/// own tolerances, such as how far a shadow is pushed off a surface, are made
/// for things of a few units.
const unitsPerPixel = .01;

/// The point [x], [y], [z] of the slide in the engine's axes: its up is our
/// out of the page, and its towards the viewer is our down the page.
Vector3 enginePoint(double x, double y, double z) =>
    Vector3(x, z, y)..scale(unitsPerPixel);

/// A direction of the slide in the engine's axes.
Vector3 engineWay(double x, double y, double z) => Vector3(x, z, y);

/// The direction with [turn] and [tilt] in degrees, in the engine's axes: out
/// of the page without a tilt, along the page towards its lower edge with a
/// tilt of 90, and with a turn of 90 towards its right.
Vector3 engineWayAt(double turn, double tilt) => Matrix3.rotationY(
  turn * degrees2Radians,
).transformed(Vector3(0, cosOf(tilt), sinOf(tilt)));

/// The way back from [enginePoint] and [engineWayAt].
extension SlideAxes on Vector3 {
  /// This point of the engine in pixels of the slide.
  (double, double, double) get onSlide =>
      (x / unitsPerPixel, z / unitsPerPixel, y / unitsPerPixel);

  /// The turn and the tilt in degrees of this direction of the engine, for
  /// which the caller knows its [length].
  (double, double) turnAndTilt({double length = 1}) => (
    atan2(x, z) / degrees2Radians,
    acos((y / length).clamp(-1.0, 1.0)) / degrees2Radians,
  );
}

/// The sine of [degrees].
double sinOf(double degrees) => sin(degrees * degrees2Radians);

/// The cosine of [degrees].
double cosOf(double degrees) => sin((degrees + 90) * degrees2Radians);
