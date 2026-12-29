import "dart:math";
import "dart:typed_data";
import "dart:ui";

import "camera.dart";
import "chart.dart";
import "day.dart";
import "flight.dart";
import "pace.dart";
import "plate.dart";
import "score.dart";
import "sheet.dart";
import "solid.dart";
import "space.dart";
import "stock.dart";

final knee = Stretch(
  "the knee",
  68.4,
  19.5,
  "Fourteen hours is a long time in a little Cessna built for spraying crops. "
      "There was no autopilot, so Jay had to balance the chart on his knee and "
      "plot his course with one hand while he flew the plane with the other.",
  marks: const {
    "at the line": 74,
    "on his knee": 78,
    "the pencil touches": 81.3,
    "the horizon tips": 84,
  },
);

final needle = Stretch(
  "the needle",
  87.9,
  9,
  "He picked up the radio beacon on Norfolk, and the needle on his instrument "
      "panel pointed straight ahead.",
  marks: const {"the needle turns": 91},
);

const _allPaper = Move(69.3, 3.4);
const _onPaper = Move(73.7, .8);
const _clears = Move(74.5, 1.4);
const _buckles = Move(74.5, 4.6);
const _comes = Move(78.7, 2.5);
const _lowers = Move(79.2, 2.2);
const _draws = Move(81.4, 6.2, Reaching());
const _lifts = Move(88.9, 1.9);

const _slips = Move(79.6, 5);
const _slipsBack = Move(83.8, 2.8);
const _slipsOver = Move(85.6, 2.6);
const _pushes = Move(83.3, 1.9);
const _pushesLess = Move(84.9, 2.6);

final _finds = Swing(often: 2.7, damping: .27, builds: 1.4);
const _found = 90.6;

const _dial = V3(.150, -.480, .776);
const _dialOut = V3(0, -.8, .6);
const _dialUp = V3(0, .6, .8);

/// The seat of the pilot in daylight: the chart on the knee, both hands and
/// the dial over the panel.
class Knee {
  Knee(this.at);

  final Moment at;

  static bool started(Moment at) => at.now > 68.6;

  /// Prints the chart that lies on the knee.
  static Future<Print> print(Image grain, Image light, Lantern lantern) =>
      Sheet.print(grain, light, lantern, sheetSea, Day.paper);

  bool get _inside => at(_buckles) > 0;

  double get _hum => sin(at.clock * .9) * .6 + sin(at.clock * .37) * .4;

  /// How far the horizon has slipped while nobody looked, and how the stick
  /// brings it back, a little too far at first.
  double get _slip => at(_slips) - 1.14 * at(_slipsBack) + .14 * at(_slipsOver);

  double get _push => at(_pushes) - at(_pushesLess);

  /// How far the plane leans over, 1 being as far as it slips. The light in
  /// the cabin was traced for these leans.
  double get _lean => _slip - .133 * _hum;

  Stance get plane => Stance.flying(
    port + V3(0, 0, 60 + .3 * _hum),
    heading: course * pi / 180 - .03 * _slip,
    pitch: .030 + .006 * sin(at.clock * .61) - .012 * _slip,
    bank: .014 * _hum - .105 * _slip,
  );

  double get _seated => Camera.toSeat.share(at.now);

  double get _nears => Camera.toDial.share(at.now);

  void draw(Canvas canvas, Stock stock) {
    if (_inside) {
      _cabin(canvas, stock);
      return;
    }
    _above(canvas, stock);
    final lens = Camera(at).inside.lens;
    final sheet = _sheet;
    canvas.faded(at(_onPaper), () {
      sheet.draw(canvas, lens, stock.sheet, 0);
      _course(canvas, stock, lens, sheet);
    });
  }

  /// The chart the paper on the knee is a piece of.
  void _above(Canvas canvas, Stock stock) =>
      Day(at).leave(canvas, stock, Camera(at).over.lens, at(_allPaper));

  static double _between(double way, double from, double to) =>
      settle((way - from) / (to - from));

  void _cabin(Canvas canvas, Stock stock) {
    final lens = Camera(at).inside.lens;
    final light = dayLight.inside(plane);
    final sits = _between(_seated, .22, .42);
    final closer = _between(_nears, .80, .96);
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
    if (_nears == 1) return;
    void own(Map<String, Plate> plates) {
      for (final layer in const ["shins", "legs"]) {
        plates[layer]!.draw(canvas, lens, lean: _lean);
      }
      plates["stick"]!.draw(canvas, lens, lean: _lean, stance: _stick);
    }

    canvas
      ..over(sits, () => own(stock.lap), () => own(stock.seat))
      ..faded(1 - at(_clears), () => _above(canvas, stock));
    _chart(canvas, stock, lens, light.sun);
    if (!_writes) return;
    stock.seat["writing"]!.draw(canvas, lens, lean: _lean, stance: _hand);
  }

  /// The sea lies far behind what the eye is on, so it is a little soft.
  void _outside(Canvas canvas, Stock stock, Lens lens) {
    final soft = 1.1 * _seated + 1.3 * _nears;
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

  /// The paper has a fold on the way, which slows the pencil down.
  double get _tip => _stroke.at(at(_draws));

  static final _stroke = Stroke(
    lineStart,
    lineEnd,
    (place) => 1 + .7 * exp(-pow((place - Sheet.long / 6) / .02, 2)),
  );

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

  /// The hand comes in an arc: over the paper first and then down on it, with
  /// the wrist a little behind the arm.
  Stance get _hand {
    final own = Sheet.table;
    final away = 1 - at(_comes);
    final above = 1 - at(_lowers);
    final up = at(_lifts);
    final t = at.clock;
    final late = at.now - .22;
    final wrist = 1 - _comes.at(late);
    final drawn = _draws.at(late);
    final writing = 4 * drawn * (1 - drawn);
    final tip =
        Sheet(bent: 1, seconds: t).at(Sheet.line, _tip) +
        own.right * (.27 * away + .30 * up * up) +
        own.ahead * (-.21 * away + .05 * above * away - .15 * up) +
        own.up * (.085 * above + .05 * above * away + .10 * up);
    final turn =
        .30 * wrist +
        .18 * _lifts.at(late) +
        .10 * (drawn - .5) * (1 - wrist) +
        .004 * sin(t * 2.1);
    final lean =
        .006 * sin(t * 4.3) * writing +
        .20 * (1 - _lowers.at(late)) +
        .16 * _lifts.at(late) -
        .025 * writing;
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
      from: (Flight.plotted + (_tip - lineStart) * sheetScale) / length,
      share: (Flight.plotted + (.2035 - lineStart) * sheetScale) / length,
      wide: Day.planned,
      scale: sheetScale,
      strength: Day.plannedStrength,
      thinnest: 1.6,
      onto: sheet.onto(sheetSea),
    );
    route.draw(
      canvas,
      lens,
      stock,
      from: (Flight.plotted - .1585 * sheetScale) / length,
      share: (Flight.plotted + (_tip - lineStart) * sheetScale) / length,
      wide: .34,
      scale: sheetScale,
      strength: .92,
      onto: sheet.onto(sheetSea),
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
      soft: .8 + 1.6 * _nears,
    );
    needle.draw(canvas, lens, stance: stance);
    stock.dial["pane"]!.draw(canvas, lens, shines: true);
  }

  /// Radians to the right of straight ahead. The needle wanders until the
  /// beacon pulls at it, and then swings out like anything on a spring.
  double get _angle {
    final t = at.clock;
    final lost = -1.35 + .16 * sin(t * .8) + .05 * sin(t * 2.3);
    final live = .010 * sin(t * 1.9) + .005 * sin(t * 4.1);
    return lost * _finds.left(at.now - _found) + live;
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
