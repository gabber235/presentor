import "dart:math";

import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart" hide steps;
import "package:presentor_3d/presentor_3d.dart";

import "curve.dart";
import "hull.dart";
import "space.dart";

/// The frame, the glass and who sits behind it, as seen from outside.

/// It only mirrors. As a painted surface the sun would light it, and all behind
/// it would lie in a haze.
const _pane = Surface(Color(0x18e4eef6), rough: .05, metal: 1);
const _leather = Surface(Color(0xff2a2929), rough: .55);
const _lining = Surface(Color(0xff5c6c4e), rough: .5);
const _shelfGreen = Surface(
  Color(0xff62785a),
  rough: .45,
  grain: Grain(size: 5, depth: .10, patches: 150, uneven: .16),
);
const _shirt = Surface(
  Color(0xffc4beaa),
  rough: .95,
  grain: Grain(size: 4, depth: .10, patches: 60, uneven: .12),
);
const _trousers = Surface(
  Color(0xff68624c),
  rough: .95,
  grain: Grain(size: 4, depth: .10, patches: 60, uneven: .12),
);
const _belt = Surface(Color(0xff3a3c34), rough: .85);
const _skin = Surface(Color(0xffc48e6c), rough: .65);
const _hair = Surface(Color(0xff34261c), rough: .6);
const _paper = Surface(Color(0xffb0cdd0), rough: .9);
const _phones = Surface(Color(0xff2e3032), rough: .42);

/// A bar on the skin of the canopy, [lift] out from it.
Shape _beam(List<V3> line, double wide, double thick, {double lift = 0}) {
  final out = [for (final at in line) (at - V3(0, at.y * .8 - .2, .72)).unit];
  return Shape.rail(
    [for (final (i, at) in line.indexed) spot(at + out[i] * lift)],
    width: wide * 1000,
    thickness: thick * 1000,
    corner: thick * 300,
    surface: cream,
    towards: spot(V3(0, line[line.length ~/ 2].y, .72)),
  );
}

List<V3> _hoop(double s) => [for (final t in steps(0, 1, 60)) canopyAt(s, t)];

/// The frame around the glass, painted like the rest outside.
final _frame = Shape.group([
  _beam(_hoop(3.10), .055, .022, lift: .008),
  _beam(_hoop(3.80), .078, .022, lift: .010),
  for (final t in const [.255, .745])
    _beam(
      [for (final s in steps(2.56, 3.10, 24)) canopyAt(s, t)],
      .048,
      .018,
      lift: .009,
    ),
  for (final t in const [0.0, 1.0])
    _beam(
      [
        for (final s in steps(2.49, 4.74, 50))
          canopyAt(s, t) + V3(0, 0, .022 * ((s - 4.0) / .6).clamp(0.0, 1.0)),
      ],
      .050,
      .036,
      lift: .004,
    ),
  for (final t in const [.33, .67])
    _beam([for (final s in steps(3.80, 4.73, 30)) canopyAt(s, t)], .035, .026),
  tubeOf(
    const [
      V3(0, ahead - 4.62, .672),
      V3(0, ahead - 4.72, .664),
      V3(0, ahead - 4.84, .640),
    ],
    const [.050, .062, .020],
    cream,
  ),
  skinOf([
    for (final s in steps(3.10, 3.80, 12))
      [
        for (final t in steps(.355, .645, 16))
          canopyAt(s, t) + const V3(0, 0, .012),
      ],
  ], cream),
]);

Shape _glazed(double from, double to, double a, double b) => skinOf([
  for (final s in steps(from, to, 14))
    [
      for (final t in steps(a, b, b - a == 1 ? 41 : 17))
        if (canopyAt(s, t) case final at) V3(at.x * .99, at.y, at.z - .004),
    ],
], _pane);

final _glass = Shape.group([
  _glazed(2.57, 3.10, 0, 1),
  _glazed(3.10, 3.80, 0, .37),
  _glazed(3.10, 3.80, .63, 1),
  _glazed(3.80, 4.64, 0, 1),
]);

/// The shelf behind the seat, up to where the glass ends.
final _shelf = skinOf([
  for (final s in steps(3.84, 4.66, 14))
    [
      for (final a in steps(0, pi, 21))
        if (cos(a) * canopyAt(s, 0).x.abs() * 1.01 case final x)
          V3(x, ahead - s, .015 + backAt(s, x)),
    ],
], _shelfGreen);

/// Straight lines rounded into one that swings through [points].
List<V3> _through(List<V3> points, int count) {
  final along = [for (var i = 0; i < points.length; i++) i.toDouble()];
  Ruler ruler(double Function(V3 at) of) =>
      Ruler([for (final (i, at) in points.indexed) (along[i], of(at))]);
  final (x, y, z) = (
    ruler((it) => it.x),
    ruler((it) => it.y),
    ruler((it) => it.z),
  );
  return [
    for (final t in steps(0, points.length - 1, count))
      V3(x.at(t), y.at(t), z.at(t)),
  ];
}

/// An arm or a leg through [path]: cloth that bunches up at the middle bend
/// and hangs a little below what is in it.
Shape limb(
  List<V3> path,
  List<double> radii,
  Surface surface, {
  int seed = 1,
  double folds = 1,
  int count = 36,
  int around = 28,
}) {
  final random = Random(seed);
  double normal() =>
      sqrt(-2 * log(1 - random.nextDouble())) *
      cos(2 * pi * random.nextDouble());
  final line = _through(path, count);
  final size = Ruler([
    for (final (i, radius) in radii.indexed) (i / (radii.length - 1), radius),
  ]);
  final bend = (line[count ~/ 2] - (line.first + line.last) * .5).unit;
  final creases = [
    for (var i = 0; i < (26 * folds).round(); i++)
      if (random.nextDouble() < .62
              ? .46 + .13 * normal()
              : .08 + .89 * random.nextDouble()
          case final near)
        (
          near: near,
          at: (near - .46).abs() < .16
              ? pi * 1.5 + normal() * .9
              : random.nextDouble() * 2 * pi,
          lean: normal() * .035,
          wide: .026 + .022 * random.nextDouble(),
          high: .05 + .08 * random.nextDouble(),
          reach: .6 + .7 * random.nextDouble(),
        ),
  ];
  return skinOf(
    [
      for (final (i, middle) in line.indexed)
        if ((line[min(i + 1, count - 1)] - line[max(i - 1, 0)]).unit
            case final way)
          if (way.cross(bend).unit case final side)
            if (side.cross(way) case final own)
              if (size.at(i / (count - 1)) case final radius)
                [
                  for (var k = 0; k < around; k++)
                    if (2 * pi * k / around case final turn)
                      if (radius *
                              (1 +
                                  creases
                                      .map((it) {
                                        final off =
                                            (turn - it.at + pi) % (2 * pi) - pi;
                                        final from =
                                            (i / (count - 1) -
                                                it.near -
                                                it.lean * off) /
                                            it.wide;
                                        return it.high *
                                            exp(-pow(from.abs(), 1.3)) *
                                            exp(-pow(off / it.reach, 2));
                                      })
                                      .fold(0.0, (a, b) => a + b))
                          case final reach)
                        if (side * (cos(turn) * reach) +
                                own * (sin(turn) * reach)
                            case final from)
                          middle +
                              from -
                              V3(0, 0, from.z < 0 ? .10 * radius : 0),
                ],
    ],
    surface,
    isAround: true,
    hasEnds: true,
    crease: 80,
  );
}

/// The body from the hips to the neck, in a shirt.
Shape _trunk() {
  const rows = [
    (-1.30, .36, .175, .13),
    (-1.31, .48, .165, .125),
    (-1.32, .60, .178, .122),
    (-1.33, .70, .203, .122),
    (-1.335, .775, .214, .113),
    (-1.335, .825, .196, .098),
    (-1.33, .862, .125, .078),
    (-1.325, .885, .070, .064),
  ];
  final random = Random(12);
  final creases = [
    for (var i = 0; i < 34; i++)
      (
        at: random.nextDouble() * 2 * pi,
        high: .38 + .46 * random.nextDouble(),
        lean: (random.nextDouble() - .5) * .2,
        wide: .013 + .011 * random.nextDouble(),
        much: .018 + .032 * random.nextDouble(),
        reach: .35 + .55 * random.nextDouble(),
      ),
  ];
  Ruler of(double Function((double, double, double, double) row) value) =>
      Ruler([for (final (i, row) in rows.indexed) (i.toDouble(), value(row))]);
  final (ys, zs, wide, deep) = (
    of((it) => it.$1),
    of((it) => it.$2),
    of((it) => it.$3),
    of((it) => it.$4),
  );
  return skinOf(
    [
      for (final t in steps(0, 7, 34))
        [
          for (var k = 0; k < 48; k++)
            if (2 * pi * k / 48 case final turn)
              if (1 +
                      creases
                          .map((it) {
                            final off = (turn - it.at + pi) % (2 * pi) - pi;
                            final from =
                                (zs.at(t) - it.high - it.lean * off) / it.wide;
                            return it.much *
                                exp(-pow(from.abs(), 1.3)) *
                                exp(-pow(off / it.reach, 2));
                          })
                          .fold(0.0, (a, b) => a + b)
                  case final fold)
                V3(
                  wide.at(t) * fold * cos(turn).root(.85),
                  ys.at(t) + deep.at(t) * fold * sin(turn).root(.85),
                  zs.at(t),
                ),
        ],
    ],
    _shirt,
    isAround: true,
    hasEnds: true,
    crease: 80,
  );
}

/// The head, turned to the other plane, without a face.
Shape _head() {
  const at = V3(0, -1.295, 1.015);
  const yaw = 58 * pi / 180;
  const nod = -9 * pi / 180;
  final look = V3(sin(yaw) * cos(nod), cos(yaw) * cos(nod), sin(nod));
  final right = look.cross(V3.up).unit;
  final up = right.cross(look);
  V3 placed(V3 own) => at + right * own.x + look * own.y + up * own.z;

  /// What is within [reach] degrees of [top] on a skull [grow] times as large.
  Shape shell(V3 top, double reach, double grow, Surface surface) {
    final side = top.cross(const V3(1, 0, 0)).unit;
    final other = top.cross(side);
    return skinOf(
      [
        for (final a in steps(.001, reach * pi / 180, 18))
          [
            for (var k = 0; k < 28; k++)
              if (2 * pi * k / 28 case final turn)
                if (top * cos(a) +
                        (side * cos(turn) + other * sin(turn)) * sin(a)
                    case final way)
                  if (V3(way.x * .075, way.y * .096, way.z * .112) * grow
                      case final own)
                    placed(
                      V3(
                        own.x *
                            (1 - .24 * pow((-own.z / .112).clamp(0.0, 1.0), 2)),
                        own.y,
                        own.z,
                      ),
                    ),
          ],
      ],
      surface,
      isAround: true,
      crease: 80,
    );
  }

  return Shape.group([
    shell(V3.up, 179, 1, _skin),
    limb(
      [const V3(0, -1.332, .86), const V3(0, -1.318, .92), at - V3.up * .05],
      const [.056, .054, .056],
      _skin,
      folds: 0,
      count: 9,
    ),
    shell(const V3(0, -.62, .78).unit, 88, 1.06, _hair),
    tubeOf(
      [
        for (final a in steps(-1.42, 1.42, 17))
          placed(V3(sin(a) * .094, -.012, cos(a) * .132)),
      ],
      const [.009],
      _phones,
    ),
    for (final side in const [-1.0, 1.0])
      turnedAt(placed(V3(side * .080, -.008, -.004)), right * side, const [
        (.030, -.012),
        (.038, -.010),
        (.040, .004),
        (.036, .018),
        (.024, .026),
        (0, .028),
      ], _phones),
    tubeOf(
      [
        for (final own in const [
          V3(-.094, .005, -.02),
          V3(-.086, .055, -.050),
          V3(-.060, .098, -.066),
          V3(-.028, .118, -.068),
        ])
          placed(own),
      ],
      const [.0035],
      _phones,
    ),
  ]);
}

Shape _pad(List<V3> line, double wide, double thick, V3 facing) => Shape.rail(
  [for (final at in _through(line, 9)) spot(at)],
  width: wide * 1000,
  thickness: thick * 1000,
  corner: thick * 420,
  surface: _leather,
  facing: spot(facing),
);

final _pilot = Shape.group([
  boxOf(const V3(-.23, -1.46, .03), const V3(.23, -.98, .27), dark),
  _pad(
    const [V3(0, -.98, .30), V3(0, -1.2, .315), V3(0, -1.45, .30)],
    .45,
    .10,
    V3.up,
  ),
  _pad(
    const [V3(0, -1.475, .30), V3(0, -1.50, .60), V3(0, -1.545, .93)],
    .44,
    .085,
    const V3(0, 1, .15),
  ),
  _pad(
    const [V3(0, -1.545, .97), V3(0, -1.555, 1.04), V3(0, -1.565, 1.11)],
    .24,
    .07,
    const V3(0, 1, .15),
  ),
  _trunk(),
  for (final side in const [-1.0, 1.0]) ...[
    limb(
      [
        V3(side * .100, -1.285, .392),
        V3(side * .118, -1.10, .400),
        V3(side * .146, -.86, .446),
        V3(side * .165, -.70, .482),
        V3(side * .168, -.60, .470),
        V3(side * .165, -.53, .39),
        V3(side * .155, -.47, .20),
        V3(side * .150, -.42, .05),
      ],
      const [.096, .094, .086, .078, .072, .066, .062, .060],
      _trousers,
      seed: 31 + side.toInt(),
      folds: .7,
    ),
    Shape.rail(
      [
        for (final at in _through([
          V3(side * .115, -1.186, .46),
          V3(side * .115, -1.196, .60),
          V3(side * .115, -1.205, .74),
          V3(side * .108, -1.232, .85),
          V3(side * .105, -1.330, .892),
          V3(side * .105, -1.440, .850),
          V3(side * .105, -1.478, .77),
        ], 30))
          spot(at),
      ],
      width: 46,
      thickness: 5,
      corner: 1.4,
      surface: _belt,
      towards: spot(const V3(0, -1.33, .62)),
    ),
  ],
  limb(
    const [
      V3(-.185, -1.335, .795),
      V3(-.262, -1.27, .69),
      V3(-.300, -1.12, .555),
      V3(-.215, -.93, .520),
      V3(-.085, -.765, .498),
    ],
    const [.068, .064, .058, .049, .036],
    _shirt,
    seed: 21,
    folds: 2.6,
  ),
  limb(
    const [
      V3(.185, -1.335, .795),
      V3(.268, -1.27, .69),
      V3(.312, -1.13, .570),
      V3(.290, -.98, .560),
      V3(.235, -.855, .590),
    ],
    const [.068, .064, .058, .049, .036],
    _shirt,
    seed: 22,
    folds: 2.6,
  ),
  for (final (hand, radii) in const [
    (
      [
        V3(-.085, -.765, .498),
        V3(-.045, -.715, .500),
        V3(-.012, -.690, .500),
        V3(.008, -.675, .492),
      ],
      [.030, .038, .036, .018],
    ),
    (
      [
        V3(.235, -.855, .590),
        V3(.222, -.815, .604),
        V3(.205, -.775, .610),
        V3(.195, -.740, .606),
      ],
      [.029, .038, .033, .014],
    ),
  ])
    limb(hand, radii, _skin, folds: 0, count: 12, around: 16),
  tubeOf(
    const [
      V3(-.005, -.675, .54),
      V3(-.005, -.675, .45),
      V3(0, -.66, .2),
      V3(0, -.65, .03),
    ],
    const [.017, .015, .010, .010],
    dark,
  ),
  skinOf([
    for (final along in steps(.22, -.22, 14))
      [
        for (final across in steps(-.15, .15, 12))
          V3(
            .180 + across,
            -.74 + along * .977,
            .577 +
                along * .215 -
                1.5 * max(across.abs() - .07, 0) * across.abs(),
          ),
      ],
  ], _paper),
  _head(),
]);

/// The walls and the floor that show through the glass of a plane that has
/// no cabin of its own.
final _tub = Shape.group([
  for (final side in const [-1.0, 1.0])
    skinOf([
      for (final z in steps(.69, .03, 6))
        [
          for (final y in steps(-.42, -1.70, 12))
            V3(side * (wideAt(ahead - y, z) - .03), y, z),
        ],
    ], _lining),
  boxOf(const V3(-.5, -1.70, 0), const V3(.5, -.35, .03), dark),
  boxOf(const V3(-.42, -.46, .26), const V3(.42, -.36, .69), _leather),
]);

/// What only shows from outside: the frame, the glass and the pilot, and the
/// walls too when there is [hasCabin] none.
List<Solid> seenFromOutside(
  String name, {
  required Spot at,
  required Color Function(SignalReader read) light,
  required bool hasCabin,
  Signal<Spot>? follows,
  Space? space,
}) => [
  for (final (what, shape) in [
    ("frame", _frame),
    ("pilot", Shape.group([_pilot, _shelf, if (!hasCabin) _tub])),
    ("glass", _glass),
  ])
    Solid(
      "$name $what",
      at,
      (read) => shape.tinted(light(read)),
      follows: follows,
      space: space,
    ),
];
