import "dart:math";
import "dart:ui";

import "package:presentor/presentor.dart" show SignalReader;
import "package:presentor_3d/presentor_3d.dart";

import "camera.dart";
import "chart.dart";
import "directing.dart";
import "flight.dart";
import "knee.dart";
import "loose.dart";
import "ocean.dart";
import "pace.dart";
import "score.dart";
import "shadow.dart";
import "space.dart";
import "stock.dart";

const _dawn = Move(37.4, 4.6);

const _moonSets = Move(34.8, 2.2);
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
const _runsIn = Move(65.9, 3.4);

/// The chart has no shadows, so they come over the paper it turns into.
const _shadowsCome = Move(74.2, 4.4);

/// The sun of the morning and its sky, as they shine on what lies level.
class Daylight {
  /// Takes the daylight from [light], a sun over a level sea.
  Daylight(this.light)
    : sun = V3(
        sin(light.tilt * _degrees) * sin(light.turn * _degrees),
        -sin(light.tilt * _degrees) * cos(light.turn * _degrees),
        cos(light.tilt * _degrees),
      ),
      _sunLight = light.power * light.sun / cos(code.light.tilt * _degrees),
      _skyLight = light.power * (1 - light.sun);

  Daylight._code(this.sun, this._sunLight, this._skyLight, Color color)
    : light = Light(
        power: _sunLight * sun.z + _skyLight,
        sun: _sunLight * sun.z / (_sunLight * sun.z + _skyLight),
        film: 1,
        tilt: acos(sun.z) / _degrees,
        turn: atan2(sun.x, -sun.y) / _degrees,
        sunColor: color,
        soft: .8,
        sky: const Sky(
          zenith: Color(0xff5383be),
          horizon: Color(0xffdcf1ff),
          ground: Color(0xff295569),
        ),
      );

  /// The morning as it was drawn for, for the film the sea is shown on too.
  static final code = Daylight._code(
    const V3(.60, -.30, .74).unit,
    2.52,
    1.065,
    const Color(0xffffeed4),
  );

  static const _degrees = pi / 180;

  /// It on what lies level.
  final Light light;

  /// The way to the sun.
  final V3 sun;

  /// How strong the sun is straight on, and the sky.
  final double _sunLight;
  final double _skyLight;

  /// It on what hangs in the air as [stance].
  Light on(Stance stance) {
    final own = stance.wayInside(sun);
    final sunny = _sunLight * max(own.z, 0);
    return light.copyWith(
      power: sunny + _skyLight,
      sun: sunny / max(sunny + _skyLight, 1e-6),
      tilt: acos(own.z.clamp(-1.0, 1.0)) / _degrees,
      turn: atan2(own.x, -own.y) / _degrees,
    );
  }

  /// This daylight when [late] of the day has passed: the sun has gone over
  /// the plane and stands low ahead of it, to the right.
  Daylight after(double late) {
    if (late == 0) return this;
    final far = acos(sun.dot(_evening).clamp(-1.0, 1.0));
    final over =
        (sun * sin((1 - late) * far) + _evening * sin(late * far)) *
        (1 / sin(far));
    return Daylight(
      light.copyWith(
        tilt: acos(over.z) / _degrees,
        turn: atan2(over.x, -over.y) / _degrees,
        sunColor: Color.lerp(light.sunColor, const Color(0xffffcf94), late),
        sky: Sky.lerp(
          light.sky,
          const Sky(
            zenith: Color(0xff6d86b0),
            horizon: Color(0xffffe6c8),
            ground: Color(0xff39505c),
          ),
          late,
        ),
      ),
    );
  }

  static final _evening = V3(
    sin(262 * _degrees) * cos(25 * _degrees),
    cos(262 * _degrees) * cos(25 * _degrees),
    sin(25 * _degrees),
  );

  /// The sky and the sea in it.
  Hour get hour {
    final sky = _skyLight / code._skyLight;
    double tint(double Function(Color color) of) =>
        of(light.sunColor) / max(of(code.light.sunColor), .01);
    return _morning(
      sun,
      power: _sunLight / code._sunLight,
      sky: sky,
      tint: V3(tint((it) => it.r), tint((it) => it.g), tint((it) => it.b)),
    );
  }
}

Hour _morning(
  V3 sun, {
  required double power,
  required double sky,
  required V3 tint,
}) => Hour(
  sun: sun,
  sunPower: power,
  sunTint: V3(1 * tint.x, .88 * tint.y, .70 * tint.z),
  sunGlow: 1,
  zenith: const V3(.066, .215, .53) * sky,
  horizon: const V3(.60, .73, .80) * sky,
  cloud: .55,
  steep: 1,
  deep: const V3(.0030, .030, .064) * sky,
  foam: .6,
  scatter: const V3(.008, .070, .088) * sky,
  exposure: 1.75,
  haze: 4600,
);

/// Out in the open the haze and the pale wings lighten the shade.
Light _outside(Light light) =>
    light.copyWith(sky: light.sky.copyWith(zenith: const Color(0xff83a0c2)));

/// In the cabin the light off the wings and the walls takes the blue out of
/// the shade.
Light _indoors(Light light) =>
    light.copyWith(sky: light.sky.copyWith(zenith: const Color(0xff7399c9)));

Stance _level(double bearing) =>
    Stance.flying(V3.zero, heading: bearing * pi / 180);

final _firstIn = _wayIn(1, const [(640, 5.5), (60, 5), (18, 2.6)], .3);
final _secondIn = _wayIn(-1, const [(652, 5.5), (60, 4.2), (18, 1.8)], .5);

PencilLine _wayIn(double side, List<(double, double)> places, double end) {
  final way = along(arrival);
  final aside = V3(-way.y, way.x, 0) * side;
  return PencilLine([
    for (final (before, beside) in places) port - way * before + aside * beside,
    port + aside * end,
  ]);
}

final _out = along(course);
final _outSide = V3(-_out.y, _out.x, 0);

PencilLine _wayOut(List<(double, double)> places) => PencilLine([
  for (final (far, beside) in places) port + _out * far + _outSide * beside,
], step: 1);

final _otherOut = _wayOut(const [(.8, -1.2), (5, -2.4), (13, -3.4)]);
final _jayOut = _wayOut(const [
  (.8, 1.0),
  (6, 2.0),
  (17, 2.6),
  (25, 3.4),
  (28.5, 6.6),
  (26, 10.2),
  (19, 10.6),
  (9, 7.2),
  (2, 2.6),
]);
const _jayTurns = .33;

/// The long line, from the island to where the beacon is.
final route = PencilLine(
  [port + _out * 1.5, port + _out * 700, port + _out * 1500, norfolk],
  step: 2,
  loose: .16,
);

/// Out of the night, over the wing, and down to the sea that is a chart.
extension Day on Moment {
  /// The colour of the sea once it is a chart.
  static const paper = V3(.715, .845, .858);

  /// The course that still has to be flown is a lighter line.
  static const planned = .22;
  static const plannedStrength = .46;

  /// From the night at 0 to the day at 1.
  double get dawn => this(_dawn);

  /// The sea and the sky change over from the night to the day at once, while
  /// all there is to see is the wing.
  bool get isDay => dawn > .5;

  /// The sun and the sky of the hour that it is by day.
  Daylight daylight(SignalReader read) => Daylight(read(morning)).after(late);

  /// The way to the sun as the pilot has it, in the light of [day].
  V3 sunInside(Daylight day) => overSea.wayInside(day.sun);

  /// The light on everything that is not sea. It reads only the light of the
  /// hour that it is.
  Light light(SignalReader read) {
    Light byDay(double bearing) => _outside(daylight(read).on(_level(bearing)));
    if (isOnKnee) {
      final sunny = _indoors(
        daylight(read).on(overSea),
      ).copyWith(soft: 1.6 + 2.6 * closeUp);
      final come = this(_shadowsCome);
      return come == 1 ? sunny : Light.lerp(sunny.veiled, sunny, come);
    }
    if (now >= setsOut) return byDay(course);
    if (dawn == 1) return byDay(arrival);
    final left = this(_moonSets);
    final dark = read(night);
    if (left == 0) return dark;
    if (left < 1) return dark.copyWith(sun: dark.sun * (1 - left));
    return dark.copyWith(sun: 0).dawning(byDay(arrival), dawn);
  }

  /// How light the paint of the plane is. At night what is outside keeps back,
  /// so that the eye stays with the dials.
  Color get paintLight =>
      Color.lerp(const Color(0xffc5c5c5), const Color(0xffffffff), dawn)!;

  double get _follows => followsAt(now);

  double get _chart =>
      this(_runsIn) == 1 ? 0 : (.93 + .07 * _follows) * this(_paperIn);

  /// The chart ends at the horizon, and then closer and closer until all of it
  /// is sea.
  double get _edge => switch (this(_runsIn)) {
    0 || 1 => Ocean.beyondAll,
    final share => 3.6 - 4 * share,
  };

  /// What is printed on the chart is gone before the sea gets there.
  double get _print => (1 - 2.6 * this(_runsIn)).clamp(0, 1);

  /// Draws only the sea, as it passes below the one plane.
  void openSea(Canvas canvas, Lens lens, Daylight day) {
    final drift = _out * seaPassed;
    Stock.ready!.ocean.draw(
      canvas,
      lens,
      day.hour,
      seconds: clock,
      drift: Offset(drift.x, drift.y),
    );
  }

  /// Draws all that is under the planes for [lens].
  void sea(
    Canvas canvas,
    Lens lens,
    Daylight day, {
    Spot other = const Spot(0, 0),
  }) {
    final stock = Stock.ready!;
    final drift = _out * (seaWaited * _follows);
    stock.ocean.draw(
      canvas,
      lens,
      day.hour,
      seconds: clock,
      chart: _chart + (1 - _chart) * allPaper,
      paper: paper,
      waves: 1 - _follows * (1 - allPaper),
      edge: _edge,
      drift: Offset(drift.x, drift.y),
    );
    final drawn = this(_paperIn);
    final printed = drawn * _print;
    canvas
      ..depths(lens, printed)
      ..coasts(lens, printed);
    if (printed > 0) _names(canvas, lens, printed);
    _lines(canvas, stock, lens, drawn);
    for (final stance in [
      if (now < setsOut) second.movedFor(other, byDay),
      byDay,
    ]) {
      final dark = (1 - stance.place.z / 260).clamp(0.0, 1.0);
      if (dark == 0 || now > 54 && now < 56 || isOnKnee) continue;
      canvas.planeShadow(
        lens,
        stance,
        day.sun,
        color: const Color(0xFF0B2A3E).withValues(alpha: .42 * dark),
        soft: 2.5,
      );
    }
  }

  /// Every name lies the right way up for the camera that comes to read it,
  /// where no plane passes over it, and is gone before the next one is there.
  void _names(Canvas canvas, Lens lens, double printed) {
    void name(
      String text,
      V3 place, {
      required double tall,
      required double bearing,
      required Move comes,
      required Move goes,
    }) => canvas.chartName(
      lens,
      text,
      place,
      tall: tall,
      bearing: bearing,
      shown: this(comes) * (1 - this(goes)) * printed,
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

  void _lines(Canvas canvas, Stock stock, Lens lens, double drawn) {
    final strength = .92 * drawn;
    if (strength <= 0) return;
    final after = _print;
    final arrived = (1 + Flight(now).arrived / 640).clamp(0.0, 1.0);
    if (after > 0) {
      for (final line in [_firstIn, _secondIn]) {
        line.draw(
          canvas,
          lens,
          stock,
          share: arrived,
          wide: .25,
          strength: strength * after,
        );
      }
      _jayOut.draw(
        canvas,
        lens,
        stock,
        share: this(_turnsBack) == 0
            ? _jayOut.paced(this(_together), 0, _jayTurns)
            : _jayOut.paced(this(_turnsBack), _jayTurns, 1),
        wide: .23,
        strength: strength * after,
      );
      _otherOut.draw(
        canvas,
        lens,
        stock,
        share: _otherOut.paced(this(_together), 0, 1),
        wide: .23,
        strength: strength * after,
      );
    }
    if (now <= 56) return;
    final here = Flight(now).drawn / route.length;
    route
      ..draw(
        canvas,
        lens,
        stock,
        from: max(here, 0),
        share: here + (1 - here) * this(_plan),
        wide: planned,
        strength: plannedStrength * drawn,
        thinnest: 2.2,
      )
      ..draw(canvas, lens, stock, share: here, wide: .34, strength: strength);
  }
}

extension on Light {
  /// The sky of this light going out while [other] comes up by [much]: first
  /// the sky of that one and then its sun, which shines from the start, only
  /// weaker and in the cool colour of this light.
  Light dawning(Light other, double much) {
    final own = power * (1 - much);
    final sky = other.power * (1 - other.sun) * pow(much, .55);
    final sun = other.power * other.sun * much;
    return other.copyWith(
      power: own + sky + sun,
      sun: sun / (own + sky + sun),
      sunColor: Color.lerp(sunColor, other.sunColor, min(1, much / .5)),
      sky: Sky.lerp(this.sky, other.sky, sky / (own + sky)),
    );
  }

  /// As much light, but from all around, as under a thin cloud.
  Light get veiled => copyWith(
    power: 3,
    sun: 0,
    sky: const Sky(
      zenith: Color(0xffffffff),
      horizon: Color(0xffffffff),
      ground: Color(0xff8090a0),
    ),
  );
}
