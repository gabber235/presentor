import "dart:math";
import "dart:ui";

import "package:presentor/presentor.dart" hide steps;
import "package:presentor_3d/presentor_3d.dart";

import "chart.dart";
import "curve.dart";
import "day.dart";
import "dials.dart";
import "flight.dart";
import "hands.dart";
import "hull.dart";
import "loose.dart";
import "pace.dart";
import "paper.dart";
import "score.dart";
import "space.dart";
import "stage.dart";
import "stock.dart";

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

const _sitsDown = Move(73.8, 8.6);
const _nears = Move(87.9, 7.2);

final _finds = Swing(often: 2.7, damping: .27, builds: 1.4);
const _found = 90.6;

/// When all there is to see is paper, so that nobody sees that it is the paper
/// on the knee from then on.
const onKneeFrom = 72.7;

/// The paper has a fold on the way, which slows the pencil down.
final _stroke = Stroke(
  lineStart,
  lineEnd,
  (place) => 1 + .7 * exp(-pow((place - Paper.long / 6) / .02, 2)),
);

/// The seat of the pilot in daylight: the chart on the knee, both hands and
/// the dial over the panel.
extension Knee on Moment {
  bool get isOnKnee => now >= onKneeFrom;

  /// How much of the sea is paper before the camera gets to it.
  double get allPaper => this(_allPaper);

  double get _hum => sin(clock * .9) * .6 + sin(clock * .37) * .4;

  /// How far the horizon has slipped while nobody looked, and how the stick
  /// brings it back, a little too far at first.
  double get _slip =>
      this(_slips) - 1.14 * this(_slipsBack) + .14 * this(_slipsOver);

  double get _push => this(_pushes) - this(_pushesLess);

  /// How the plane hangs over the sea that is outside.
  Stance get overSea => Stance.flying(
    port + V3(0, 0, 60 + .3 * _hum),
    heading: course * pi / 180 - .03 * _slip,
    pitch: .030 + .006 * sin(clock * .61) - .012 * _slip,
    bank: .014 * _hum - .105 * _slip,
  );

  /// Draws what is outside. The sea lies far behind what the eye is on, so it
  /// is a little soft.
  void outside(Canvas canvas, Lens lens, Daylight day) {
    if (this(_clears) == 0) return;
    final soft =
        1.1 * this(_sitsDown) +
        1.3 * (this(_nears) - this(looksUp) + this(looksDown)) +
        14 * closeUp;
    canvas.saveLayer(
      null,
      Paint()..imageFilter = ImageFilter.blur(sigmaX: soft, sigmaY: soft),
    );
    openSea(canvas, lens.outside(overSea), day);
    canvas.restore();
  }

  /// Draws the rest of the chart around the paper, until it is gone, and the
  /// pencil line on it.
  void onPaper(Canvas canvas, Lens lens, Daylight day) {
    final paper = _paper;
    final rest = 1 - this(_clears);
    if (rest > 0) {
      final rim = Path()
        ..addPolygon([
          for (final at in paper.rim)
            if (lens.project(at) case Point(:final x, :final y)) Offset(x, y),
        ], true);
      final onSea = lens.inside(Paper.planeOnSea.inverse);
      void around(double much, {required bool inside}) {
        if (much == 0) return;
        final all = Path()..addRect(const Rect.fromLTRB(-40, -40, 1960, 1120));
        canvas
          ..save()
          ..clipPath(
            inside ? rim : Path.combine(PathOperation.difference, all, rim),
          );
        if (much < 1) {
          canvas.saveLayer(
            null,
            Paint()..color = const Color(0xff000000).withValues(alpha: much),
          );
        }
        sea(canvas, onSea, day);
        if (much < 1) canvas.restore();
        canvas.restore();
      }

      around(rest, inside: false);
      around(1 - this(_onPaper), inside: true);
    }
    _course(canvas, lens, paper);
  }

  Paper get _paper => Paper(this(_buckles));

  double get _tip => _stroke.at(this(_draws));

  /// The line that is drawn already, and the lighter one that is planned.
  void _course(Canvas canvas, Lens lens, Paper paper) {
    final strength = this(_onPaper) * (1 - this(_nears));
    if (strength == 0) return;
    double far(double place) =>
        (Flight.plotted + (place - lineStart) * paperScale) / route.length;
    final stock = Stock.ready!;
    route
      ..draw(
        canvas,
        lens,
        stock,
        from: far(_tip),
        share: far(.2035),
        wide: Day.planned,
        scale: paperScale,
        strength: Day.plannedStrength * strength,
        thinnest: 1.6,
        onto: paper.fromSea,
      )
      ..draw(
        canvas,
        lens,
        stock,
        from: far(lineStart - .1585),
        share: far(_tip),
        wide: .34,
        scale: paperScale,
        strength: .92 * strength,
        onto: paper.fromSea,
      );
  }

  /// Around the foot of the stick, which stands between the legs.
  Stance get _stick {
    const foot = V3(-.005, -.70, .06);
    const gripped = V3(-.005, -.675, .475);
    final aside = .016 * _hum * .3 + .10 * _push;
    V3 lean(V3 v) => v.turned(const V3(0, 1, 0), aside);
    return Stance(
      foot + lean(gripped - foot),
      right: lean(const V3(1, 0, 0)),
      up: lean(V3.up),
    );
  }

  /// The hand comes in an arc: over the paper first and then down on it, with
  /// the wrist a little behind the arm.
  Stance get _hand {
    final own = Paper.table;
    final away = 1 - this(_comes);
    final above = 1 - this(_lowers);
    final up = this(_lifts);
    final late = now - .22;
    final wrist = 1 - _comes.at(late);
    final drawn = _draws.at(late);
    final writing = 4 * drawn * (1 - drawn);
    final tip =
        const Paper(1).at(Paper.line, _tip) +
        own.right * (.27 * away + .30 * up * up) +
        own.ahead * (-.21 * away + .05 * above * away - .15 * up) +
        own.up * (.085 * above + .05 * above * away + .10 * up);
    final turn =
        .30 * wrist +
        .18 * _lifts.at(late) +
        .10 * (drawn - .5) * (1 - wrist) +
        .004 * sin(clock * 2.1);
    final lean =
        .006 * sin(clock * 4.3) * writing +
        .20 * (1 - _lowers.at(late)) +
        .16 * _lifts.at(late) -
        .025 * writing;
    final right = own.right.turned(own.up, turn);
    final ahead = own.ahead.turned(own.up, turn).turned(right, -lean);
    return Stance(tip, right: right, ahead: ahead, up: right.cross(ahead));
  }

  /// Degrees to the right of straight ahead. The needle wanders until the
  /// beacon pulls at it, and then swings out like anything on a spring.
  double get needleTurn {
    if (!isOnKnee) return 128;
    final lost = -1.35 + .16 * sin(clock * .8) + .05 * sin(clock * 2.3);
    final live = .010 * sin(clock * 1.9) + .005 * sin(clock * 4.1);
    return (lost * _finds.left(now - _found) + live) * 180 / pi +
        tuned +
        dragged;
  }

  /// Where the shadow of the needle lies, from the needle.
  Spot needleShade(Daylight day) {
    final sun = sunInside(day);
    const deep = finderDepth * 1000 - .6;
    final per = deep / max(sun.dot(finderOut), .2);
    final right = finderUp.cross(finderOut);
    return Spot(
      -sun.dot(right) * per,
      sun.dot(finderUp) * per,
      z: -deep,
      turn: needleTurn,
    );
  }
}

Signal<Spot> _while(
  bool Function(Moment at) isThere,
  Stance Function(Moment) of,
) => Signal.derived((signals) {
  final at = signals.read(moment);
  return at.isOnKnee && isThere(at) ? of(at).onSlide : outOfSight;
}, initialValue: outOfSight);

bool _always(Moment at) => true;

Stance _still(Moment at) => const Stance(V3.zero);

final _here = _while(_always, _still);

/// Cloth over a leg: it bunches up behind the knee and at the hip.
Shape _leg(double side, int seed) {
  final random = Random(seed);
  const bones = [
    (V3(.105, -1.36, .300), .094),
    (V3(.118, -1.10, .368), .092),
    (V3(.146, -.86, .438), .084),
    (V3(.165, -.70, .487), .076),
    (V3(.170, -.60, .478), .071),
    (V3(.168, -.535, .415), .067),
    (V3(.160, -.47, .28), .064),
    (V3(.150, -.40, .10), .062),
  ];
  Ruler ruler(double Function(V3 at, double radius) of) => Ruler([
    for (final (i, (at, radius)) in bones.indexed)
      (i.toDouble(), of(at, radius)),
  ]);
  final (x, y, z, thick) = (
    ruler((at, _) => at.x),
    ruler((at, _) => at.y),
    ruler((at, _) => at.z),
    ruler((_, radius) => radius),
  );
  V3 at(double k) {
    final t = k.clamp(0.0, bones.length - 1.0);
    return V3(x.at(t), y.at(t), z.at(t));
  }

  double normal() =>
      sqrt(-2 * log(1 - random.nextDouble())) *
      cos(2 * pi * random.nextDouble());
  final folds = [
    for (var i = 0; i < 30; i++)
      if (.2 + 6 * random.nextDouble() case final near)
        (
          near: near,
          spot: 2 * pi * random.nextDouble(),
          lean: normal() * .5,
          wide: .07 + .07 * random.nextDouble(),
          reach: .6 + .8 * random.nextDouble(),
          high:
              .030 +
              .085 *
                  (exp(-pow((near - 4.8) / .9, 2)) +
                      exp(-pow((near - .8) / 1.0, 2))),
        ),
  ];
  double folded(double k, double turn) =>
      folds
          .map((fold) {
            final off = (turn - fold.spot + pi) % (2 * pi) - pi;
            final line =
                (k - fold.near - fold.lean * off - .12 * sin(off * 2)) /
                fold.wide;
            return fold.high *
                exp(-pow(line.abs(), 1.35) - pow(off / fold.reach, 2));
          })
          .reduce((a, b) => a + b) +
      .045 * exp(-pow((k - 4.6) / .8, 2)) * pow(sin(turn), 2);
  const right = V3(1, 0, 0);
  return skinOf(
    [
      for (final k in steps(0, bones.length - 1, 220))
        if ((at(k + .06) - at(k - .06)).unit case final way)
          if (right.cross(way).unit case final up)
            [
              for (var i = 0; i < 96; i++)
                if (2 * pi * i / 96 case final turn)
                  if (folded(k, turn) case final fold)
                    if (at(k) +
                            right * (cos(turn) * thick.at(k) * (1.02 + fold)) +
                            up * (sin(turn) * thick.at(k) * (.96 + fold))
                        case final at)
                      V3(at.x * side, at.y, at.z),
            ],
    ],
    const Surface(
      Color(0xff68624c),
      rough: .95,
      grain: Grain(size: 1.5, depth: .2, patches: 50, uneven: .12),
    ),
    isAround: true,
    hasEnds: true,
    crease: 80,
  );
}

final _legs = Shape.group([_leg(1, 4), _leg(-1, 11)]);

/// The rest of the pilot, who is where the camera is: only their shadow shows.
final _nobody = Shape.group([
  turnedAt(const V3(.03, -1.30, 1.02), const V3(0, .1, 1), const [
    (0, -.125),
    (.05, -.115),
    (.083, -.07),
    (.098, 0),
    (.09, .06),
    (.06, .1),
    (0, .118),
  ], dark),
  turnedAt(const V3(.02, -1.34, .80), V3.up, const [
    (.16, -.42),
    (.19, -.2),
    (.20, -.02),
    (.12, .05),
    (0, .08),
  ], dark),
]);

final onTheKnee = [
  Solid(
    "paper",
    plane,
    (read) => read(_bend).shape,
    follows: _here,
    space: around,
    page: Paper.page,
  ),
  Solid("legs", plane, (read) => _legs, follows: _here, space: around),
  Solid(
    "the pilot",
    plane,
    (read) => _nobody,
    follows: _while((at) => at(_sitsDown) > .7, _still),
    space: around,
  ),
  ...holdingHand(_while(_always, (at) => at._stick), around),
  ...writingHand(
    _while((at) => at(_comes) > 0 && at(_lifts) < 1, (at) => at._hand),
    around,
  ),
];

final _bend = Signal.derived(
  (signals) => signals.read(moment)._paper,
  initialValue: const Paper(0),
);
