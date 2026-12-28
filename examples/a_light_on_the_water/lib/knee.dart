import "dart:math";
import "dart:ui";

import "package:flutter/animation.dart";

import "chart.dart";
import "day.dart";
import "score.dart";
import "sheet.dart";
import "solid.dart";
import "space.dart";
import "stock.dart";
import "view.dart";

final _ahead = Move("the plane goes ahead", 0, 4.6, Curves.easeInSine);
final _downTo = Move("down to the line", .3, 5.9, Curves.easeInOutSine);
final _allPaper = Move("all paper", 2.9, 2.9, Curves.easeInOut);
final _onPaper = Move("the sheet itself", 5.7, .55, Curves.easeInOut);
final _buckles = Move("over a knee", 6.3, 3.4, Curves.easeInOutCubic);
final _backTo = Move("back to the seat", 6.4, 4.1, Curves.easeInOutSine);
final _comes = Move("the pencil comes", 9.9, 1.8, Curves.easeInOutSine);
final _draws = Move("the course", 11.9, 6, Curves.easeInOutSine);
final _tips = Move("the horizon tips", 11.6, 7.4, Curves.linear);

final knee = Stretch(
  "the knee",
  19.5,
  "Fourteen hours is a long time in a little Cessna built for spraying crops. "
      "There was no autopilot, so Jay had to balance the chart on his knee and "
      "plot his course with one hand while he flew the plane with the other.",
  [
    _ahead,
    _downTo,
    _allPaper,
    _onPaper,
    _buckles,
    _backTo,
    _comes,
    _draws,
    _tips,
  ],
);

final _lifts = Move("the pencil lifts", 0, 1.5, Curves.easeInSine);
final _toDial = Move("along the line", .5, 5.4, Curves.easeInOutSine);
final _homes = Move("the needle finds it", 2.4, 5, Curves.linear);

final needle = Stretch(
  "the needle",
  9,
  "He picked up the radio beacon on Norfolk, and the needle on his instrument "
      "panel pointed straight ahead.",
  [_lifts, _toDial, _homes],
);

const _dial = V3(.150, -.480, .776);
const _dialOut = V3(0, -.8, .6);
const _dialUp = V3(0, .6, .8);

const _lineStart = -.045;
const _lineEnd = .172;

final _sheetSea = Sheet.onSea(
  port,
  course,
  Day.reached - _lineStart * sheetScale,
);

/// The seat of the pilot in daylight: the chart on the knee, both hands and
/// the dial over the panel.
class Knee {
  Knee(this.at);

  final Moment at;

  static bool started(Moment at) => at(_downTo) > 0;

  /// Prints the chart that lies on the knee.
  static Future<Skin> print(Image grain) =>
      Sheet.print(grain, _sheetSea, Day.paper);

  bool get _inside => at(_buckles) > 0;

  double get _hum => sin(at.clock * .9) * .6 + sin(at.clock * .37) * .4;

  /// How far the horizon has slipped while nobody looked, and how the stick
  /// brings it back.
  double get _slip {
    final t = at(_tips);
    if (t < .62) return Curves.easeInOutSine.transform(t / .62);
    final back = (t - .62) / .38;
    return cos(back * pi * 1.35) * (1 - Curves.easeInOutSine.transform(back));
  }

  double get _push {
    final t = ((at(_tips) - .56) / .40).clamp(0.0, 1.0);
    return sin(pi * t);
  }

  Stance get plane => Stance.flying(
    port + V3(0, 0, 60 + .3 * _hum),
    heading: course * pi / 180 - .03 * _slip,
    pitch: .030 + .006 * sin(at.clock * .61) - .012 * _slip,
    bank: .014 * _hum - .105 * _slip,
  );

  static final _close = View.at(
    _sheetSea.at(const V3(Sheet.line + .03, _lineStart + .005, 0)),
    57,
    course,
    -84,
    40,
  );
  static final _paper = Sheet.fromSea(_close, _sheetSea, course);
  static const _seat = View(V3(.085, -1.13, 1.00), .5, -25.5, 57);
  static const _atDial = View(V3(.150, -.955, .905), 0, -8.5, 33);

  static const _atLine = View(V3(.150, -1.00, .80), 0, -46, 47);

  /// The view in the plane. On its way to the dial it leans into the line
  /// first and leaves over the edge of the paper.
  View get view {
    final seat = _paper.towards(_seat, at(_backTo));
    final share = at(_toDial);
    if (share == 0) return seat;
    return seat
        .towards(_atLine, share)
        .towards(_atLine.towards(_atDial, share), share);
  }

  void draw(Canvas canvas, Stock stock) {
    if (_inside) {
      _cabin(canvas, stock);
      return;
    }
    final day = Day(at);
    final above = View.mix([(day.aloneView, 1), (_close, at(_downTo))]);
    day.fly(
      canvas,
      stock,
      above.lens,
      paper: at(_allPaper),
      ahead: 190 * at(_ahead),
    );
    if (at(_onPaper) == 0) return;
    final lens = Sheet.fromSea(above, _sheetSea, course).lens;
    final sheet = _sheet(stock);
    canvas.saveLayer(
      null,
      Paint()..color = Color.fromRGBO(0, 0, 0, at(_onPaper)),
    );
    sheet.draw(canvas, lens, V3.up, (_) => 1);
    _course(canvas, stock, lens, sheet);
    canvas.restore();
  }

  void _cabin(Canvas canvas, Stock stock) {
    final lens = view.lens;
    final flying = plane;
    final light = dayLight.inside(flying);
    final sun = light.sun;
    Day(at).open(canvas, stock, lens.outside(flying));
    void solid(
      Solid solid, {
      Stance stance = const Stance(V3.zero),
      Image? colours,
      Offset white = cockpitWhite,
    }) => solid.draw(
      canvas,
      lens,
      stance: stance,
      light: light,
      colours: colours ?? stock.metal.sizes[at(_toDial) > .35 ? 0 : 1],
      white: white,
    );

    stock.nose.propeller(
      canvas,
      lens,
      light: light,
      colours: stock.first.at(900, 240),
      white: planeWhite,
      spin: at.clock * 41,
    );
    canvas.drawPicture(_room(stock));
    final hands = stock.hands.sizes.first;
    solid(stock.stick, stance: _stick, colours: hands, white: handsWhite);
    _chart(canvas, stock, lens, sun);
    if (_writes) {
      solid(stock.writing, stance: _hand, colours: hands, white: handsWhite);
    }
    _pointer(canvas, stock, lens, sun, solid);
  }

  static (double, double, Picture)? _drawn;

  /// Everything around the pilot that does not move. It stands still as long
  /// as the lens does, so it is drawn once for every place of the lens.
  Picture _room(Stock stock) {
    final place = (at(_backTo), at(_toDial));
    if (_drawn case (final back, final dial, final picture)?
        when (back, dial) == place) {
      return picture;
    }
    _drawn?.$3.dispose();
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    final lens = view.lens;
    final light = dayLight.inside(_level);
    stock.nose.draw(
      canvas,
      lens,
      stance: const Stance(V3.zero),
      light: light,
      colours: stock.first.at(900, 240),
      white: planeWhite,
      still: true,
    );
    stock.cabin.draw(
      canvas,
      lens,
      stance: const Stance(V3.zero),
      light: light,
      colours: stock.metal.sizes[place.$2 > .35 ? 0 : 1],
      white: cockpitWhite,
    );
    final picture = recorder.endRecording();
    _drawn = (place.$1, place.$2, picture);
    return picture;
  }

  static final _level = Stance.flying(V3.zero, heading: course * pi / 180);

  bool get _writes => at(_comes) > 0 && at(_lifts) < 1;

  double get _tip => _lineStart + (_lineEnd - _lineStart) * at(_draws);

  Sheet _sheet(Stock stock) =>
      Sheet(stock.sheet, bent: at(_buckles), seconds: at.clock);

  /// Around the foot of the stick, which stands between the legs.
  Stance get _stick {
    const foot = V3(-.005, -.70, .06);
    const grip = V3(-.005, -.675, .475);
    final aside = .016 * _hum * .3 + .10 * _push;
    const forward = V3(0, 1, 0);
    V3 lean(V3 v) => v.turned(forward, aside);
    return Stance(
      foot + lean(grip - foot),
      right: lean(const V3(1, 0, 0)),
      up: lean(V3.up),
    );
  }

  Stance get _hand {
    final own = Sheet.table;
    final away = 1 - at(_comes);
    final up = at(_lifts);
    final t = at.clock;
    final busy = sin(pi * at(_draws));
    final tip =
        Sheet(const Skin([]), bent: 1, seconds: t).at(Sheet.line, _tip) +
        own.right * (.26 * away + .30 * up) +
        own.ahead * (-.20 * away - .16 * up) +
        own.up * (.10 * away + .02 * sin(pi * away) + .12 * up);
    final turn = .20 * away + .16 * up + .05 * (at(_draws) - .5);
    final lean = .012 * sin(t * 5.1) * busy + .16 * (away + up);
    final right = own.right.turned(own.up, turn);
    final ahead = own.ahead.turned(own.up, turn).turned(right, -lean);
    return Stance(tip, right: right, ahead: ahead, up: right.cross(ahead));
  }

  void _chart(Canvas canvas, Stock stock, Lens lens, V3 sun) {
    final sheet = _sheet(stock);
    final bent = at(_buckles);
    if (bent > 0) {
      canvas.drawPath(
        sheet.outline(lens, const V3(.012, .010, -.022)),
        Paint()
          ..color = Color.fromRGBO(10, 14, 18, .5 * bent)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
      );
    }
    canvas.saveLayer(null, Paint());
    sheet.draw(canvas, lens, sun, _shade);
    _course(canvas, stock, lens, sheet);
    if (_writes) {
      stock.writing.shadow(
        canvas,
        lens,
        stance: _hand,
        sun: sun,
        on: Stance(
          sheet.at(Sheet.line, _tip),
          up: sheet.facing(Sheet.line, min(_tip, .10)),
        ),
        color: const Color(0x8A16293A),
        soft: 3.5,
        blend: BlendMode.srcATop,
        nearest: .05,
      );
    }
    canvas.restore();
  }

  /// The posts of the windscreen throw a soft band over the paper that
  /// wanders as the plane leans.
  double _shade(V3 place) {
    final way = (place.x - .20) * .82 + (place.y + .98) * .57;
    final off = way - .05 * _slip - .010 * _hum;
    final band = exp(-pow(off / .034, 4));
    return 1 - .72 * band * at(_buckles);
  }

  void _course(Canvas canvas, Stock stock, Lens lens, Sheet sheet) {
    final length = route.length;
    route.draw(
      canvas,
      lens,
      stock,
      from: (Day.reached + (_tip - _lineStart) * sheetScale) / length,
      share: (Day.reached + (.2035 - _lineStart) * sheetScale) / length,
      wide: Day.planned,
      scale: sheetScale,
      strength: Day.plannedStrength,
      thinnest: 1.6,
      onto: sheet.onto(_sheetSea),
    );
    route.draw(
      canvas,
      lens,
      stock,
      from: (Day.reached - .1585 * sheetScale) / length,
      share: (Day.reached + (_tip - _lineStart) * sheetScale) / length,
      wide: .34,
      scale: sheetScale,
      strength: .92,
      onto: sheet.onto(_sheetSea),
    );
  }

  void _pointer(
    Canvas canvas,
    Stock stock,
    Lens lens,
    V3 sun,
    void Function(Solid solid, {Stance stance}) solid,
  ) {
    final angle = _angle;
    final stance = Stance(
      _dial + _dialOut * .0022,
      right: const V3(1, 0, 0).turned(_dialOut, -angle),
      ahead: _dialUp.turned(_dialOut, -angle),
      up: _dialOut,
    );
    stock.needle.shadow(
      canvas,
      lens,
      stance: stance,
      sun: sun,
      on: Stance(_dial - _dialOut * .002, up: _dialOut),
      color: const Color(0x99000308),
      soft: 1.2 + 1.6 * at(_toDial),
      nearest: .05,
    );
    solid(stock.needle, stance: stance);
    solid(stock.pane);
    _reflection(canvas, lens);
  }

  /// The sky in the glass over the dial.
  void _reflection(Canvas canvas, Lens lens) {
    Offset on(double x, double y) {
      final seen = lens.project(
        _dial + V3(x, 0, 0) + _dialUp * y + _dialOut * .0075,
      );
      return Offset(seen.x, seen.y);
    }

    Path round(double x, double y, double reach) => Path()
      ..addPolygon([
        for (var i = 0; i < 72; i++)
          on(x + reach * cos(i * pi / 36), y + reach * sin(i * pi / 36)),
      ], true);
    final sway = .003 * _hum;
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        round(0, 0, .0492),
        round(.022 + sway, -.026, .064),
      ),
      Paint()
        ..shader = Gradient.linear(on(-.03, .045), on(.004, -.004), const [
          Color(0x58D6E6F2),
          Color(0x10D6E6F2),
        ]),
    );
  }

  /// Radians to the right of straight ahead.
  double get _angle {
    final t = at.clock;
    final lost = -1.35 + .16 * sin(t * .8) + .07 * sin(t * 2.3);
    final live = .010 * sin(t * 1.9) + .006 * sin(t * 4.7);
    final s = at(_homes) * 5;
    if (s <= 0) return lost;
    final swing = exp(-s * .95) * cos(s * 2.7);
    return lost * swing + live;
  }
}

extension on Light {
  Light inside(Stance stance) => Light(
    sun: stance.wayInside(sun),
    sunTint: sunTint,
    sky: sky,
    ground: ground,
    shine: shine,
  );
}
