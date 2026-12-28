import "dart:math";
import "dart:ui";

import "package:flutter/animation.dart";

import "chart.dart";
import "night.dart";
import "ocean.dart";
import "score.dart";
import "solid.dart";
import "space.dart";
import "stock.dart";
import "view.dart";

final _outside = Move("past the windscreen", 0, 2.6, Curves.easeInOutSine);
final _overWing = Move("over the wing", 1.7, 1.9, Curves.easeInOutSine);
final _dawn = Move("into daylight", 2.7, 1.5, Curves.easeInOut);
final _round = Move("around them", 3.9, 4.2, Curves.easeInOutSine);
final _arrive = Move("to Samoa", 3, 10.5, Curves.linear);
final _rise = Move("above the chart", 7.6, 4.2, Curves.easeInOutSine);
final _paperIn = Move("sea to chart", 7.2, 3.8, Curves.easeInOutSine);
final _lean = Move("closer to the coast", 12, 3.4, Curves.easeInOutSine);
final _together = Move("two lines leave", 12.9, 2.6, Curves.easeOutSine);
final _ends = Move("one line ends", 15.7, .5, Curves.easeOut);
final _turnsBack = Move("the other turns back", 17, 2.8, Curves.easeInOutSine);

final twoAircraft = Stretch(
  "two aircraft",
  20.6,
  "Jay had flown for the US Navy and was delivering a crop duster from "
      "California to Australia. He’d flown as far as American Samoa with "
      "another pilot, but just after takeoff from there, the other plane had "
      "gone into the sea. Its pilot was rescued and Jay turned back.",
  [
    _outside,
    _overWing,
    _dawn,
    _round,
    _arrive,
    _rise,
    _paperIn,
    _lean,
    _together,
    _ends,
    _turnsBack,
  ],
);

final _date = Move("the date", .1, 1, Curves.easeInOut);
final _dateGoes = Move("the date goes", 2.4, .8, Curves.easeInOut);
final _alone = Move("one plane leaves", .5, 6.4, Curves.easeInOutSine);
final _flyOn = Move("flying on", 4.2, 9, Curves.easeInOutSine);
final _samoaName = Move("american samoa", 2.2, .9, Curves.easeInOut);
final _follow = Move("beside him", 3.4, 3.4, Curves.easeInOutSine);
final _climb = Move("the chart grows", 4.4, 3.6, Curves.easeInOutSine);
final _norfolkName = Move("norfolk island", 6.4, 1.2, Curves.easeInOut);
final _behind = Move("behind him", 8.6, 4.4, Curves.easeInOutSine);
final _openSea = Move("one stretch of sea", 9, 4, Curves.easeInOutSine);

final alone = Stretch(
  "alone",
  13.2,
  "When he set out again, he went alone, with fuel for twenty-two hours. He "
      "expected to reach Norfolk Island in fourteen.",
  [
    _date,
    _dateGoes,
    _alone,
    _flyOn,
    _samoaName,
    _follow,
    _climb,
    _norfolkName,
    _behind,
    _openSea,
  ],
);

const _daySun = V3(.60, -.30, .74);

final _morning = Hour(
  sun: _daySun.unit,
  sunPower: 1,
  sunTint: const V3(1, .88, .70),
  sunGlow: 1,
  zenith: const V3(.070, .20, .46),
  horizon: const V3(.52, .64, .70),
  cloud: .55,
  steep: 1,
  deep: const V3(.0030, .030, .064),
  foam: .6,
  scatter: const V3(.008, .070, .088),
  exposure: 1.75,
  haze: 3400,
);

final _dayLight = Light(
  sun: _daySun.unit,
  sunTint: const V3(1.02, .88, .68),
  sky: const V3(.27, .36, .46),
  ground: const V3(.085, .16, .20),
);

const _paper = V3(.66, .81, .845);

/// The place both lines come to and leave from.
const _port = V3(-.6, -2.6, 0);
const _arrival = 199.0;

V3 _along(double bearing) =>
    V3(sin(bearing * pi / 180), cos(bearing * pi / 180), 0);

final _in = _along(_arrival);
final _inSide = V3(-_in.y, _in.x, 0);
final _out = _along(course);
final _outSide = V3(-_out.y, _out.x, 0);

final _firstIn = PencilLine([
  _port - _in * 640 + _inSide * 5.5,
  _port - _in * 60 + _inSide * 5.0,
  _port - _in * 18 + _inSide * 2.6,
  _port + _inSide * .3,
]);
final _secondIn = PencilLine([
  _port - _in * 652 - _inSide * 5.5,
  _port - _in * 60 - _inSide * 4.2,
  _port - _in * 18 - _inSide * 1.8,
  _port - _inSide * .5,
]);

final _otherOut = PencilLine([
  _port + _outSide * -1.2 + _out * .8,
  _port + _out * 5 - _outSide * 2.4,
  _port + _out * 13 - _outSide * 3.4,
], step: 1);
final _jayOut = PencilLine([
  _port + _outSide * 1.0 + _out * .8,
  _port + _out * 6 + _outSide * 2.0,
  _port + _out * 17 + _outSide * 2.6,
  _port + _out * 25 + _outSide * 3.4,
  _port + _out * 28.5 + _outSide * 6.6,
  _port + _out * 26 + _outSide * 10.2,
  _port + _out * 19 + _outSide * 10.6,
  _port + _out * 9 + _outSide * 7.2,
  _port + _out * 2 + _outSide * 2.6,
], step: 1);
const _jayTurns = .33;

/// The long line, from the island to where the beacon is.
final route = PencilLine([
  _port + _out * 1.5,
  _port + _out * 700,
  _port + _out * 1500,
  norfolk,
], step: 14);

/// The place of the one plane when it is [far] metres out.
V3 _placeOut(double far) => _port + _out * far;

/// Out of the night, over the wing, and down to the sea that is a chart.
class Day {
  Day(this.at);

  final Moment at;

  static bool started(Moment at) => at(_outside) > 0;

  bool get _light => at(_dawn) > .45;

  double get _hum => sin(at.clock * .9) * .6 + sin(at.clock * .37) * .4;

  Stance get _first {
    if (!_light) return Night(at).plane;
    if (at(_date) > 0) return _lone;
    final gone = -600 + 790 * at(_arrive);
    return Stance.flying(
      _port + _in * gone + V3(0, 0, 60 + .5 * _hum),
      heading: _arrival * pi / 180,
      pitch: .01 * sin(at.clock * .5),
      bank: .05 * _hum - .10 * sin(pi * at(_round)),
    );
  }

  Stance get _second {
    final gone = -611 + 790 * at(_arrive);
    final t = at.clock + 1.7;
    return Stance.flying(
      _port +
          _in * gone -
          _inSide * 12.5 +
          V3(0, 0, 61.5 + .7 * sin(t * .8) + .3 * sin(t * .33)),
      heading: _arrival * pi / 180 + .01 * sin(t * .4),
      pitch: .012 * sin(t * .6),
      bank: .06 * sin(t * .71),
    );
  }

  double get _farOut => -52 + 118 * at(_alone) + 330 * at(_flyOn);

  double get _height => 34 + 690 * at(_climb) - 640 * at(_openSea);

  Stance get _lone => Stance.flying(
    _placeOut(_farOut) + V3(0, 0, _height + .4 * _hum),
    heading: course * pi / 180,
    pitch: .02 + .10 * sin(pi * at(_climb)) - .10 * sin(pi * at(_openSea)),
    bank: .035 * _hum + .12 * sin(pi * at(_follow)),
  );

  static const _seat = View(V3(0, -.97, 1.05), -6.8, -.3, 43);
  static const _besideSeat = View(V3(-1.75, -1.7, 1.28), -3, -13, 47);
  static const _onWing = View(V3(-2.75, -.50, .86), 4, -74, 42);

  Lens get lens {
    if (at(_date) > 0) return _aloneView.lens;
    final near = View.mix([
      (_seat, 1),
      (_besideSeat, at(_outside)),
      (_onWing, at(_overWing)),
      (View.at(const V3(3.4, -3.2, .1), 25, 152, -19, 37), at(_round)),
    ]);
    final inPlane = near.lens.outside(_first);
    if (at(_rise) == 0) return inPlane;
    final plane = _first.place;
    final flying = View.at(
      plane + _first.way(const V3(3.4, -3.2, .1)),
      25,
      _arrival + 152,
      -19,
      37,
    );
    return View.mix([
      (flying, 1),
      (_overIsland, at(_rise)),
      (_atCoast, at(_lean)),
    ]).lens;
  }

  static final _overIsland = View.at(const V3(-1, -4, 0), 150, 345, -50, 38);
  static final _atCoast = View.at(const V3(-7, -11.5, 0), 68, 345, -54, 38);

  View get _aloneView {
    final plane = _lone.place;
    final share = at(_follow);
    final back = at(_behind);
    double over(double a, double b, double c) {
      final beside = a + (b - a) * share;
      return beside + (c - beside) * back;
    }

    return View.at(
      const V3(-7, -11.5, 0).towards(plane, share) + V3(0, 0, 1.4 * back),
      over(68, 30, 25),
      over(345, course + 26, course + 3),
      over(-54, -33, -13),
      over(38, 42, 40),
    );
  }

  double get _chart => .84 * at(_paperIn) * (1 - .72 * at(_openSea));

  void draw(Canvas canvas, Stock stock) {
    final seen = lens;
    if (!_light) {
      Night(at).sea(canvas, stock, seen);
    } else {
      _sea(canvas, stock, seen);
    }
    final inside = at(_outside) < .36;
    if (inside) {
      Night(at).cabin(canvas, stock, seen);
      return;
    }
    final light = cabinNight.towards(_dayLight, at(_dawn));
    if (_light) _shadows(canvas, stock, seen);
    if (at(_date) == 0 && at(_arrive) < 1) {
      if (_light) _plane(canvas, stock, seen, _second, stock.second, light, 3);
      _plane(canvas, stock, seen, _first, stock.first, light, 0);
    }
    if (at(_alone) > 0) {
      _plane(canvas, stock, seen, _lone, stock.first, light, 0);
    }
  }

  void _shadows(Canvas canvas, Stock stock, Lens seen) {
    for (final stance in [
      if (at(_date) == 0 && at(_arrive) < 1) ...[_second, _first],
      if (at(_alone) > 0) _lone,
    ]) {
      final dark = (1 - stance.place.z / 260).clamp(0.0, 1.0);
      if (dark == 0) continue;
      stock.plane.shadow(
        canvas,
        seen,
        stance: stance,
        sun: _daySun.unit,
        color: const Color(0xFF0B2A3E).withValues(alpha: .42 * dark),
        soft: 2.5,
      );
    }
  }

  void _plane(
    Canvas canvas,
    Stock stock,
    Lens seen,
    Stance stance,
    Skin colours,
    Light light,
    double phase,
  ) {
    final depth = seen.depth(stance.place);
    if (depth < -9) return;
    stock.plane.draw(
      canvas,
      seen,
      stance: stance,
      light: light,
      colours: colours.at(seen.focal / max(depth, 1), 240),
      white: planeWhite,
      spin: (at.clock + phase) * 41,
    );
  }

  void _sea(Canvas canvas, Stock stock, Lens seen) {
    final chart = _chart;
    stock.ocean.draw(
      canvas,
      seen,
      _morning,
      seconds: at.clock,
      chart: chart,
      paper: _paper,
      printed: 1 - at(_openSea),
    );
    final drawn = at(_paperIn);
    canvas.coasts(seen, drawn * (1 - at(_openSea)));
    if (at(_date) > 0) {
      canvas
        ..chartName(
          seen,
          "December 1978",
          const V3(-4, -25.5, 0),
          tall: 5,
          bearing: 80,
          shown: at(_date) * (1 - at(_dateGoes)),
        )
        ..chartName(
          seen,
          "American Samoa",
          const V3(-31, -6.5, 0),
          tall: 4.4,
          bearing: 80,
          shown: at(_samoaName) * (1 - at(_openSea)),
        )
        ..chartName(
          seen,
          "Norfolk Island",
          norfolk - _out * 420 + _outSide * 40,
          tall: 170,
          bearing: course + 104,
          shown: at(_norfolkName) * (1 - at(_openSea)),
        );
    }
    _lines(canvas, stock, seen, drawn);
  }

  void _lines(Canvas canvas, Stock stock, Lens seen, double drawn) {
    final strength = .92 * drawn;
    if (strength <= 0) return;
    final after = 1 - at(_openSea);
    double reached(PencilLine line) =>
        ((-600 + 790 * at(_arrive) + 640) / 640).clamp(0, 1);
    if (after > 0) {
      for (final line in [_firstIn, _secondIn]) {
        line.draw(
          canvas,
          seen,
          stock,
          share: reached(line),
          wide: .30,
          strength: strength * after,
        );
      }
      _jayOut.draw(
        canvas,
        seen,
        stock,
        share: _jayTurns * at(_together) + (1 - _jayTurns) * at(_turnsBack),
        wide: .26,
        strength: strength * after,
      );
      _otherOut.draw(
        canvas,
        seen,
        stock,
        share: at(_together),
        wide: .26,
        strength: strength * after,
      );
      _endMark(canvas, stock, seen, strength * after);
    }
    if (at(_alone) > 0) {
      route.draw(
        canvas,
        seen,
        stock,
        share: (_farOut) / route.length,
        wide: .34,
        strength: strength,
      );
    }
  }

  void _endMark(Canvas canvas, Stock stock, Lens seen, double strength) {
    final middle = _otherOut.at(1);
    for (final (i, way) in const [V3(.75, .6, 0), V3(.7, -.68, 0)].indexed) {
      PencilLine([
        middle - way * 1.3,
        middle + way * .1,
        middle + way * 1.3,
      ], step: .5).draw(
        canvas,
        seen,
        stock,
        share: (at(_ends) * 2 - i).clamp(0, 1),
        wide: .28,
        strength: strength,
      );
    }
  }
}
