import "dart:math";

import "chart.dart";
import "pace.dart";
import "score.dart";
import "space.dart";

/// The place both lines come to and leave from.
const port = V3(-.6, -2.6, 0);

V3 along(double bearing) =>
    V3(sin(bearing * pi / 180), cos(bearing * pi / 180), 0);

const _knots = .5144;

/// The way the two come in.
const arrival = 199.0;
const _joined = 116 * _knots;
const _overPort = 47.2;
const _descends = Move(40.5, 6.4);
const _loosens = Move(40, 4);

final _in = along(arrival);
final _inSide = V3(-_in.y, _in.x, 0);
final _out = along(course);

const _single = 70 * _knots;
const _leaves = 59;
const _climbs = Move(59.4, 6.4);
const _sinks = Move(64.6, 8);
final _top = log(590 / 13);
final _down = log(590 / 250);

const _nightSpeed = 86 * _knots;
const _leansIn = Move(26.4, 3.2);
const _leansOut = Move(30.4, 3.8);
const _lean = -.225;
const _towardsSea = Move(8, 9);
const _awayAgain = Move(18, 12);

/// When the plane the film stays with is no longer the one that came in with
/// the other, but the one that leaves alone. Neither is in the picture then.
const setsOut = 55.0;

/// Where the planes are at the second [now] of the story, without the air they
/// fly through. They fly at a speed they keep, and lean before they turn. The
/// camera goes with these places, so it sees how the planes themselves move.
class Flight {
  const Flight(this.now);

  final double now;

  /// How far the first of the two is past the island.
  double get arrived => _joined * (now - _overPort);

  /// The first of the two on their way in.
  V3 get together =>
      port + _in * arrived + V3(0, 0, 60 - 42 * _descends.at(now));

  /// How far along the course the pencil line has come at the end.
  static const plotted = 396.0;

  /// How far the line of the one plane is: with the plane, until the place on
  /// the paper where the pencil goes on.
  double get drawn {
    const soft = 14.0;
    return plotted - soft * log(1 + exp((plotted - _outward) / soft));
  }

  double get _outward => _single * (now - _leaves);

  double get _height =>
      13 * exp(_top * _climbs.at(now) - _down * _sinks.at(now));

  /// The one plane.
  V3 get alone => port + _out * _outward + V3(0, 0, _height);

  /// How close the plane is to the dark sea, from 0 to 1 at its lowest.
  double get low => _towardsSea.at(now) - _awayAgain.at(now);

  double get _overDark => 64 - 48 * low;

  /// The place the camera moves along with. It turns with nothing, so that
  /// what the camera does stays even when another plane takes over.
  Stance get frame => Stance.flying(
    now < setsOut ? together : alone,
    heading: arrival * pi / 180,
  );

  /// How fast [height] changes, in metres a second.
  double _rises(double Function(Flight) height) =>
      (height(Flight(now + .2)) - height(Flight(now - .2))) / .4;
}

/// The planes as they really hang in the air.
extension Flying on Moment {
  /// The plane the film stays with, by day.
  Stance get byDay => now < setsOut ? _first : _lone;

  Stance get _first {
    final t = clock;
    final loose = this(_loosens);
    return Stance.flying(
      Flight(now).together +
          V3(0, 0, loose * (.34 * sin(t * .83) + .2 * sin(t * .37))) +
          _inSide * (.3 * loose * sin(t * .46 + 1)),
      heading: arrival * pi / 180 + .008 * loose * sin(t * .46 + .2),
      pitch: .008 * loose * sin(t * .5),
      bank: .030 * loose * sin(t * .46 + 1.8),
    );
  }

  /// The one that flies along.
  Stance get second {
    final t = clock + 1.7;
    return Stance.flying(
      Flight(now).together -
          _in * (11 + .7 * sin(t * .21)) -
          _inSide * (12.5 + .5 * sin(t * .39)) +
          V3(0, 0, 1.5 + .5 * sin(t * .71) + .3 * sin(t * .33)),
      heading: arrival * pi / 180 + .010 * sin(t * .39 + .3),
      pitch: .010 * sin(t * .6),
      bank: .042 * sin(t * .39 + 1.9),
    );
  }

  Stance get _lone {
    final t = clock;
    final rises = Flight(now)._rises((flight) => flight._height);
    return Stance.flying(
      Flight(now).alone +
          V3(0, 0, .26 * sin(t * .9) + .18 * sin(t * .37)) +
          V3(_out.y, -_out.x, 0) * (.34 * sin(t * .52)),
      heading: course * pi / 180 + .010 * sin(t * .52 - 1.5),
      pitch: .02 + .16 * rises / (90 + rises.abs()),
      bank: .034 * sin(t * .52 + .4),
    );
  }

  /// All the metres of sea that passed below the one plane.
  double get seaPassed => _single * passed;

  /// The metres of sea that passed below the one plane while the story waited.
  double get seaWaited => _single * (passed - max(now - 55.2, 0));

  /// The plane over the dark sea. Going to the light it leans first, and turns
  /// for as long as it leans.
  Stance get atNight {
    final t = clock;
    final live = settle(t / 4);
    double leant(Move lean) =>
        lean.length * settledFor((now - lean.start) / lean.length);
    final turned =
        9.81 * tan(_lean) / _nightSpeed * (leant(_leansIn) - leant(_leansOut));
    final flight = Flight(now);
    final rises = flight._rises((flight) => flight._overDark);
    return Stance.flying(
      V3(0, _nightSpeed * t, flight._overDark + 1.1 * live * sin(t * .31)),
      heading: turned + .012 * live * sin(t * .23),
      pitch: rises / _nightSpeed * .6 - .006 * live * sin(t * .43),
      bank:
          _lean * (this(_leansIn) - this(_leansOut)) +
          live * (.022 * sin(t * .37) + .006 * sin(t * .83)),
    );
  }
}
