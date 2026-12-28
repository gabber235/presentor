import "dart:math";
import "dart:typed_data";
import "dart:ui";

import "package:flutter/animation.dart";

import "chart.dart";
import "day.dart";
import "plate.dart";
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

  static bool started(Moment at) => at(_ahead) > 0;

  /// Prints the chart that lies on the knee.
  static Future<Print> print(Image grain, Image light, Lantern lantern) =>
      Sheet.print(grain, light, lantern, _sheetSea, Day.paper);

  bool get _inside => at(_buckles) > 0;

  double get _hum => sin(at.clock * .9) * .6 + sin(at.clock * .37) * .4;

  /// How far the horizon has slipped while nobody looked, and how the stick
  /// brings it back.
  double get _slip {
    final t = at(_tips);
    if (t < .62) return Curves.easeInOutSine.exact.transform(t / .62);
    final back = (t - .62) / .38;
    return cos(back * pi * 1.35) *
        (1 - Curves.easeInOutSine.exact.transform(back));
  }

  double get _push {
    final t = ((at(_tips) - .56) / .40).clamp(0.0, 1.0);
    return sin(pi * t);
  }

  /// How far the plane leans over, 1 being as far as it slips. The light in
  /// the cabin was traced for these leans.
  double get _lean => _slip - .133 * _hum;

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
    final sheet = _sheet;
    canvas.saveLayer(
      null,
      Paint()..color = Color.fromRGBO(0, 0, 0, at(_onPaper)),
    );
    sheet.draw(canvas, lens, stock.sheet, 0);
    _course(canvas, stock, lens, sheet);
    canvas.restore();
  }

  static double _between(double way, double from, double to) => Curves
      .easeInOutSine
      .exact
      .transform(((way - from) / (to - from)).clamp(0.0, 1.0));

  void _cabin(Canvas canvas, Stock stock) {
    final lens = view.lens;
    final light = dayLight.inside(plane);
    final sits = _between(at(_backTo), .22, .42);
    final closer = _between(at(_toDial), .80, .96);
    _outside(canvas, stock, lens);
    void around(Map<String, Plate> plates) {
      for (final layer in const ["nose", "posts", "room", "coaming", "pod"]) {
        (plates[layer] ?? stock.seat[layer]!).draw(canvas, lens, lean: _lean);
      }
    }

    canvas.over(
      closer,
      () =>
          canvas.over(sits, () => around(stock.lap), () => around(stock.seat)),
      () => around(stock.dial),
    );
    _pointer(canvas, stock, lens, light.sun);
    if (at(_toDial) == 1) return;
    void own(Map<String, Plate> plates) {
      for (final layer in const ["shins", "legs"]) {
        plates[layer]!.draw(canvas, lens, lean: _lean);
      }
      plates["stick"]!.draw(canvas, lens, lean: _lean, stance: _stick);
    }

    canvas.over(sits, () => own(stock.lap), () => own(stock.seat));
    _chart(canvas, stock, lens, light.sun);
    if (!_writes) return;
    stock.seat["writing"]!.draw(canvas, lens, lean: _lean, stance: _hand);
  }

  /// The sea lies far behind what the eye is on, so it is a little soft.
  void _outside(Canvas canvas, Stock stock, Lens lens) {
    final soft = 1.1 * at(_backTo) + 1.3 * at(_toDial);
    if (soft > 0) {
      canvas.saveLayer(
        null,
        Paint()..imageFilter = ImageFilter.blur(sigmaX: soft, sigmaY: soft),
      );
    }
    Day(at).open(canvas, stock, lens.outside(plane));
    if (soft > 0) canvas.restore();
    _propeller(canvas, lens);
  }

  /// A turning propeller is hardly there: a veil that shimmers a little.
  void _propeller(Canvas canvas, Lens lens) {
    const around = 60;
    const rings = [(.25, .0), (.55, .020), (.92, .034), (1.10, .0)];
    final spots = Float32List(around * rings.length * 2);
    final tints = Int32List(around * rings.length);
    final cells = <int>[];
    for (final (r, (reach, veil)) in rings.indexed) {
      for (var i = 0; i < around; i++) {
        final turn = i * 2 * pi / around;
        final n = r * around + i;
        final seen = lens.project(
          V3(reach * cos(turn), 2.29, reach * sin(turn)),
        );
        spots
          ..[n * 2] = seen.x
          ..[n * 2 + 1] = seen.y;
        final beat = 1 + .45 * cos(2 * (turn - at.clock * 1.7));
        tints[n] = (veil * beat * 255).round() << 24 | 0xB9C4C8;
        if (r == 0) continue;
        final next = r * around + (i + 1) % around;
        cells.addAll([n - around, n, next, n - around, next, next - around]);
      }
    }
    final mesh = Vertices.raw(
      VertexMode.triangles,
      spots,
      colors: tints,
      indices: Uint16List.fromList(cells),
    );
    canvas.drawVertices(mesh, BlendMode.dst, Paint());
    mesh.dispose();
  }

  bool get _writes => at(_comes) > 0 && at(_lifts) < 1;

  double get _tip => _lineStart + (_lineEnd - _lineStart) * at(_draws);

  Sheet get _sheet => Sheet(bent: at(_buckles), seconds: at.clock);

  /// Where the hands were while their light was traced.
  static const _gripped = V3(-.005, -.675, .475);
  static final _touched = Stance(
    const Sheet(bent: 1, seconds: 0).at(Sheet.line, .060),
    ahead: Sheet.table.ahead,
    up: Sheet.table.up,
  );

  /// Around the foot of the stick, which stands between the legs.
  Stance get _stick {
    const foot = V3(-.005, -.70, .06);
    final aside = .016 * _hum * .3 + .10 * _push;
    const forward = V3(0, 1, 0);
    V3 lean(V3 v) => v.turned(forward, aside);
    return Stance.moving(
      const Stance(_gripped),
      Stance(
        foot + lean(_gripped - foot),
        right: lean(const V3(1, 0, 0)),
        up: lean(V3.up),
      ),
    );
  }

  Stance get _hand {
    final own = Sheet.table;
    final away = 1 - at(_comes);
    final up = at(_lifts);
    final t = at.clock;
    final busy = sin(pi * at(_draws));
    final tip =
        Sheet(bent: 1, seconds: t).at(Sheet.line, _tip) +
        own.right * (.26 * away + .30 * up) +
        own.ahead * (-.20 * away - .16 * up) +
        own.up * (.10 * away + .02 * sin(pi * away) + .12 * up);
    final turn = .20 * away + .16 * up + .05 * (at(_draws) - .5);
    final lean = .012 * sin(t * 5.1) * busy + .16 * (away + up);
    final right = own.right.turned(own.up, turn);
    final ahead = own.ahead.turned(own.up, turn).turned(right, -lean);
    return Stance.moving(
      _touched,
      Stance(tip, right: right, ahead: ahead, up: right.cross(ahead)),
    );
  }

  void _chart(Canvas canvas, Stock stock, Lens lens, V3 sun) {
    final sheet = _sheet;
    canvas.saveLayer(null, Paint());
    sheet.draw(canvas, lens, stock.sheet, (_lean + .4) / 1.6 * 7);
    _course(canvas, stock, lens, sheet);
    if (_writes) {
      stock.seat["writing"]!.shadow(
        canvas,
        lens,
        stance: _hand,
        sun: sun,
        on: Stance(
          sheet.at(Sheet.line, _tip),
          up: sheet.facing(Sheet.line, min(_tip, .06)),
        ),
        color: const Color(0x7016293A),
        soft: 4,
        blend: BlendMode.srcATop,
      );
    }
    canvas.restore();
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

  void _pointer(Canvas canvas, Stock stock, Lens lens, V3 sun) {
    const face = Stance(_dial, ahead: _dialUp, up: _dialOut);
    final stance = Stance.moving(
      face,
      Stance(
        _dial,
        right: const V3(1, 0, 0).turned(_dialOut, -_angle),
        ahead: _dialUp.turned(_dialOut, -_angle),
        up: _dialOut,
      ),
    );
    final needle = stock.dial["needle"]!;
    needle.shadow(
      canvas,
      lens,
      stance: stance,
      sun: sun,
      on: Stance(_dial - _dialOut * .002, up: _dialOut),
      color: const Color(0x99000308),
      soft: .8 + 1.6 * at(_toDial),
    );
    needle.draw(canvas, lens, stance: stance);
    stock.dial["pane"]!.draw(canvas, lens, shines: true);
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
