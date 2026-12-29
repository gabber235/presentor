import "dart:math";
import "dart:ui";

import "package:flutter/animation.dart";
import "package:presentor/presentor.dart";

import "airframe.dart";
import "chart.dart";
import "film.dart";
import "night.dart";
import "ocean.dart";
import "plate.dart";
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
    _turnsBack,
  ],
);

final _date = Move("the date", .1, 1, Curves.easeInOut);
final _dateGoes = Move("the date goes", 2.4, .8, Curves.easeInOut);
final _alone = Move("one plane leaves", .5, 6.4, Curves.easeInOutSine);
final _flyOn = Move("flying on", 5.2, 8, Curves.easeInOutSine);
final _samoaName = Move("american samoa", 2.2, .9, Curves.easeInOut);
final _follow = Move("beside him", 2.3, 3.3, Curves.easeInOutSine);
final _climb = Move("the chart grows", 5.4, 3.4, Curves.easeInOutSine);
final _norfolkName = Move("norfolk island", 6.9, 1.1, Curves.easeInOut);
final _plan = Move("the course ahead", 6.2, 3.4, Curves.easeInOutSine);
final _behind = Move("behind him", 8.6, 4.4, Curves.easeInOutSine);
final _openSea = Move("one stretch of sea", 9, 4, Curves.easeInOutSine);
final _runsIn = Move("the sea runs in", 9.5, 2.6, Curves.easeInOutSine);

/// The sea starts to pass below the plane, and never stops again.
Script _passes(AnimationRef ref) => ref.beat(
  "the sea passes",
  4.seconds,
  (time) => passing.speed(1, time, curve: Curves.easeInOutSine.exact),
  wait: 9.seconds,
);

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
    _plan,
    _behind,
    _openSea,
    _runsIn,
  ],
  clocks: [_passes],
);

const _daySun = V3(.60, -.30, .74);

final morning = Hour(
  sun: _daySun.unit,
  sunPower: 1,
  sunTint: const V3(1, .88, .70),
  sunGlow: 1,
  zenith: const V3(.066, .215, .53),
  horizon: const V3(.60, .73, .80),
  cloud: .55,
  steep: 1,
  deep: const V3(.0030, .030, .064),
  foam: .6,
  scatter: const V3(.008, .070, .088),
  exposure: 1.75,
  haze: 4600,
);

/// The light of the morning on everything that is not sea.
final dayLight = Light(
  sun: _daySun.unit,
  sunTint: const V3(1.02, .88, .68),
  sky: const V3(.27, .36, .46),
  ground: const V3(.085, .16, .20),
);

/// The place both lines come to and leave from.
const port = V3(-.6, -2.6, 0);
const _arrival = 199.0;

V3 _along(double bearing) =>
    V3(sin(bearing * pi / 180), cos(bearing * pi / 180), 0);

final _in = _along(_arrival);
final _inSide = V3(-_in.y, _in.x, 0);
final _out = _along(course);
final _outSide = V3(-_out.y, _out.x, 0);

final _firstIn = PencilLine([
  port - _in * 640 + _inSide * 5.5,
  port - _in * 60 + _inSide * 5.0,
  port - _in * 18 + _inSide * 2.6,
  port + _inSide * .3,
]);
final _secondIn = PencilLine([
  port - _in * 652 - _inSide * 5.5,
  port - _in * 60 - _inSide * 4.2,
  port - _in * 18 - _inSide * 1.8,
  port - _inSide * .5,
]);

final _otherOut = PencilLine([
  port + _outSide * -1.2 + _out * .8,
  port + _out * 5 - _outSide * 2.4,
  port + _out * 13 - _outSide * 3.4,
], step: 1);
final _jayOut = PencilLine([
  port + _outSide * 1.0 + _out * .8,
  port + _out * 6 + _outSide * 2.0,
  port + _out * 17 + _outSide * 2.6,
  port + _out * 25 + _outSide * 3.4,
  port + _out * 28.5 + _outSide * 6.6,
  port + _out * 26 + _outSide * 10.2,
  port + _out * 19 + _outSide * 10.6,
  port + _out * 9 + _outSide * 7.2,
  port + _out * 2 + _outSide * 2.6,
], step: 1);
const _jayTurns = .33;

/// The long line, from the island to where the beacon is.
final route = PencilLine(
  [port + _out * 1.5, port + _out * 700, port + _out * 1500, norfolk],
  step: 2,
  loose: .16,
);

/// The place of the one plane when it is [far] metres out.
V3 _placeOut(double far) => port + _out * far;

/// Out of the night, over the wing, and down to the sea that is a chart.
class Day {
  Day(this.at);

  final Moment at;

  static bool started(Moment at) => at(_outside) > 0;

  /// Up to here the nose is the one the pilot sees, and then that of the whole
  /// plane.
  static const _noseLeaves = .86;

  /// The colour of the sea once it is a chart.
  static const paper = V3(.715, .845, .858);

  /// How far along the course the pencil line has come at the end.
  static const reached = 66.0 + 330;

  /// The course that still has to be flown is a lighter line.
  static const planned = .22;
  static const plannedStrength = .46;

  /// The metres the sea moves under a plane in a second.
  static const _speed = 24.0;

  /// From the night at 0 to the day at 1.
  double get light => at(_dawn);

  bool get _light => light > .45;

  double get _hum => sin(at.clock * .9) * .6 + sin(at.clock * .37) * .4;

  /// Down to the island at the end of the crossing.
  double get _low => 60 - 44 * at(_rise);

  Stance get _first {
    if (!_light) return Night(at).plane;
    if (at(_date) > 0) return _lone;
    final gone = -600 + 790 * at(_arrive);
    return Stance.flying(
      port + _in * gone + V3(0, 0, _low + .5 * _hum),
      heading: _arrival * pi / 180,
      pitch: .01 * sin(at.clock * .5),
      bank: .05 * _hum - .10 * sin(pi * at(_round)),
    );
  }

  Stance get _second {
    final gone = -611 + 790 * at(_arrive);
    final t = at.clock + 1.7;
    return Stance.flying(
      port +
          _in * gone -
          _inSide * 12.5 +
          V3(0, 0, _low + 1.5 + .7 * sin(t * .8) + .3 * sin(t * .33)),
      heading: _arrival * pi / 180 + .01 * sin(t * .4),
      pitch: .012 * sin(t * .6),
      bank: .06 * sin(t * .71),
    );
  }

  /// Out of the picture, and its shadow with it.
  static const _comesFrom = -62.0;

  double get _farOut =>
      _comesFrom + (66 - _comesFrom) * at(_alone) + 330 * at(_flyOn);

  double get _height => 13 + 711 * at(_climb) - 640 * at(_openSea);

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
    if (at(_date) > 0) return aloneView.lens;
    final near = at(_round) == 0
        ? View.mix([
            (_seat, 1),
            (_besideSeat, at(_outside)),
            (_onWing, at(_overWing)),
          ]).moved(Night(at).sway * (1 - at(_outside)))
        : _around;
    final inPlane = near.lens.outside(_first);
    if (at(_rise) == 0) return inPlane;
    return View.mix([
      (View.through(inPlane, _overIsland.bearing), 1),
      (_overIsland, at(_rise)),
      (_atCoast, at(_lean)),
    ]).lens;
  }

  /// From the skin of the wing out to both planes, always looking at them.
  View get _around {
    const close = .80;
    final share = at(_round);
    double over(double a, double b) => a + (b - a) * share;
    return View.at(
      (_onWing.eye + _onWing.ahead * close).towards(
        const V3(3.4, -3.2, .1),
        share,
      ),
      close * pow(25 / close, share),
      over(_onWing.bearing, 152),
      over(_onWing.tilt, -19),
      over(_onWing.field, 37),
    );
  }

  static final _overIsland = View.at(const V3(-1, -4, 0), 150, 345, -50, 38);
  static final _atCoast = View.at(const V3(-7, -11.5, 0), 68, 345, -54, 38);

  /// Behind the one plane, over the sea that is left.
  View get aloneView {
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
      over(345, course + 26, course + .4),
      over(-54, -33, -13),
      over(38, 42, 40),
    );
  }

  double get _chart =>
      at(_runsIn) == 1 ? 0 : (.93 + .07 * at(_follow)) * at(_paperIn);

  /// The chart ends at the horizon, and then closer and closer until all of it
  /// is sea.
  double get _edge => switch (at(_runsIn)) {
    0 || 1 => Ocean.beyondAll,
    final share => 3.6 - 4.6 * share,
  };

  /// What is printed on the chart is gone before the sea gets there.
  double get _print => (1 - 2.6 * at(_runsIn)).clamp(0, 1);

  void draw(Canvas canvas, Stock stock) {
    final seen = lens;
    final light = cabinNight.towards(dayLight, at(_dawn));
    if (!_light) {
      final night = Night(at)..sea(canvas, stock, seen);
      canvas.over(
        ((at(_outside) - _noseLeaves) / .08).clamp(0, 1),
        () => night.cabin(
          canvas,
          stock,
          seen,
          out: (at(_outside) / .08).clamp(0, 1),
          wake: min(.3 + .7 * at(_outside) / _noseLeaves, 1),
        ),
        () => canvas.over(
          (at(_dawn) / .15).clamp(0, 1),
          () => _plane(canvas, stock, seen, _first, stock.dark, 0),
          () => _plane(canvas, stock, seen, _first, stock.first, 0),
        ),
      );
      _wing(canvas, stock, seen, light);
      return;
    }
    _sea(canvas, stock, seen);
    _shadows(canvas, stock, seen);
    if (at(_date) == 0 && at(_arrive) < 1) {
      _plane(canvas, stock, seen, _second, stock.second, 3);
      _plane(canvas, stock, seen, _first, stock.first, 0);
      _wing(canvas, stock, seen, light);
    }
    if (at(_alone) > 0) {
      _plane(canvas, stock, seen, _lone, stock.lone, 0);
    }
  }

  /// Close over the wing its model is too coarse, so there a finer picture of
  /// the same wing lies on it.
  void _wing(Canvas canvas, Stock stock, Lens seen, Light light) {
    double between(double way, double from, double to) => Curves.easeInOut.exact
        .transform(((way - from) / (to - from)).clamp(0, 1));
    final shown =
        between(at(_overWing), .15, .5) * (1 - between(at(_round), .20, .44));
    if (shown == 0) return;
    int dimmed(double share) => (pow(share, 1 / 2.2) * 255).round();
    final V3(:x, :y, :z) = _shareOfDay(light);
    final tint = Color.fromARGB(255, dimmed(x), dimmed(y), dimmed(z));
    for (final part in const ["boom", "wing", "strut"]) {
      if (part == "strut") _shortStrut(canvas, stock, seen, light, shown);
      stock.wing[part]!.draw(
        canvas,
        seen,
        stance: _first,
        shown: shown,
        tint: tint,
      );
    }
  }

  /// How bright [light] is next to that of the day, for every colour.
  static V3 _shareOfDay(Light light) {
    V3 bright(Light l) => l.sky + l.sunTint * .74;
    final V3(:x, :y, :z) = bright(light);
    final day = bright(dayLight);
    return V3(x / day.x, y / day.y, z / day.z);
  }

  void _shortStrut(
    Canvas canvas,
    Stock stock,
    Lens seen,
    Light light,
    double shown,
  ) {
    canvas.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, shown));
    stock.shortStrut.draw(
      canvas,
      seen,
      stance: _first,
      light: light,
      colours: stock.paint.sizes.first,
      white: planeWhite,
    );
    canvas.restore();
  }

  /// The end of this stretch and on: the plane flies on by [ahead] metres and
  /// the sea turns to [paper].
  void fly(
    Canvas canvas,
    Stock stock,
    Lens seen, {
    required double paper,
    required double ahead,
  }) {
    _sea(canvas, stock, seen, more: paper);
    final gone = _lone;
    final stance = Stance(
      gone.place + _out * ahead + V3(0, 0, ahead * .10),
      right: gone.right,
      ahead: gone.ahead,
      up: gone.up,
    );
    _plane(canvas, stock, seen, stance, stock.lone, 0);
  }

  /// Only sea, as it passes below a plane.
  void open(Canvas canvas, Stock stock, Lens seen) =>
      stock.ocean.draw(canvas, seen, morning, seconds: at.clock, drift: _drift);

  Offset get _drift => Offset(_out.x, _out.y) * (_speed * at.passed);

  void _shadows(Canvas canvas, Stock stock, Lens seen) {
    for (final stance in [
      if (at(_date) == 0 && at(_arrive) < 1) ...[_second, _first],
      if (at(_alone) > 0) _lone,
    ]) {
      final dark = (1 - stance.place.z / 260).clamp(0.0, 1.0);
      if (dark == 0) continue;
      stock.planeFar.shadow(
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
    Coat coat,
    double phase,
  ) {
    final depth = seen.depth(stance.place);
    if (depth < -9) return;
    final light = cabinNight.towards(dayLight, at(_dawn));
    const propeller = Propeller();
    void spin() =>
        propeller.draw(canvas, seen, stance, light, (at.clock + phase) * 41);
    final behind = Propeller.isBehind(seen, stance);
    if (behind) spin();
    (depth < 18 ? stock.plane : stock.planeFar).draw(
      canvas,
      seen,
      stance: stance,
      coat: coat,
      hour: morning,
      tint: coat == stock.dark ? const V3(1, 1, 1) : _shareOfDay(light),
      shine: at(_dawn),
    );
    if (!behind) spin();
  }

  void _sea(Canvas canvas, Stock stock, Lens seen, {double more = 0}) {
    final chart = _chart + (1 - _chart) * more;
    stock.ocean.draw(
      canvas,
      seen,
      morning,
      seconds: at.clock,
      chart: chart,
      paper: paper,
      waves: 1 - at(_follow) * (1 - more),
      edge: _edge,
      drift: _drift,
    );
    final drawn = at(_paperIn);
    final printed = drawn * _print;
    canvas
      ..depths(seen, printed)
      ..coasts(seen, printed);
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
          shown: at(_samoaName) * _print,
        )
        ..chartName(
          seen,
          "Norfolk Island",
          norfolk - _out * 420 - _outSide * 340,
          tall: 170,
          bearing: course + 104,
          shown: at(_norfolkName) * _print,
        );
    }
    _lines(canvas, stock, seen, drawn);
  }

  void _lines(Canvas canvas, Stock stock, Lens seen, double drawn) {
    final strength = .92 * drawn;
    if (strength <= 0) return;
    final after = _print;
    double reached(PencilLine line) =>
        ((-600 + 790 * at(_arrive) + 640) / 640).clamp(0, 1);
    if (after > 0) {
      for (final line in [_firstIn, _secondIn]) {
        line.draw(
          canvas,
          seen,
          stock,
          share: reached(line),
          wide: .25,
          strength: strength * after,
        );
      }
      _jayOut.draw(
        canvas,
        seen,
        stock,
        share: _jayTurns * at(_together) + (1 - _jayTurns) * at(_turnsBack),
        wide: .23,
        strength: strength * after,
      );
      _otherOut.draw(
        canvas,
        seen,
        stock,
        share: at(_together),
        wide: .23,
        strength: strength * after,
      );
    }
    if (at(_alone) > 0) {
      final here = _farOut / route.length;
      route.draw(
        canvas,
        seen,
        stock,
        from: max(here, 0),
        share: here + (1 - here) * at(_plan),
        wide: planned,
        strength: plannedStrength * drawn,
        thinnest: 2.2,
      );
      route.draw(
        canvas,
        seen,
        stock,
        share: _farOut / route.length,
        wide: .34,
        strength: strength,
      );
    }
  }
}
