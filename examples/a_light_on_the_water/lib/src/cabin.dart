import "dart:math";

import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart" hide steps;
import "package:presentor_3d/presentor_3d.dart";

import "curve.dart";
import "day.dart";
import "dials.dart";
import "directing.dart";
import "hull.dart";
import "knee.dart";
import "loose.dart";
import "space.dart";
import "stage.dart";

const _frame = Surface(
  Color(0xff687270),
  rough: .40,
  grain: Grain(size: 6, depth: .04, patches: 90, uneven: .22),
);
const _bare = Surface(Color(0xffa8a8a4), rough: .30, metal: 1);
const _screw = Surface(Color(0xff969692), rough: .28, metal: 1);

/// The small ones in the panel, blackened so that they do not shine.
const _blackened = Surface(Color(0xff7c766c), rough: .24, metal: 1);
const _gasket = Surface(Color(0xff1a1b1c), rough: .62);
const _leather = Surface(
  Color(0xff222223),
  rough: .50,
  grain: Grain(size: 1.9, depth: .12, patches: 75, uneven: .28),
);
const _panel = Surface(
  Color(0xff2e3234),
  rough: .50,
  grain: Grain(size: 5, depth: .05, patches: 90, uneven: .22),
);
const _black = Surface(Color(0xff18191b), rough: .36);

/// Black with a coat of clear lacquer, which mirrors the lamps.
const _knob = Surface(Color(0xff141416), rough: .10);

/// Polished, but dark with age.
const _grips = Surface(Color(0xffecd6b0), rough: .12, metal: 1);
const _caps = Surface(Color(0xffa0917a), rough: .16, metal: 1);
const _gripsInShade = Surface(Color(0xff4a443a), rough: .12, metal: 1);
const _capsInShade = Surface(Color(0xff302d28), rough: .16, metal: 1);

/// The primer that shows where hands and boots have been.
const _primer = Surface(
  Color(0xff7a5a44),
  rough: .42,
  grain: Grain(size: 1.2, depth: .12, patches: 6, uneven: .5),
);
const _red = Surface(Color(0xff961a14), rough: .38);
const _white = Surface(Color(0xffe2e0d6), rough: .5);
const _glass = Surface(Color(0xff0a0c0e), rough: .2);
const _lining = Surface(
  Color(0xff5c6c4e),
  rough: .46,
  grain: Grain(size: 6, depth: .06, patches: 90, uneven: .25),
);

/// The same paint where nothing may shine in the eyes of the pilot.
const _shade = Surface(
  Color(0xff262c22),
  rough: .62,
  grain: Grain(size: 6, depth: .06, patches: 90, uneven: .25),
);
const _tubes = Surface(Color(0xff687656), rough: .38);
const _floor = Surface(Color(0xff2e3030), rough: .55);
const _rubber = Surface(Color(0xff08090a), rough: .8);
const _brass = Surface(
  Color(0xffe2b660),
  rough: .24,
  metal: 1,
  grain: Grain(size: .2, depth: .008, patches: 3, uneven: .07),
);

/// Where the eyes of the pilot are, more or less, for what is turned to them.
const _pilot = V3(0, -1.0, .9);

const _toPilot = V3(0, -1, 0);

Shape _rail(
  List<V3> line,
  double width,
  double thickness,
  Surface surface, {
  double corner = .0016,
  V3? facing,
  V3? towards,
}) => Shape.rail(
  [for (final at in line) spot(at)],
  width: width * 1000,
  thickness: thickness * 1000,
  corner: corner * 1000,
  surface: surface,
  facing: facing == null ? null : spot(facing),
  towards: towards == null ? null : spot(towards),
);

Shape _sheet(
  List<List<V3>> rows,
  Surface surface, {
  double crease = Shape.usualCrease,
}) => Shape.skin(
  [
    for (final row in rows) [for (final at in row) spot(at)],
  ],
  surface: surface,
  crease: crease,
);

/// Screws with a slot, each turned its own way.
List<Shape> _screws(
  List<(V3 at, V3 out)> places,
  double size,
  int seed, [
  Surface surface = _screw,
]) {
  final random = Random(seed);
  return [
    for (final (at, out) in places)
      if (spot(at) case (final x, final y, final z))
        Shape.group([
          Shape.turned(
            [
              (size * 1000, -2),
              (size * 1000, .8),
              (size * 860, 1.8),
              (size * 600, 2.2),
              (0, 2.3),
            ],
            surface: surface,
            sides: 24,
          ),
          Shape.box(
            size * 1720,
            size * 260,
            .4,
            surface: dark,
          ).at(Spot(0, 0, z: 2.1, turn: random.nextDouble() * 180)),
        ]).at(Spot.facing(x, y, z, out: spot(out))),
  ];
}

/// A spot of about [size] where the paint has worn off.
Shape _worn(V3 at, V3 out, double size, int seed) {
  final random = Random(seed);
  final waves = [
    for (final (i, high) in const [.24, .16, .13, .10, .08].indexed)
      (i + 2, high, random.nextDouble() * 2 * pi),
  ];
  final (x, y, z) = spot(at);
  return Shape.outline(
    Path()..addPolygon([
      for (final a in steps(0, 2 * pi, 49).take(48))
        if (size *
                500 *
                (1 +
                    waves
                        .map((it) => it.$2 * sin(it.$1 * a + it.$3))
                        .reduce((a, b) => a + b))
            case final reach)
          Offset(reach * 1.5 * cos(a), reach * sin(a)),
    ], true),
    .3,
    surface: _primer,
  ).at(Spot.facing(x, y, z, out: spot(out)));
}

/// The rail under the canopy, from the front to behind the pilot.
List<V3> _sill(int side) => [
  for (final s in steps(2.5, 4.4, 60)) canopyAt(s, (side + 1) / 2),
];

/// The inside of the skin: straight, then in to the rail, and never closer to
/// the outside than the thickness of the wall.
double _wallAt(int side, double y, double z) {
  final low = .455 + .07 * pow(((z - .03) / .5).clamp(0.0, 1.0), .7);
  final top = canopyAt((ahead - y).clamp(2.5, 4.4), 0).x.abs();
  final share = ((z - .56) / .14).clamp(0.0, 1.0);
  return side *
      min(low + (top - low) * share * share, wideAt(ahead - y, z) - .007);
}

/// [x], or less where the hull is too narrow for what is as thick as a tube.
double _inside(double x, double y, double z) =>
    min(x, wideAt(ahead - y, z + .016) - .020);

/// How far the leather goes to the side, which is never out of the window.
double _under(double x, double y, double z) {
  final behind = ahead - y;
  if (behind < opens) return x;
  final widest = wideAt(behind, min(z, canopyAt(behind, 0).z)) - .012;
  return x.clamp(-widest, widest);
}

/// One side of the cabin, with [high] over the rail for the hands, which starts
/// at [from].
List<Shape> _wall(int side, Surface high, double from) {
  final random = Random(6 + side);
  final dents = [
    for (var i = 0; i < 6; i++)
      (
        random.nextDouble() - .5,
        18 * (random.nextDouble() - .5),
        18 * (random.nextDouble() - .5),
      ),
  ];
  double dented(double y, double z) => dents
      .map((it) => sin(y * it.$2 + z * it.$3 + it.$1 * 6))
      .reduce((a, b) => a + b);
  final inwards = V3(-side * 1.0, 0, 0);
  final rib = [for (var i = 0; i < 5; i++) -.44 - .245 * i];
  final rivets = [
    for (final y in rib)
      for (var z = .06; z < .58; z += .034)
        for (final aside in const [-.021, .021]) (y + aside, z),
    for (var y = -.38; y > -1.6; y -= .034)
      for (final up in const [-.019, .019]) (y, .33 + up),
  ];
  return [
    for (final (highs, surface) in [
      (steps(1, 0, 12), high),
      (steps(0, -.55, 15), _lining),
    ])
      _sheet([
        for (final high in highs)
          [
            for (final y in steps(high > 0 ? from : -.30, -1.7, 70))
              if (.58 + high * (high > 0 ? canopyAt(ahead - y, 0).z - .58 : 1)
                  case final z)
                V3(_wallAt(side, y, z) + side * .0008 * dented(y, z), y, z),
          ],
      ], surface),
    for (final y in rib)
      _rail(
        [
          for (final z in steps(.03, .585, 22))
            V3(_wallAt(side, y, z) - side * .006, y, z),
        ],
        .030,
        .012,
        _lining,
        corner: .003,
        facing: inwards,
      ),
    _rail(
      [
        for (final y in steps(-.36, -1.6, 40))
          V3(_wallAt(side, y, .33) - side * .005, y, .33),
      ],
      .026,
      .010,
      _lining,
      corner: .003,
      facing: inwards,
    ),
    for (final (y, z) in rivets)
      turnedAt(
        V3(_wallAt(side, y, z) - side * .0004, y, z),
        V3(-side * 1.0, 0, .05),
        const [
          (.0034, -.001),
          (.0034, .0004),
          (.0026, .0012),
          (.0012, .0016),
          (0, .0017),
        ],
        _lining,
        sides: 10,
      ),
    tubeOf(
      [
        for (final y in steps(-.36, -1.6, 12))
          V3(side * _inside(.478, y, .600), y, .600 + .03 * (y + 1)),
      ],
      const [.0125],
      _tubes,
    ),
    tubeOf(
      [
        for (final y in steps(-.40, -1.02, 8))
          V3(side * _inside(.474, y, .598), y, .598 - .52 * (-.40 - y) / .62),
      ],
      const [.0100],
      _tubes,
    ),
    for (final (i, surface) in const [dark, _white, _red].indexed)
      tubeOf(
        [
          for (final y in steps(-.36, -1.6, 41))
            V3(
              side * (_inside(.478, y, .574) - .016 - .003 * i),
              y,
              .574 -
                  .009 * i +
                  .03 * (y + 1) -
                  .004 * pow(sin((y + .36) * 2 * pi / .245), 2),
            ),
        ],
        const [.0024],
        surface,
      ),
    for (final y in rib)
      Shape.skin([
        for (final wide in const [-.005, .005])
          [
            for (final a in steps(0, 2 * pi, 25))
              spot(
                V3(
                  side * (_inside(.478, y, .592) - .008) + .021 * cos(a),
                  y + wide,
                  .584 + .03 * (y + 1) + .024 * sin(a),
                ),
              ),
          ],
      ], surface: _bare),
  ];
}

Shape _roomWith(Surface high, {required double from}) => Shape.group([
  boxOf(const V3(-.5, -1.7, -.02), const V3(.5, -.3, .03), _floor),
  _sheet([
    for (final z in [
      ...steps(topAt(ahead + .338) - .004, .61, 14),
      ...steps(.58, .03, 5),
    ])
      [
        for (final x in steps(-1, 1, 9))
          V3(x * (wideAt(ahead + .338, z) - .003), -.338, z),
      ],
  ], dark),
  for (final side in const [-1, 1]) ...[
    _rail(
      _sill(side),
      .046,
      .026,
      _frame,
      corner: .009,
      facing: V3(side * .5, 0, .87),
    ),
    ..._screws(
      [
        for (var i = 4; i < 44; i += 6)
          (
            _sill(side)[i] + V3(side * .5, 0, .87).unit * .0128,
            V3(side * .5, 0, .87),
          ),
      ],
      .0042,
      3 + side,
    ),
    for (final (i, size) in const [(4, .017), (10, .013), (16, .008)])
      _worn(
        _sill(side)[i] +
            V3(side * .5, 0, .87).unit * .0132 +
            V3(0, .004 * side - .002, 0),
        V3(side * .5, 0, .87),
        size,
        i + side,
      ),
    ..._wall(side, high, from),
  ],
  for (final x in const [-.30, -.10]) ...[
    tubeOf(
      [V3(x - .045, -.33, .16), V3(x + .045, -.33, .16)],
      const [.010],
      _bare,
    ),
    tubeOf([V3(x, -.30, .02), V3(x, -.33, .16)], const [.008], _frame),
  ],
]);

/// The walls and the floor around the pilot.
final room = Solid(
  "cabin",
  plane,
  (read) => read(moment).isDay ? _byDay : _byNight,
  space: around,
);

/// By day the wing shows beside the leather.
final _byDay = _roomWith(_lining, from: -.39);
final _byNight = _roomWith(_shade, from: -.30);

final _throttle = Shape.group([
  boxOf(
    const V3(-.475, -.76, .44),
    const V3(-.428, -.50, .50),
    _panel,
    edge: .005,
  ),
  for (final (y, surface, reach) in const [
    (-.60, _knob, .017),
    (-.66, _red, .012),
  ]) ...[
    tubeOf(
      [V3(-.452, y, .49), V3(-.450, y + .010, .555), V3(-.442, y + .016, .592)],
      const [.0052, .0044, .0042],
      _bare,
    ),
    turnedAt(V3(-.440, y + .018, .604), V3.up, [
      for (final a in steps(0, pi, 17)) (reach * sin(a), -reach * cos(a)),
    ], surface),
  ],
]);

/// What the left hand reaches for.
final throttle = Solid("throttle", plane, (read) => _throttle, space: around);

/// A box on the panel that comes [from] so far ahead of its front to [to],
/// with rounded edges towards the pilot.
Shape _onPanel(
  (double, double) x,
  (double, double) z,
  double from,
  double to,
  Surface surface, {
  double edge = 0,
}) =>
    Shape.box(
      (x.$2 - x.$1) * 1000,
      (z.$2 - z.$1) * 1000,
      (to - from) * 1000,
      corner: edge * 1000,
      edge: edge * 1000,
      surface: surface,
    ).at(
      Spot(
        (x.$1 + x.$2) * 500,
        (.405 + from) * 1000,
        z: (z.$1 + z.$2) * 500,
        tilt: 90,
      ),
    );

/// The ring around a dial.
List<Shape> _ring(double x, double z) {
  final reach = reachAt(x);
  final centre = faceAt(x, z);
  return [
    turnedAt(
      centre,
      panelOut,
      [
        (reach * 1.20, -.02),
        (reach * 1.20, .004),
        (reach * 1.17, .0062),
        (reach * 1.12, .0070),
        (reach * 1.05, .0066),
        (reach * 1.005, .0040),
        (reach * .985, .0004),
        (reach * .985, -.001),
      ],
      _black,
      sides: 72,
    ),
    if (reach > .04)
      ..._screws(
        [
          for (final a in const [45, 135, 225, 315])
            (
              centre +
                  V3(cos(a * pi / 180), 0, sin(a * pi / 180)) * (reach * 1.36),
              panelOut,
            ),
        ],
        .0034,
        (x.abs() * 1000 + z * 10).toInt(),
        _blackened,
      ),
  ];
}

/// One radio, with the middle of its front at the height [z].
const _radiosAt = [.575, .515, .455];
const _knobsAt = [.092, .213];

List<Shape> _radio(double z, int seed) => [
  _onPanel(
    (.07, .235),
    (z - .0275, z + .0275),
    -.01,
    .012,
    _black,
    edge: .0022,
  ),
  _onPanel(
    (.1095, .1945),
    (z - .0115, z + .0155),
    .011,
    .0128,
    dark,
    edge: .0008,
  ),
  _onPanel(
    (.112, .192),
    (z - .009, z + .013),
    .0110,
    .0144,
    _glass,
    edge: .0024,
  ),
  for (var k = 0; k < 5; k++)
    _onPanel(
      (.116 + k * .0155, .1275 + k * .0155),
      (z - .0205, z - .0140),
      .011,
      .0165,
      _black,
      edge: .0010,
    ),
  for (final x in _knobsAt)
    _onPanel(
      (x - .0008, x + .0008),
      (z + .002, z + .0095),
      .0266,
      .0270,
      _white,
    ),
  ..._screws(
    [
      for (final x in const [.0765, .2285]) (V3(x, -.417, z + .021), _toPilot),
    ],
    .0022,
    seed,
    _blackened,
  ),
];

/// The ribs of a knob, 1 on one and -1 beside it.
double _grip(int corner) =>
    (sin(corner * 2 * pi / 96 * 12 + .13) * 2.4).clamp(-1.0, 1.0);

final _board = Shape.group([
  _sheet([
    for (final z in steps(.68, .26, 30))
      [
        for (final x in steps(-.5, .5, 60))
          if (wideAt(ahead - panelAt(x), z) - .006 case final widest)
            V3(
              (x * (1 - .06 * max((.40 - z) / .14, 0))).clamp(-widest, widest),
              panelAt(x),
              z,
            ),
      ],
  ], _panel),
  _rail(
    [for (final x in steps(-.5, .5, 50)) V3(x * .94, panelAt(x), .26)],
    .008,
    .006,
    _panel,
    corner: .0025,
    facing: _toPilot,
  ),
  for (final (x, z, _) in faces) ..._ring(x, z),
  for (final (i, z) in _radiosAt.indexed) ..._radio(z, i),
  _rail(
    [for (final x in steps(-.335, .335, 40)) V3(x, panelAt(x) - .0015, .365)],
    .034,
    .003,
    _black,
    corner: .001,
    facing: _toPilot,
  ),
  for (final (i, x) in steps(-.30, .30, 13).indexed)
    if ((panelAt(x) - .003, i % 4 == 0 ? -.008 : .008) case (
      final front,
      final lean,
    )) ...[
      turnedAt(
        V3(x, front, .365),
        _toPilot,
        const [
          (.0066, 0),
          (.0066, .0022),
          (.0052, .0024),
          (.0050, .0050),
          (.0030, .0052),
        ],
        _bare,
        sides: 6,
        crease: 20,
      ),
      tubeOf(
        [
          V3(x, front - .002, .365),
          V3(x, front - .013, .365 + lean),
          V3(x, front - .018, .365 + lean * 1.3),
          V3(x, front - .0196, .365 + lean * 1.42),
        ],
        const [.0016, .0026, .0029, .0012],
        i == 11 ? _red : _bare,
      ),
    ],
  for (final (x, surface) in const [
    (-.02, _knob),
    (.03, _red),
    (.08, _white),
  ]) ...[
    turnedAt(V3(x, panelAt(x), .310), _toPilot, const [
      (.012, 0),
      (.012, .004),
      (.009, .006),
      (.0085, .010),
    ], _bare),
    tubeOf(
      [V3(x, panelAt(x), .310), V3(x, panelAt(x) - .05, .310)],
      const [.0036],
      _bare,
    ),
    turnedAt(V3(x, panelAt(x), .310), _toPilot, const [
      (0, .046),
      (.010, .046),
      (.0155, .050),
      (.0160, .060),
      (.0130, .066),
      (0, .068),
    ], surface),
  ],
  ..._screws(
    [
      for (final x in const [-.42, .42])
        for (final z in const [.30, .48, .63])
          (V3(x, panelAt(x) - .0002, z), _toPilot),
    ],
    .0048,
    30,
    _blackened,
  ),
  for (final side in const [-1, 1])
    _worn(
      V3(side * .414, panelAt(.42) - .0002, .634),
      _toPilot,
      .030,
      5 + side,
    ),
]);

/// The panel with everything on it but the faces of the dials.
final board = Solid("panel", plane, (read) => _board, space: around);

/// The knobs of the radios. By day they are dark, for the hood keeps the sky
/// out of them, and the mirror of a whole cabin does not see that.
final knobs = Solid(
  "knobs",
  plane,
  (read) => read(moment).isDay ? _knobsByDay : _knobsByNight,
  space: around,
);

final _knobsByNight = _knobsOf(_grips, _caps);
final _knobsByDay = _knobsOf(_gripsInShade, _capsInShade);

Shape _knobsOf(Surface grips, Surface caps) => Shape.group([
  for (final z in _radiosAt)
    for (final x in _knobsAt) ...[
      Shape.skin(
        [
          for (final (radius, high) in const [
            (12.8, 0.0),
            (12.8, 2.0),
            (11.2, 2.2),
            (10.4, 12.5),
          ])
            [
              for (var i = 0; i < 96; i++)
                if (high > 2.1 && high < 14 ? 1 + .035 * _grip(i) : 1.0
                    case final wide)
                  (
                    radius * wide * cos(pi * i / 48),
                    radius * wide * sin(pi * i / 48),
                    high,
                  ),
            ],
        ],
        surface: grips,
        isAround: true,
        crease: 60,
      ).at(Spot(x * 1000, 417, z: z * 1000, tilt: 90)),
      turnedAt(V3(x, -.417, z), _toPilot, const [
        (.0104, .0122),
        (.0092, .0145),
        (0, .0148),
      ], caps),
    ],
]);

/// The padded roof over the panel.
final _coaming = () {
  final across = steps(-1, 1, 121);
  const profile = [
    (-.335, .7215),
    (-.365, .7225),
    (-.40, .7205),
    (-.45, .714),
    (-.50, .708),
    (-.522, .702),
    (-.534, .690),
    (-.536, .676),
    (-.528, .664),
    (-.514, .658),
    (-.50, .660),
    (-.46, .664),
  ];
  var way = 0.0;
  final along = [
    for (final (i, (y, z)) in profile.indexed)
      if (i == 0
              ? 0.0
              : sqrt(
                  pow(y - profile[i - 1].$1, 2) + pow(z - profile[i - 1].$2, 2),
                )
          case final step)
        way += step,
  ];
  final ys = Ruler([for (final (i, at) in along.indexed) (at, profile[i].$1)]);
  final zs = Ruler([for (final (i, at) in along.indexed) (at, profile[i].$2)]);
  final skin = [
    for (final at in ringAt(opens, 400))
      if (at.z > .06) (at.x, at.z),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  final random = Random(3);
  double normal() =>
      sqrt(-2 * log(1 - random.nextDouble())) *
      cos(2 * pi * random.nextDouble());
  final waves = [
    for (var i = 0; i < 9; i++) (6 + 5 * normal(), 30 * normal(), 3 * normal()),
  ];
  List<V3> row(double at) {
    final a = ys.at(at);
    final b = zs.at(at);
    final half = between(-a, const [
      (.335, .36),
      (.37, .37),
      (.45, .44),
      (.54, .53),
    ]);
    final near = between(-a, const [(.37, 1), (.45, 0)]);
    final roll = exp(-pow((at - .209) / .03, 2));
    return [
      for (final x in across)
        if ((1 - near) *
                .00055 *
                waves
                    .map((it) => sin(x * it.$1 + at * it.$2 + it.$3))
                    .reduce((a, b) => a + b)
            case final soft)
          if ((
                a + .05 * x * x * (1 - near) - soft * roll * 2,
                b -
                    near * (topAt(opens) - between(x * half, skin)) -
                    (1 - near) * .10 * pow(x.abs(), 3.2) +
                    soft,
              )
              case (final y, final z))
            V3(_under(x * half, y, z), y, z),
    ];
  }

  return Shape.group([
    _sheet([for (final at in steps(0, way, 60)) row(at)], _leather, crease: 80),
    tubeOf(
      [
        for (final (i, at) in row(.172).indexed)
          if (i % 3 == 0) at + const V3(0, 0, .0004),
      ],
      const [.0016],
      _leather,
    ),
  ]);
}();

/// What keeps the light of the lamps off the window, as long as they burn.
final hood = Solid(
  "hood",
  plane,
  (read) => _hood,
  follows: since(0, plane, until: 42),
  space: around,
);

final _hood = _rail(
  [
    for (final t in steps(.03, .97, 25))
      canopyAt(opens, t) - const V3(0, 0, .004),
  ],
  .045,
  .016,
  dark,
  corner: .004,
  facing: V3.up,
);

/// The dark leather over the panel, which keeps its light off the window.
final coaming = Solid("coaming", plane, (read) => _coaming, space: around);

final _posts = () {
  V3 inwards(V3 at) => (_pilot - at).unit;
  List<V3> lifted(List<V3> line, double high) => [
    for (final at in line) at + inwards(at) * high,
  ];
  final hoop = [for (final t in steps(0, 1, 60)) canopyAt(3.80, t)];
  final arch = [for (final t in steps(0, 1, 120)) canopyAt(3.10, t)];
  return Shape.group([
    _rail(
      hoop,
      .075,
      .035,
      _frame,
      corner: .006,
      towards: V3(0, hoop.first.y, .8),
    ),
    for (final t in const [.255, .745])
      if ([for (final s in steps(2.53, 3.14, 70)) canopyAt(s, t)]
          case final post) ...[
        _rail(post, .046, .022, _frame, corner: .004, towards: _pilot),
        _rail(
          lifted(post, .012),
          .058,
          .006,
          _gasket,
          corner: .0026,
          towards: _pilot,
        ),
        _rail(
          lifted(post, .0185),
          .036,
          .0050,
          _frame,
          corner: .0018,
          towards: _pilot,
        ),
        ..._screws(
          [
            for (var i = 5; i < 68; i += 8)
              (post[i] + inwards(post[i]) * .0212, inwards(post[i])),
          ],
          .0050,
          (t * 100).toInt(),
        ),
      ],
    _rail(arch, .052, .024, _frame, corner: .005, towards: _pilot),
    _rail(
      lifted(arch, .014),
      .038,
      .006,
      _frame,
      corner: .002,
      towards: _pilot,
    ),
    ..._screws(
      [
        for (var i = 6; i < 116; i += 9)
          (arch[i] + inwards(arch[i]) * .0172, inwards(arch[i])),
      ],
      .0046,
      9,
    ),
    _sheet([
      for (final s in steps(3.10, 3.80, 10))
        [for (final t in steps(.40, .60, 10)) canopyAt(s, t)],
    ], _frame),
  ]);
}();

/// The frame that holds the glass.
final posts = Solid("posts", plane, (read) => _posts, space: around);

final _finder = () {
  final foot = finder - finderOut * .03;
  const mount = V3(.150, -.469, .7095);
  return Shape.group([
    tubeOf(
      [
        foot,
        foot + const V3(0, .006, -.014),
        foot + const V3(0, .012, -.03),
        const V3(.150, -.466, .72),
        const V3(.150, -.473, .705),
      ],
      const [.016, .0145, .0135, .0145, .017],
      _black,
    ),
    turnedAt(
      mount,
      V3.up,
      const [(.025, -.006), (.025, .001), (.0238, .002), (0, .0022)],
      _rubber,
      sides: 48,
    ),
    turnedAt(
      finder,
      finderOut,
      const [
        (0, -.055),
        (.030, -.055),
        (.035, -.0535),
        (.040, -.050),
        (.050, -.036),
        (.0565, -.020),
        (.0585, -.012),
        (.0600, .002),
        (.0602, .0068),
        (.0596, .0092),
        (.0584, .0104),
        (.0570, .0107),
        (.0548, .0104),
        (.0532, .0094),
        (.0520, .007),
        (.0508, .001),
        (.0506, -.0092),
        (.0500, -.0094),
      ],
      _black,
      sides: 96,
    ),
    if (spot(finder) case (final x, final y, final z))
      Shape.skin(
        [
          for (final (radius, high) in const [
            (52.2, 7.4),
            (51.6, 6.6),
            (51.2, 2.0),
            (50.8, -2.6),
          ])
            [
              for (var i = 0; i < 720; i++)
                if (radius - (high > 7 ? 0 : .2 * (1 + cos(pi * i / 3)))
                    case final wide)
                  (wide * cos(pi * i / 360), wide * sin(pi * i / 360), high),
            ],
        ],
        surface: _knob,
        isAround: true,
      ).at(Spot.facing(x, y, z, out: spot(finderOut))),
    ..._screws(
      [
        for (final a in const [45, 135, 225, 315])
          (
            finder +
                (const V3(1, 0, 0) * cos(a * pi / 180) +
                        finderUp * sin(a * pi / 180)) *
                    .0562 +
                finderOut * .0103,
            finderOut,
          ),
      ],
      .0027,
      5,
    ),
  ]);
}();

/// The glass over the direction finder, which mirrors a little.
final finderGlass = Solid(
  "finder glass",
  () {
    final (x, y, z) = spot(finder + finderOut * .0068);
    return Spot.facing(plane.x + x, plane.y + y, z, out: spot(finderOut));
  }(),
  (read) => _finderPane(.05 + _blurs * min(3 * read(moment).closeUp, 1)),
  space: around,
);

/// How much softer the cabin shows in the glass once the eye is so close that
/// it looks through it.
const _blurs = .12;

Shape _finderPane(double rough) => Shape.outline(
  Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: 51.6)),
  .3,
  surface: Surface(
    const Color.from(alpha: .047, red: .83, green: .89, blue: 1),
    rough: rough,
    metal: 1,
  ),
);

/// The housing of the direction finder, on its own little mount.
final finderPod = Solid("finder pod", plane, (read) => _finder, space: around);

/// How wide the needle is at [y], where its arms grow out of the foot of its
/// hub as one casting.
double _castAt(double y) {
  final foot = sqrt(6 * log(1 + exp((8 * 8 - y * y) / 6)));
  final arm = 1.65 + 3.3 * exp(-pow(max(y.abs() - 4.6, 0) / 3.9, 2));
  return pow(pow(foot, 3) + pow(arm, 3), 1 / 3).toDouble();
}

/// How wide the arrow is on either side, from its tip to its tail.
final _half = [
  (0.0, 44.5),
  (5.2, 31.5),
  (2.1, 32.0),
  for (var y = 15.0; y >= -15; y -= .25) (_castAt(y), y),
  (2.1, -26.0),
  (4.2, -30.0),
  (4.2, -38.5),
  (0.0, -36.0),
];

/// [_half] in steps so small that light runs evenly over the slopes.
final _rows = [
  for (var i = 0; i + 1 < _half.length; i++)
    if ((_half[i], _half[i + 1]) case ((final x, final y), (final u, final v)))
      for (final t in steps(
        0,
        1,
        ((v - y).abs() / .5).ceil() + 1,
      ).take(((v - y).abs() / .5).ceil()))
        (x + (u - x) * t, y + (v - y) * t),
  _half.last,
];

final _arrow = Path()
  ..addPolygon([
    for (final (x, y) in _half) Offset(x, -y),
    for (final (x, y) in _half.reversed.skip(1)) Offset(-x, -y),
  ], true);

/// How far the needle falls from its ridge to its edge at [y], where it is [x]
/// wide. The point falls less where it is narrower, which keeps both of its
/// faces flat, so that they catch the light as one.
double _falls(double x, double y) => y > 32 ? 2.5 * x / 5.2 : 2.5;

/// How high the needle is at [x], [y] where its ridge falls [falls] to there.
/// Around the hub the metal runs up to it in a hollow curve, and below it lies
/// out of the way of the shaft.
double _castHigh(double x, double y, double falls) {
  final away = sqrt(x * x + y * y);
  final hollow = 2.1 * exp(-max(away - 7.2, 0) / .5) * falls / 2.5;
  return 2.8 - falls + hollow - 2 * max(6 - away, 0);
}

final _needle = Shape.group([
  for (final left in const [-1.0, 0.0])
    Shape.skin(
      [
        for (final side in steps(left, left + 1, 25))
          [
            for (final (x, y) in _rows)
              (
                side * x,
                -max(y, -36 - 2.5 * side.abs()),
                _castHigh(side * x, y, _falls(x, y) * side.abs()),
              ),
          ],
      ],
      surface: _brass,
      crease: 32,
    ),
  Shape.turned(
    const [(5.0, -4), (7.1, .2), ..._hub, (3.65, -3.5)],
    surface: _brass,
    sides: 192,
    crease: 20,
  ),
  _lacquer(from: 4.05, to: 7.02, wide: .62, seed: 3, high: _onHub),
]);

/// The upper side of the hub, from its edge to its bore.
const _hub = [
  (7.25, .9),
  (7.25, 2.6),
  (7.19, 2.8),
  (7.02, 2.98),
  (6.8, 3.08),
  (5.85, 3.3),
  (5.72, 3.24),
  (5.62, 3.1),
  (5.5, 3.1),
  (5.42, 3.26),
  (5.3, 3.36),
  (4.3, 3.5),
  (4.08, 3.46),
  (3.9, 3.32),
  (3.7, 3.05),
  (3.65, 2.8),
];

/// How high the hub is at [radius] from its middle.
double _onHub(double radius) {
  for (var i = 1; i < _hub.length; i++) {
    final ((outer, low), (inner, high)) = (_hub[i - 1], _hub[i]);
    if (radius > outer || radius < inner || outer == inner) continue;
    return low + (high - low) * (outer - radius) / (outer - inner);
  }
  return _hub.last.$2;
}

/// A stroke of red lacquer across what is screwed together: it breaks where
/// something has turned. A brush laid it on, so that its edge is uneven, and it
/// runs [from] one radius [to] the other over what is [high] there.
Shape _lacquer({
  required double from,
  required double to,
  required double wide,
  required int seed,
  required double Function(double radius) high,
}) {
  double half(double along, double side) =>
      wide *
      pow(1 - pow(along.abs(), 5), 1 / 3) *
      (1 +
          .07 * sin(along * 3.1 + seed * side) +
          .045 * sin(along * 8 + seed * 2.3 * side) +
          .02 * sin(along * 19 + seed * 3.7 * side));
  double end(double across) =>
      1 -
      .04 * (1 + sin(across * 2.6 + seed)) -
      .03 * (1 + sin(across * 7.3 + seed * 1.7));
  return Shape.skin(
    [
      for (final side in steps(-1, 1, 25))
        [
          for (final along in steps(-1, 1, 121))
            if ((
                  half(along, side.sign) * side,
                  (from + to) / 2 -
                      (to - from) /
                          2 *
                          along *
                          end(half(along, side.sign) * side / wide),
                )
                case (final x, final y))
              (
                x,
                -y,
                high(sqrt(x * x + y * y).clamp(from, to)) +
                    .08 *
                        sqrt(1 - pow(side.abs(), 6)) *
                        sqrt(1 - pow(along, 14)) -
                    .01,
              ),
        ],
    ],
    surface: const Surface(
      Color(0xffdc2410),
      rough: .13,
      grain: Grain(size: .5, depth: .02, patches: 1.1, uneven: .12),
    ),
    crease: 70,
  );
}

/// The end of the shaft that the needle sits on: steel off a lathe, with a slot
/// for a screwdriver.
final _shaftEnd = Shape.group([
  for (final side in const [0.0, 180.0])
    Shape.skin(
      [
        for (final radius in _turning)
          [for (final along in steps(-1, 1, 91)) _onSlot(radius, along)],
      ],
      surface: _steel,
      crease: 32,
    ).at(Spot(0, 0, turn: side)),
  Shape.turned(
    const [(3.38, -3), (3.38, 2.3), (0, 2.3)],
    surface: _slotted,
    sides: 128,
  ),
  _lacquer(from: .78, to: 3.12, wide: .56, seed: 5, high: _underPaint),
]);

/// How wide the slot is to either side of its middle.
const _slot = .5;

/// The radii of the end of the shaft, from its side over its bevel to the slot,
/// close enough for the rings that the chisel left.
final _turning = [
  3.4001,
  3.4,
  3.39,
  for (var radius = 3.38; radius > _slot + .09; radius -= .035) radius,
  _slot + .09,
  _slot,
];

/// How high the end of the shaft is at [radius] from its middle.
double _onShaft(double radius, {bool hasRings = true}) {
  final bevel = max(radius - 3.12, 0) * 1.1;
  final ring =
      .0045 * sin(radius * 2 * pi / .21) + .003 * sin(radius * 2 * pi / .137);
  return 4.16 -
      .012 * radius * radius -
      bevel +
      (bevel > 0 || !hasRings ? 0 : ring);
}

/// The same below the lacquer, which fills the rings.
double _underPaint(double radius) => _onShaft(radius, hasRings: false);

/// A point of the half of the shaft beside its slot, [along] the ring at
/// [radius] from one end at the slot to the other. The last steps go over the
/// edge of the slot and down into it.
(double, double, double) _onSlot(double radius, double along) {
  final inside = along.abs() > .93;
  final wall = along.abs() > .965;
  final edge = _slot + (inside ? 0 : .09);
  final from = asin(min(edge / radius, 1));
  final turn = pi / 2 + (pi / 2 - from) * (along / .93).clamp(-1, 1);
  final high = radius > 3.4
      ? -3.0
      : _onShaft(radius, hasRings: along.abs() < .9);
  return (
    radius * cos(turn),
    -max(radius * sin(turn), edge),
    wall ? min(high, 1.8) : high - (inside ? .09 : 0),
  );
}

/// The steel down in the slot, dark with oil.
const _slotted = Surface(Color(0xff3c3f42), rough: .42, metal: 1);

const _steel = Surface(
  Color(0xffc3c6c8),
  rough: .27,
  metal: 1,
  grain: Grain(size: .2, depth: .012, patches: 2.2, uneven: .10),
);

/// The shadow of the needle, painted, for it is finer than the shadows of a
/// whole cabin are.
class _NeedleShadow extends CustomPainter {
  const _NeedleShadow();

  static const across = 110.0;

  @override
  bool shouldRepaint(_NeedleShadow old) => false;

  @override
  void paint(Canvas canvas, Size size) => canvas
    ..translate(size.width / 2, size.height / 2)
    ..scale(size.width / across)
    ..drawPath(
      _arrow,
      Paint()
        ..color = const Color(0xd0060a12)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .7),
    );
}

/// The needle of the direction finder, which points at nothing until there is
/// a beacon.
final needle = Solid(
  "needle",
  () {
    final (x, y, z) = spot(finder + finderOut * .0002);
    return Spot.facing(plane.x + x, plane.y + y, z, out: spot(finderOut));
  }(),
  (read) => const Shape.group([]),
  space: around,
  parts: [
    Solid(
      "needle shadow",
      outOfSight,
      (read) => const Shape.sheet(
        _NeedleShadow.across,
        _NeedleShadow.across,
        surface: Surface(Color(0x00ffffff), rough: .9),
      ),
      follows: Signal.derived((signals) {
        final at = signals.read(moment);
        if (!at.isOnKnee) return outOfSight;
        return at.needleShade(at.daylight(signals.read));
      }, initialValue: outOfSight),
      page: (context) => const CustomPaint(painter: _NeedleShadow()),
    ),
    Solid(
      "pointer",
      const Spot(0, 0),
      (read) => _needle,
      follows: Signal.derived((signals) {
        final at = signals.read(moment);
        final (tilt, roll) = at.rocks;
        return Spot(0, 0, turn: at.needleTurn, tilt: tilt, roll: roll);
      }, initialValue: const Spot(0, 0, turn: 128)),
    ),
    Solid(
      "shaft",
      const Spot(0, 0),
      (read) => _shaftEnd,
      follows: Signal.derived((signals) {
        final at = signals.read(moment);
        return Spot(0, 0, turn: at.needleTurn - at.dragged + at.shaft);
      }, initialValue: const Spot(0, 0, turn: 128)),
    ),
  ],
);

/// What the shirt and the chart throw back at the needle. From close by it is
/// the light that shows how the metal is made.
final thrownBack = Solid(
  "thrown back",
  plane,
  (read) => _thrownBack(read(moment).closeUp),
  follows: since(closesIn.start, plane),
  space: around,
);

Shape _thrownBack(double much) {
  const from = V3(-.16, -.05, .10);
  final (x, y, z) = spot(finder + from);
  return Shape.panel(
    90,
    60,
    color: const Color(0xffffe2b8),
    strength: 1.5 * much,
    reach: 420,
  ).at(Spot.facing(x, y, z, out: spot(-from.unit)));
}

/// The warmth of the little lamps.
const _warm = Color(0xffffd1a2);

Shape _lampsBurning(double much) => Shape.group([
  for (final (x, z, _) in faces)
    if (faceAt(x, z) + panelOut * .016 + V3.up * (reachAt(x) * 1.30)
        case final at)
      Shape.lamp(
        color: _warm,
        strength: .1153 * reachAt(x) / .043 * much,
        radius: 3,
        reach: 1600,
      ).at(switch (spot(at)) {
        (final x, final y, final z) => Spot(x, y, z: z),
      }),
  Shape.panel(
    720,
    20,
    color: _warm,
    strength: .8866 * much,
    reach: 900,
  ).at(Spot.facing(0, 500, 650, out: spot(const V3(0, .105, -.17)))),
]);

/// The lamp over each dial, and the light under the leather.
final lamps = Solid(
  "lamps",
  plane,
  (read) => _lampsBurning(read(panelLamps)),
  follows: since(0, plane, until: 42),
  space: around,
);
