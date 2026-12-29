import "dart:math";
import "dart:ui";

import "airframe.dart";
import "camera.dart";
import "chart.dart";
import "film.dart";
import "flight.dart";
import "night.dart";
import "ocean.dart";
import "pace.dart";
import "path.dart";
import "plate.dart";
import "score.dart";
import "solid.dart";
import "space.dart";
import "stock.dart";

final twoAircraft = Stretch(
  "two aircraft",
  34.6,
  20.6,
  "Jay had flown for the US Navy and was delivering a crop duster from "
      "California to Australia. He’d flown as far as American Samoa with "
      "another pilot, but just after takeoff from there, the other plane had "
      "gone into the sea. Its pilot was rescued and Jay turned back.",
  marks: const {
    "over the wing": 39,
    "around them": 43,
    "over the island": 47.2,
    "the other is gone": 50.6,
    "turns back": 52,
  },
);

final alone = Stretch(
  "alone",
  55.2,
  13.2,
  "When he set out again, he went alone, with fuel for twenty-two hours. He "
      "expected to reach Norfolk Island in fourteen.",
  marks: const {
    "leaves the island": 59,
    "the course ahead": 62,
    "the sea runs in": 66,
  },
  opens: (ref) => ref.set(passing.speed, 1.0),
);

const _dawn = Move(37.4, 4.6);
const _paperIn = Move(43.2, 7.2);
const _together = Move(47.6, 3.4, Reaching());
const _turnsBack = Move(51.7, 3.6, Reaching());

const _date = Move(56.1, .9);
const _dateGoes = Move(59.1, 1);
const _samoaName = Move(48, 1.2);
const _samoaGoes = Move(52.2, 1.4);
const _norfolkName = Move(62.5, .8);
const _norfolkGoes = Move(65.5, .9);
const _plan = Move(60.4, 4.6);
const _runsIn = Move(65.9, 4.3);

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

final _in = along(199);
final _inSide = V3(-_in.y, _in.x, 0);
final _out = along(course);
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

/// Out of the night, over the wing, and down to the sea that is a chart.
class Day {
  Day(this.at);

  final Moment at;

  /// The night goes on behind the windscreen until the camera has left it.
  static bool started(Moment at) => at.now > 36;

  /// The colour of the sea once it is a chart.
  static const paper = V3(.715, .845, .858);

  /// The course that still has to be flown is a lighter line.
  static const planned = .22;
  static const plannedStrength = .46;

  /// From the night at 0 to the day at 1.
  double get light => at(_dawn);

  bool get _light => light > .5;

  bool get _pair => at.now < 54;

  bool get _single => at.now > 56;

  late final _first = _light ? at.first : at.atNight;
  late final _second = at.second;
  late final _lone = at.lone;

  /// The camera is in the plane until it is over the wing, so it sees nothing
  /// of how that plane moves; from there on it does.
  Lens get lens => _light ? Camera(at).over.lens : Camera(at).inPlane(_first);

  double get _follows => Camera.beside.share(at.now);

  double get _chart =>
      at(_runsIn) == 1 ? 0 : (.93 + .07 * _follows) * at(_paperIn);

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
    final light = cabinNight.towards(dayLight, this.light);
    if (!_light) {
      final night = Night(at)..sea(canvas, stock, seen);
      double past(double from, double to) =>
          settle((Camera(at).fromSeat - from) / (to - from));
      canvas.over(
        past(1.5, 1.8),
        () => night.cabin(canvas, stock, seen),
        () => canvas.over(
          settle(this.light / .2),
          () => _plane(canvas, stock, seen, _first, stock.dark, 0),
          () => _plane(canvas, stock, seen, _first, stock.first, 0),
        ),
      );
      _wing(canvas, stock, seen, light);
      return;
    }
    _sea(canvas, stock, seen);
    _shadows(canvas, stock, seen);
    if (_pair) {
      _plane(canvas, stock, seen, _second, stock.second, 3);
      _plane(canvas, stock, seen, _first, stock.first, 0);
      _wing(canvas, stock, seen, light);
    }
    if (_single) _plane(canvas, stock, seen, _lone, stock.lone, 0);
  }

  /// Close over the wing its model is too coarse, so there a finer picture of
  /// the same wing lies on it.
  void _wing(Canvas canvas, Stock stock, Lens seen, Light light) {
    double between(Leg leg, double from, double to) =>
        settle((leg.share(at.now) - from) / (to - from));
    final shown =
        between(Camera.toWing, .15, .5) *
        (1 - between(Camera.around, .20, .44));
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

  /// Down from the one plane, which flies on, to a sea that is all [paper].
  void leave(Canvas canvas, Stock stock, Lens seen, double paper) {
    _sea(canvas, stock, seen, more: paper);
    _plane(canvas, stock, seen, _lone, stock.lone, 0);
  }

  /// Only sea, as it passes below a plane.
  void open(Canvas canvas, Stock stock, Lens seen) => stock.ocean.draw(
    canvas,
    seen,
    morning,
    seconds: at.clock,
    drift: _along(at.seaPassed),
  );

  static Offset _along(double metres) => Offset(_out.x, _out.y) * metres;

  void _shadows(Canvas canvas, Stock stock, Lens seen) {
    for (final stance in [
      if (_pair) ...[_second, _first],
      if (_single) _lone,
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
    final light = cabinNight.towards(dayLight, this.light);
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
      shine: this.light,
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
      waves: 1 - _follows * (1 - more),
      edge: _edge,
      drift: _along(at.seaWaited * _follows),
    );
    final drawn = at(_paperIn);
    final printed = drawn * _print;
    canvas
      ..depths(seen, printed)
      ..coasts(seen, printed);
    if (printed > 0) _names(canvas, seen, printed);
    _lines(canvas, stock, seen, drawn);
  }

  /// Every name lies the right way up for the camera that comes to read it,
  /// where no plane passes over it, and is gone before the next one is there.
  void _names(Canvas canvas, Lens seen, double printed) {
    void name(
      String text,
      V3 place, {
      required double tall,
      required double bearing,
      required Move comes,
      required Move goes,
    }) => canvas.chartName(
      seen,
      text,
      place,
      tall: tall,
      bearing: bearing,
      shown: at(comes) * (1 - at(goes)) * printed,
    );
    name(
      "American Samoa",
      const V3(-39, -8.1, 0),
      tall: 5.6,
      bearing: 77,
      comes: _samoaName,
      goes: _samoaGoes,
    );
    name(
      "December 1978",
      const V3(-4, -25.5, 0),
      tall: 5,
      bearing: 77,
      comes: _date,
      goes: _dateGoes,
    );
    name(
      "Norfolk Island",
      norfolk - _out * 420 - _outSide * 340,
      tall: 170,
      bearing: course + 100,
      comes: _norfolkName,
      goes: _norfolkGoes,
    );
  }

  void _lines(Canvas canvas, Stock stock, Lens seen, double drawn) {
    final strength = .92 * drawn;
    if (strength <= 0) return;
    final after = _print;
    final arrived = (1 + Flight(at.now).arrived / 640).clamp(0.0, 1.0);
    if (after > 0) {
      for (final line in [_firstIn, _secondIn]) {
        line.draw(
          canvas,
          seen,
          stock,
          share: arrived,
          wide: .25,
          strength: strength * after,
        );
      }
      _jayOut.draw(
        canvas,
        seen,
        stock,
        share: at(_turnsBack) == 0
            ? _jayOut.paced(at(_together), 0, _jayTurns)
            : _jayOut.paced(at(_turnsBack), _jayTurns, 1),
        wide: .23,
        strength: strength * after,
      );
      _otherOut.draw(
        canvas,
        seen,
        stock,
        share: _otherOut.paced(at(_together), 0, 1),
        wide: .23,
        strength: strength * after,
      );
    }
    if (_single) {
      final here = Flight(at.now).drawn / route.length;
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
        share: here,
        wide: .34,
        strength: strength,
      );
    }
  }
}
