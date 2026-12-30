import "dart:math";

import "package:flutter/widgets.dart";
import "package:presentor_3d/presentor_3d.dart";

import "curve.dart";
import "dials.dart";
import "hull.dart";
import "space.dart";
import "stage.dart";

const _frame = Surface(Color(0xff687270), rough: .40);
const _bare = Surface(Color(0xffa8a8a4), rough: .30, metal: 1);
const _screw = Surface(Color(0xff969692), rough: .28, metal: 1);
const _gasket = Surface(Color(0xff1a1b1c), rough: .62);
const _leather = Surface(Color(0xff222223), rough: .50);
const _panel = Surface(Color(0xff2e3234), rough: .50);
const _black = Surface(Color(0xff18191b), rough: .36);
const _knob = Surface(Color(0xff141416), rough: .34);
const _grips = Surface(Color(0xff9a7c58), rough: .34, metal: 1);
const _red = Surface(Color(0xff961a14), rough: .38);
const _white = Surface(Color(0xffe2e0d6), rough: .5);
const _glass = Surface(Color(0xff0a0c0e), rough: .08);
const _lining = Surface(Color(0xff5c6c4e), rough: .46);
const _tubes = Surface(Color(0xff687656), rough: .38);
const _floor = Surface(Color(0xff2e3030), rough: .55);
const _brass = Surface(Color(0xffceb076), rough: .35, metal: 1);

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
List<Shape> _screws(List<(V3 at, V3 out)> places, double size, int seed) {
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
            surface: _screw,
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

List<Shape> _wall(int side) {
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
      for (var z = .06; z < .64; z += .034)
        for (final aside in const [-.021, .021]) (y + aside, z),
    for (var y = -.38; y > -1.6; y -= .034)
      for (final up in const [-.019, .019]) (y, .33 + up),
  ];
  return [
    _sheet([
      for (final high in [...steps(1, 0, 12), ...steps(-.02, -.55, 14)])
        [
          for (final y in steps(-.30, -1.7, 70))
            if (.58 + high * (high > 0 ? canopyAt(ahead - y, 0).z - .58 : 1)
                case final z)
              V3(_wallAt(side, y, z) + side * .0008 * dented(y, z), y, z),
        ],
    ], _lining),
    for (final y in rib)
      _rail(
        [
          for (final z in steps(.03, .66, 24))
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
          V3(side * .478, y, .600 + .03 * (y + 1)),
      ],
      const [.0125],
      _tubes,
    ),
    tubeOf(
      [
        for (final y in steps(-.40, -1.02, 8))
          V3(side * .474, y, .598 - .52 * (-.40 - y) / .62),
      ],
      const [.0100],
      _tubes,
    ),
    for (final (i, surface) in const [dark, _white, _red].indexed)
      tubeOf(
        [
          for (final y in steps(-.36, -1.6, 41))
            V3(
              side * (.462 - .003 * i),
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
                  side * .472 + .021 * cos(a),
                  y + wide,
                  .584 + .03 * (y + 1) + .024 * sin(a),
                ),
              ),
          ],
      ], surface: _bare),
  ];
}

final _room = Shape.group([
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
    ..._wall(side),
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
final room = Solid("cabin", plane, (read) => _room, space: night);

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
final throttle = Solid("throttle", plane, (read) => _throttle, space: night);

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
      ),
  ];
}

/// One radio, with the middle of its front at the height [z].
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
  _onPanel((.112, .192), (z - .009, z + .013), .0118, .0134, _glass),
  for (var k = 0; k < 5; k++)
    _onPanel(
      (.116 + k * .0155, .1275 + k * .0155),
      (z - .0205, z - .0140),
      .011,
      .0165,
      _knob,
      edge: .0010,
    ),
  for (final x in const [.092, .213]) ...[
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
      surface: _grips,
      isAround: true,
      crease: 25,
    ).at(Spot(x * 1000, 417, z: z * 1000, tilt: 90)),
    turnedAt(V3(x, -.417, z), _toPilot, const [
      (.0104, .0122),
      (.0092, .0145),
      (0, .0148),
    ], _knob),
    _onPanel(
      (x - .0008, x + .0008),
      (z + .002, z + .0095),
      .0266,
      .0270,
      _white,
    ),
  ],
  ..._screws(
    [
      for (final x in const [.0765, .2285]) (V3(x, -.417, z + .021), _toPilot),
    ],
    .0022,
    seed,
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
          V3(x * (1 - .06 * max((.40 - z) / .14, 0)), panelAt(x), z),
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
  for (final (i, z) in const [.575, .515, .455].indexed) ..._radio(z, i),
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
  ),
]);

/// The panel with everything on it but the faces of the dials.
final board = Solid("panel", plane, (read) => _board, space: night);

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
          V3(
            x * half,
            a + .05 * x * x * (1 - near) - soft * roll * 2,
            b -
                near * (topAt(opens) - between(x * half, skin)) -
                (1 - near) * .10 * pow(x.abs(), 3.2) +
                soft,
          ),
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
    _rail(
      [
        for (final t in steps(.03, .97, 25))
          canopyAt(opens, t) - const V3(0, 0, .004),
      ],
      .045,
      .016,
      dark,
      corner: .004,
      facing: V3.up,
    ),
  ]);
}();

/// The dark leather over the panel, which keeps its light off the window.
final coaming = Solid("coaming", plane, (read) => _coaming, space: night);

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
      if ([for (final s in steps(2.50, 3.14, 70)) canopyAt(s, t)]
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
final posts = Solid("posts", plane, (read) => _posts, space: night);

final _finder = () {
  final foot = finder - finderOut * .03;
  const mount = V3(.150, -.445, .706);
  return Shape.group([
    tubeOf(
      [
        foot,
        foot + const V3(0, .006, -.014),
        foot + const V3(0, .012, -.03),
        const V3(.150, -.445, .72),
        const V3(.150, -.445, .705),
      ],
      const [.016, .0145, .0135, .0145, .017],
      _black,
    ),
    turnedAt(
      mount,
      V3.up,
      const [
        (.027, -.004),
        (.027, .003),
        (.0255, .005),
        (.022, .006),
        (.017, .008),
      ],
      _black,
      sides: 48,
    ),
    ..._screws(
      [
        for (final a in const [.6, 2.2, 3.8, 5.4])
          (mount + V3(.021 * cos(a), .021 * sin(a), .0055), V3.up),
      ],
      .0026,
      1,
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
        (.0504, -.003),
        (.0500, -.0032),
      ],
      _black,
      sides: 96,
    ),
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

/// The housing of the direction finder, on its own little mount.
final finderPod = Solid("finder pod", plane, (read) => _finder, space: night);

final _needle = () {
  const half = [
    (0.0, 44.5),
    (5.2, 31.5),
    (2.1, 32.0),
    (1.6, 10.0),
    (6.2, 4.0),
    (6.6, 0.0),
    (6.2, -4.0),
    (1.7, -10.0),
    (2.1, -26.0),
    (4.2, -30.0),
    (4.2, -38.5),
    (0.0, -36.0),
  ];
  return Shape.group([
    Shape.outline(
      Path()..addPolygon([
        for (final (x, y) in half) Offset(x, -y),
        for (final (x, y) in half.reversed.skip(1)) Offset(-x, -y),
      ], true),
      2.2,
      edge: .8,
      surface: _brass,
    ),
    Shape.turned(const [
      (5.0, -4),
      (7.2, .8),
      (7.3, 1.8),
      (7.0, 2.8),
      (6.0, 3.6),
      (4.6, 4.0),
      (3.4, 3.9),
      (0, 3.2),
    ], surface: _brass),
  ]);
}();

/// The needle of the direction finder, which points at nothing yet.
final needle = Solid(
  "needle",
  () {
    final (x, y, z) = spot(finder + finderOut * .0002);
    return Spot.facing(
      plane.x + x,
      plane.y + y,
      z,
      out: spot(finderOut),
    ).copyWith(roll: 0);
  }(),
  (read) => _pointing,
  space: night,
);

final _pointing = _needle.at(const Spot(0, 0, turn: 128));

/// The warmth of the little lamps.
const _warm = Color(0xffffd1a2);

final _lamps = Shape.group([
  for (final (x, z, _) in faces)
    if (faceAt(x, z) + panelOut * .016 + V3.up * (reachAt(x) * 1.30)
        case final at)
      Shape.lamp(
        color: _warm,
        strength: .1153 * reachAt(x) / .043,
        radius: 3,
        reach: 1600,
      ).at(switch (spot(at)) {
        (final x, final y, final z) => Spot(x, y, z: z),
      }),
  const Shape.panel(
    720,
    20,
    color: _warm,
    strength: .8866,
    reach: 900,
  ).at(Spot.facing(0, 500, 650, out: spot(const V3(0, .105, -.17)))),
]);

/// The lamp over each dial, and the light under the leather.
final lamps = Solid("lamps", plane, (read) => _lamps, space: night);
