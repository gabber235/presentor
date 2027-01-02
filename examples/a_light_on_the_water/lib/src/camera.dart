import "dart:math";

import "package:presentor_3d/presentor_3d.dart";

import "chart.dart";
import "dials.dart";
import "flight.dart";
import "loose.dart";
import "pace.dart";
import "paper.dart";
import "score.dart";
import "space.dart";

const _degrees = pi / 180;

/// A camera in the cabin at [eye]: [bearing] degrees to the right of ahead,
/// [tilt] up from level, with a lens of [lens] degrees, looking at what is
/// [far] metres away.
Shot _inCabin(V3 eye, double bearing, double tilt, double lens, double far) =>
    _of(
      eye +
          along(bearing) * (cos(tilt * _degrees) * far) +
          V3.up * (sin(tilt * _degrees) * far),
      far,
      bearing,
      tilt,
      lens,
    );

/// A camera [far] metres from [target], which is a place in the frame of the
/// flight as the plane is, looking along [bearing] and [tilt] up from level.
Shot _of(V3 target, double far, double bearing, double tilt, double lens) {
  final (x, y, z) = spot(target);
  return Shot.at(
    plane.x + x,
    plane.y + y,
    z: z,
    height: 2000 * far * tan(lens / 2 * _degrees),
    turn: -bearing,
    tilt: 90 + tilt,
    lens: lens,
  );
}

/// What stands still while the camera goes over it, from the frame in which
/// the camera is worked out at the second [now].
Shot Function(V3, double, double, double, double) _over(double now) {
  final frame = Flight(now).frame;
  return (target, far, bearing, tilt, lens) =>
      _of(frame.inside(target), far, bearing - arrival, tilt, lens);
}

/// The one camera of the film, as it is at the second [now]. It is one path
/// from the first picture to the last. What it sees changes on the way; the
/// path does not know.
///
/// The camera goes along with what flies, so what it goes to is worked out
/// anew for every moment.
ShotPath path(double now) {
  final over = _over(now);
  return ShotPath(_still, [
    ..._cabin,
    ShotLeg(
      38.1,
      10.2,
      _of(const V3(3.4, -3.2, .1), 25, 152, -19, 37),
      name: "Around the two",
      id: "aroundTwo",
    ),
    ShotLeg(
      44.2,
      10,
      over(const V3(-1, -4, 0), 150, 345, -50, 38),
      name: "Down on the chart",
      id: "downOnChart",
    ),
    ShotLeg(
      49.4,
      9.6,
      over(const V3(-7, -11.5, 0), 68, 345, -54, 38),
      name: "The island",
      id: "island",
    ),
    ShotLeg(
      58.3,
      5.5,
      _withHim(over, now, 30, 26, -33, 42),
      name: "Beside the plane",
      id: "besidePlane",
    ),
    ShotLeg(
      60.9,
      7.6,
      _withHim(over, now, 25, .4, -15, 40, above: 3.1),
      name: "Behind the plane",
      id: "behindPlane",
    ),
    ShotLeg(
      68,
      10.6,
      over(
        Paper.onSea.at(const V3(Paper.line + .03, lineStart + .005, 0)),
        57,
        course,
        -84,
        40,
      ),
      name: "Down to the line",
      id: "downToLine",
    ),
    ShotLeg(
      73.8,
      8.6,
      _overPaper(over, const V3(.085, -1.13, 1.00), .5, -25.5, 57, .55),
      name: "The knee",
      id: "knee",
    ),
    ShotLeg(
      87.9,
      7.2,
      _overPaper(over, const V3(.150, -.955, .905), 0, -8.5, 33, .49),
      name: "The needle",
      id: "needle",
    ),
    ShotLeg(
      looksUp.start,
      looksUp.length,
      _overPaper(over, const V3(.075, -1.02, .965), .8, -4.2, 42, .6),
      name: "Only water",
      id: "onlyWater",
    ),
    ShotLeg(
      looksDown.start,
      looksDown.length,
      _ofFinder(over, const V3(-.055, -.335, .175), 30),
      name: "Other stations",
      id: "otherStations",
    ),
    ShotLeg(
      closesIn.start,
      closesIn.length,
      _ofFinder(over, const V3(.021, -.050, .047), 26),
      name: "The middle of the needle",
      id: "needleMiddle",
    ),
    ShotLeg(
      staysClose.start,
      staysClose.length,
      _ofFinder(over, const V3(.006, -.046, .051), 23),
      name: "Around the middle",
      id: "aroundMiddle",
    ),
  ], curve: const Settling());
}

/// What [_overPaper] sees from [away] of the dial over the panel.
Shot _ofFinder(
  Shot Function(V3, double, double, double, double) over,
  V3 away,
  double lens,
) {
  final way = -away.unit;
  return _overPaper(
    over,
    finder + away,
    atan2(way.x, way.y) / _degrees,
    asin(way.z) / _degrees,
    lens,
    away.length,
  );
}

/// What [_inCabin] sees, as a camera over the sea that is on the paper.
Shot _overPaper(
  Shot Function(V3, double, double, double, double) over,
  V3 eye,
  double bearing,
  double tilt,
  double lens,
  double far,
) {
  final (heading, slope) = (course + bearing, tilt - Paper.slope / _degrees);
  final reach = far * paperScale;
  return over(
    Paper.onSea.at(Paper.table.inside(eye)) +
        along(heading) * (cos(slope * _degrees) * reach) +
        V3.up * (sin(slope * _degrees) * reach),
    reach,
    heading,
    slope,
    lens,
  );
}

Shot _withHim(
  Shot Function(V3, double, double, double, double) over,
  double now,
  double far,
  double aside,
  double tilt,
  double lens, {
  double above = 0,
}) =>
    over(Flight(now).alone + V3(0, 0, above), far, course + aside, tilt, lens);

final _still = _inCabin(const V3(-.085, -1.0, 1.05), -19.2, 5.7, 40, 1.6);

final _cabin = [
  ShotLeg(
    3.2,
    6.6,
    _inCabin(const V3(-.05, -.985, 1.055), -13.5, 1.6, 38, 1.6),
    name: "The light ahead",
    id: "lightAhead",
  ),
  ShotLeg(
    7.5,
    5.6,
    _inCabin(const V3(.17, -.86, .84), 15.5, -31.5, 21, .58),
    name: "The fuel gauges",
    id: "fuelGauges",
  ),
  ShotLeg(
    11.6,
    6.2,
    _inCabin(const V3(-.30, -.76, .92), -20, -33, 46, 1.4),
    name: "Over the side",
    id: "overSide",
  ),
  ShotLeg(
    14.6,
    5.4,
    _inCabin(const V3(-.34, -.79, .91), -33, -20, 50, 1.4),
    name: "Along the wing",
    id: "alongWing",
  ),
  ShotLeg(
    16.6,
    7.2,
    _inCabin(const V3(-.07, -.94, 1.00), -11.5, .9, 32, 1.6),
    name: "The one point of light",
    id: "onePointOfLight",
  ),
  ShotLeg(
    23.4,
    7.6,
    _inCabin(const V3(-.02, -.96, 1.06), -9, 5.4, 45, 1.6),
    name: "The stars",
    id: "stars",
  ),
  ShotLeg(
    29.6,
    6.2,
    _inCabin(const V3(0, -.97, 1.05), -5.5, 1.5, 43, 1.8),
    name: "Towards the light",
    id: "towardsLight",
  ),
  ShotLeg(
    34.7,
    4.4,
    _inCabin(const V3(-1.75, -1.7, 1.28), -3, -13, 47, 1.8),
    name: "Out of the cabin",
    id: "outOfCabin",
  ),
  ShotLeg(
    36.3,
    4.7,
    _inCabin(const V3(-2.75, -.50, .86), 4, -74, 42, .80),
    name: "Over the wing",
    id: "overWing",
  ),
];

/// How much of the way to the one that sets out the camera has gone at [now].
double followsAt(double now) => const Move(58.3, 5.5).at(now);
