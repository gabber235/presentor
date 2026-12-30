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
/// tilt of 90, and from there clockwise around with a turn, seen from above.
Vector3 engineWayAt(double turn, double tilt) => Matrix3.rotationY(
  turn * degrees2Radians,
).transformed(Vector3(0, cosOf(tilt), sinOf(tilt)));

/// The sine of [degrees].
double sinOf(double degrees) => sin(degrees * degrees2Radians);

/// The cosine of [degrees].
double cosOf(double degrees) => sin((degrees + 90) * degrees2Radians);
