import "dart:math";

import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart" hide steps;
import "package:presentor_3d/presentor_3d.dart";

import "curve.dart";
import "livery.dart";
import "space.dart";

const _faded = Grain(size: 40, depth: .015, patches: 420, uneven: .07);

/// The paint of the plane.
const cream = Surface(Color(0xffded4bc), rough: .38, grain: _faded);
const steel = Surface(Color(0xffa8aaac), rough: .34, metal: 1);
const dark = Surface(Color(0xff0e0e0f), rough: .7);
const _rubber = Surface(Color(0xff18191b), rough: .75);

/// The nose is this far ahead of the middle of the plane.
const ahead = 2.2;

/// Where the cabin opens and where it is shut again, from the nose.
const opens = 2.56;
const _shuts = 3.90;

final _top = Ruler(const [
  (0.05, .20),
  (.2, .31),
  (.97, .43),
  (1.77, .59),
  (2.54, .72),
  (3.0, .74),
  (3.8, .72),
  (4.74, .654),
  (5.1, .633),
  (7.0, .55),
  (7.62, .50),
]);
final _bottom = Ruler(const [
  (0.05, -.24),
  (.17, -.37),
  (.36, -.49),
  (.96, -.576),
  (1.48, -.576),
  (2.6, -.51),
  (3.68, -.33),
  (6.1, .05),
  (7.16, .225),
  (7.62, .44),
]);
final _half = Ruler(const [
  (0.05, .33),
  (.2, .44),
  (.6, .52),
  (1.5, .555),
  (3.0, .57),
  (3.8, .53),
  (4.7, .43),
  (6.1, .235),
  (7.16, .10),
  (7.62, .03),
]);
final _roundTop = Ruler(const [
  (0, 2.3),
  (1.0, 2.6),
  (2.5, 3.0),
  (3.8, 2.8),
  (4.8, 2.2),
  (7.6, 2.0),
]);
final _roundBottom = Ruler(const [
  (0, 2.4),
  (1.0, 3.2),
  (3.0, 3.4),
  (5.0, 2.6),
  (7.6, 2.0),
]);

final _canopyTop = Ruler(const [
  (2.54, .73),
  (2.8, .96),
  (3.05, 1.165),
  (3.2, 1.235),
  (3.34, 1.262),
  (3.65, 1.243),
  (3.86, 1.185),
  (4.28, .945),
  (4.74, .665),
]);
final _canopyBase = Ruler(const [
  (2.54, .70),
  (3.0, .72),
  (3.8, .62),
  (4.74, .63),
]);
final _canopyLow = Ruler(const [
  (2.54, .36),
  (2.8, .47),
  (3.05, .53),
  (3.4, .54),
  (3.8, .51),
  (4.3, .36),
  (4.74, .06),
]);
final _canopyHigh = Ruler(const [
  (2.54, .27),
  (2.8, .32),
  (3.05, .345),
  (3.4, .35),
  (3.8, .33),
  (4.3, .20),
  (4.74, .03),
]);

double topAt(double s) => _top.at(s);

double bottomAt(double s) => _bottom.at(s);

/// The skin of the hull [s] behind the nose, all around, in [count] steps.
List<V3> ringAt(double s, int count) {
  final top = _top.at(s);
  final bottom = _bottom.at(s);
  final middle = bottom + (top - bottom) * .46;
  return [
    for (var i = 0; i < count; i++)
      if (2 * pi * i / count case final a)
        if (2 / (sin(a) > 0 ? _roundTop : _roundBottom).at(s) case final n)
          V3(
            _half.at(s) * cos(a).root(n),
            ahead - s,
            middle +
                (sin(a) > 0 ? top - middle : middle - bottom) * sin(a).root(n),
          ),
  ];
}

/// The canopy [s] behind the nose: [t] runs from the left sill over the roof to
/// the right one.
V3 canopyAt(double s, double t) {
  final base = _canopyBase.at(s);
  final a = pi * (1 - t);
  final high = sin(a).abs().root(2 / 3.4);
  final low = _canopyLow.at(s);
  return V3(
    cos(a).root(2 / 3.4) * (low + (_canopyHigh.at(s) - low) * high),
    ahead - s,
    base + (_canopyTop.at(s) - base) * high,
  );
}

/// Half the width of the body [s] behind the nose at the height [z].
double wideAt(double s, double z) {
  final top = _top.at(s);
  final bottom = _bottom.at(s);
  final half = _half.at(s);
  final middle = bottom + (top - bottom) * .46;
  final n = _roundTop.at(s);
  final up = ((z - middle) / (top - middle)).clamp(0.0, 1.0);
  final skin = half * pow(1 - pow(up, n), 1 / n);
  // Ahead of the cabin the deck goes over the top of the sides.
  if (s < opens - .012 || s > 4.74) return skin;
  final sill = _canopyBase.at(max(s, 2.54));
  if (z > sill + 1e-6) return skin;
  final low = _canopyLow.at(max(s, 2.54));
  final way = ((z - middle) / (sill - middle)).clamp(0.0, 1.0);
  return max(skin, low + (half - low) * (1 - pow(way, 2.6)));
}

/// The skin beside the cabin, from one sill around the belly to the other.
List<V3> _sidesAt(double s) {
  final top = _top.at(s);
  final bottom = _bottom.at(s);
  final half = _half.at(s);
  final middle = bottom + (top - bottom) * .46;
  final rim = _rimAt(s);
  final n = 2 / _roundBottom.at(s);
  final up = steps(middle, rim, 10);
  return [
    for (final z in up.reversed) V3(wideAt(s, z), ahead - s, z),
    for (var i = 1; i < 26; i++)
      if (pi * i / 26 case final a)
        V3(
          half * cos(a).root(n),
          ahead - s,
          middle - (middle - bottom) * sin(a).root(n),
        ),
    for (final z in up) V3(-wideAt(s, z), ahead - s, z),
  ];
}

/// How high the sides go: to the canopy, and behind it to the back.
double _rimAt(double s) {
  if (s <= 4.4) return _canopyBase.at(max(s, 2.54));
  final own = _bottom.at(s) + (_top.at(s) - _bottom.at(s)) * .90;
  final share = ((s - 4.4) / .5).clamp(0.0, 1.0);
  return _canopyBase.at(min(s, 4.74)) * (1 - share) + own * share;
}

/// How high the back is [x] to the side.
double backAt(double s, double x) {
  final edge = _rimAt(s);
  final across = (x.abs() / wideAt(s, edge)).clamp(0.0, 1.0);
  return edge +
      (max(_top.at(s), edge + .02) - edge) * pow(sqrt(1 - across * across), .8);
}

/// The back between the sides, from right to left.
List<V3> _backRow(double s, {double wide = 1, double lift = 0}) {
  final half = wideAt(s, _rimAt(s));
  return [
    for (final a in steps(0, pi, 25))
      if (cos(a) * half * wide case final x)
        V3(x, ahead - s, backAt(s, x) + lift),
  ];
}

Shape skinOf(
  List<List<V3>> rows,
  Surface surface, {
  bool isAround = false,
  bool hasEnds = false,
  double crease = Shape.usualCrease,
  Print? print,
}) => Shape.skin(
  [
    for (final row in rows) [for (final at in row) spot(at)],
  ],
  surface: surface,
  isAround: isAround,
  hasEnds: hasEnds,
  crease: crease,
  print: print,
);

/// The side of the plane, on three drawings.
final frontSheet = Sheet.side(-.45, 3.95, -.62, .95);
final backSheet = Sheet.side(3.85, 7.75, -.62, .95);
final finSheet = Sheet.side(5.1, 7.7, .35, 2.2);

final _front = Shape.group([
  skinOf(
    [
      for (final s in [
        ...const [.05, .07, .10, .15, .22, .31, .42, .55],
        ...steps(.7, opens, 24),
      ])
        ringAt(s, 72),
    ],
    cream,
    isAround: true,
    print: frontSheet.print,
  ),
  skinOf(
    [for (final s in steps(opens - .012, _shuts, 40)) _sidesAt(s)],
    cream,
    print: frontSheet.print,
  ),
  for (final side in const [-1, 1])
    skinOf(
      [
        for (final (y, fat) in const [
          (.75, .05),
          (.68, .12),
          (.45, .17),
          (.1, .19),
          (-.4, .16),
          (-.9, .1),
          (-1.35, .03),
        ])
          [
            for (var i = 0; i < 24; i++)
              V3(
                side * (.50 + (.05 + fat * .75) * cos(pi * i / 12)),
                y,
                -.385 + fat * .72 * sin(pi * i / 12),
              ),
          ],
      ],
      cream,
      isAround: true,
      print: frontSheet.print,
    ),
]);

final _tailFrom = [
  ...steps(_shuts, 4.65, 9),
  ...steps(4.8, 7.45, 22),
  7.55,
  7.62,
];

final _rear = Shape.group([
  skinOf(
    [for (final s in _tailFrom) _sidesAt(s)],
    cream,
    print: backSheet.print,
  ),
  skinOf(
    [for (final s in _tailFrom) _backRow(s)],
    cream,
    print: backSheet.print,
  ),
]);

/// The section of a tail surface, half as many points as the wing has.
final _thin = _sectionOf(21, .09, 0);

/// Rings of the tail: where each stands, its front, its back and how thick.
Shape _fin() => skinOf(
  [
    for (final (z, lead, trail, fat) in const [
      (.52, 5.25, 7.55, .5),
      (.66, 5.72, 7.53, .72),
      (.80, 6.15, 7.52, .9),
      (.97, 6.37, 7.50, 1.0),
      (1.3, 6.45, 7.465, 1.0),
      (1.65, 6.535, 7.42, 1.0),
      (1.93, 6.60, 7.385, .95),
      (2.03, 6.64, 7.35, .7),
      (2.085, 6.72, 7.24, .3),
    ])
      [
        for (final (back, high) in _thin)
          if (trail - lead case final chord)
            V3(high * min(chord, 1.1) * fat, ahead - lead - back * chord, z),
      ],
  ],
  cream,
  isAround: true,
  hasEnds: true,
  print: finSheet.print,
);

Sheet tailSheet(int side) => Sheet.above(0, 1.75, 6.15, 7.65, side);

Shape _tailplane(int side) => skinOf(
  [
    for (final (x, lead, trail, fat) in const [
      (.03, 6.24, 7.55, 1.0),
      (.4, 6.29, 7.52, 1.0),
      (.8, 6.35, 7.47, 1.0),
      (1.2, 6.42, 7.41, 1.0),
      (1.5, 6.49, 7.36, .95),
      (1.64, 6.58, 7.31, .7),
      (1.70, 6.72, 7.22, .3),
    ])
      [
        for (final (back, high) in _thin)
          if (trail - lead case final chord)
            V3(
              side * x,
              ahead - lead - back * chord,
              .42 + high * chord * fat * .9,
            ),
      ],
  ],
  cream,
  isAround: true,
  hasEnds: true,
  print: tailSheet(side).print,
);

/// The legs, the wheels and what holds the tail off the ground.
final _gear = Shape.group([
  for (final side in const [-1.0, 1.0]) ...[
    skinOf(
      [
        for (final (x, z, wide) in const [
          (.40, -.50, .30),
          (.62, -.72, .24),
          (.88, -.98, .19),
          (1.10, -1.18, .15),
        ])
          [
            for (final (a, b) in const [
              (-.018, -.5),
              (.018, -.5),
              (.024, 0.0),
              (.018, .5),
              (-.018, .5),
              (-.024, 0.0),
            ])
              V3(side * (x + a), .69 + b * wide, z + a),
          ],
      ],
      cream,
      isAround: true,
      hasEnds: true,
    ),
    turnedAt(V3(side * 1.17, .70, -1.22), const V3(1, 0, 0), const [
      (.12, -.085),
      (.16, -.09),
      (.2, -.088),
      (.238, -.065),
      (.25, 0),
      (.238, .065),
      (.2, .088),
      (.16, .09),
      (.12, .085),
    ], _rubber),
    turnedAt(V3(side * 1.17, .70, -1.22), V3(side, 0, 0), const [
      (0, -.09),
      (.10, -.09),
      (.13, -.075),
      (.13, .075),
      (.10, .09),
      (.055, .075),
      (.045, .105),
      (0, .105),
    ], cream),
  ],
  tubeOf(
    const [V3(0, -4.9, .19), V3(0, -5.25, .17), V3(0, -5.45, .10)],
    const [.03, .024, .02],
    steel,
  ),
  turnedAt(const V3(0, -5.55, .02), const V3(1, 0, 0), const [
    (.03, -.03),
    (.07, -.035),
    (.095, 0),
    (.07, .035),
    (.03, .03),
  ], _rubber),
  for (final side in const [-.045, .045])
    tubeOf([V3(side, -5.45, .10), V3(side, -5.55, .02)], const [.012], steel),
]);

/// A round thing on [at] that stands out [way], [profile] in metres around it.
Shape turnedAt(
  V3 at,
  V3 way,
  List<(double radius, double z)> profile,
  Surface surface, {
  int sides = 32,
  double crease = Shape.usualCrease,
}) {
  final (x, y, z) = spot(at);
  return Shape.turned(
    [for (final (radius, high) in profile) (radius * 1000, high * 1000)],
    surface: surface,
    sides: sides,
    crease: crease,
  ).at(Spot.facing(x, y, z, out: spot(way)));
}

Shape tubeOf(List<V3> line, List<double> radii, Surface surface) => Shape.tube(
  [for (final at in line) spot(at)],
  radii: radii.length == 1
      ? List.filled(line.length, radii.single * 1000)
      : [for (final radius in radii) radius * 1000],
  surface: surface,
);

Shape boxOf(V3 low, V3 high, Surface surface, {double edge = 0}) => Shape.box(
  (high.x - low.x) * 1000,
  (high.y - low.y) * 1000,
  (high.z - low.z) * 1000,
  corner: edge * 1000,
  edge: edge * 1000,
  surface: surface,
).at(Spot((low.x + high.x) * 500, -(low.y + high.y) * 500, z: low.z * 1000));

Shape _cowl(Coat coat) => Shape.group([
  for (final x in const [-.2, .2]) ...[
    turnedAt(V3(x, ahead - .045, .08), const V3(0, 1, 0), const [
      (.125, 0),
      (.135, .022),
      (.1425, .026),
      (.15, .022),
      (.155, 0),
      (.155, -.05),
    ], coat.paint),
    turnedAt(V3(x, ahead - .045, .08), const V3(0, 1, 0), const [
      (.134, -.004),
      (0, -.002),
    ], dark),
  ],
  boxOf(
    const V3(-.17, ahead - .145, -.27),
    const V3(.17, ahead - .033, -.15),
    dark,
  ),
  turnedAt(
    const V3(0, ahead, 0),
    const V3(0, 1, 0),
    const [
      (.155, -.12),
      (.165, .0),
      (.15, .1),
      (.115, .2),
      (.07, .28),
      (.03, .33),
      (0, .345),
    ],
    coat.paint,
    sides: 48,
  ),
  tubeOf(
    const [
      V3(-.44, 1.35, -.42),
      V3(-.52, 1.28, -.5),
      V3(-.56, 1.1, -.55),
      V3(-.56, .92, -.57),
    ],
    const [.045],
    steel,
  ),
]);

/// The red light on top of the fin.
Shape _beacon(Coat coat) => turnedAt(
  const V3(0, ahead - 6.75, 2.12),
  V3.up,
  const [(0, -.05), (.05, -.05), (.055, 0), (.045, .05), (.02, .075), (0, .08)],
  coat.paint,
);

/// The section of a wing of [thick] with a bow of [camber]: how far back and
/// how high, from the back over the top to the front and below again.
List<(double, double)> _sectionOf(int count, double thick, double camber) {
  double half(double x) =>
      5 *
      thick *
      (.2969 * sqrt(x) -
          .126 * x -
          .3516 * x * x +
          .2843 * x * x * x -
          .1036 * x * x * x * x);
  double bow(double x) => x < .4
      ? camber / .16 * (.8 * x - x * x)
      : camber / .36 * (.2 + .8 * x - x * x);
  final along = [
    for (var i = 0; i < count; i++) (1 - cos(pi * i / (count - 1))) / 2,
  ];
  return [
    for (final x in along.reversed) (x, bow(x) + half(x)),
    for (final x in along.sublist(1, count - 1)) (x, bow(x) - half(x)),
  ];
}

final _section = _sectionOf(31, .125, .02);

const _wingRings = [
  (.35, 1.55, 3.18, -.40, 1.0),
  (.7, 1.55, 3.18, -.40, 1.0),
  (1.05, 1.55, 3.18, -.40, 1.0),
  (1.35, 1.55, 3.18, -.395, 1.0),
  (1.7, 1.55, 3.18, -.355, 1.0),
  (2.1, 1.55, 3.18, -.305, 1.0),
  (2.55, 1.55, 3.18, -.25, 1.0),
  (3.0, 1.55, 3.18, -.195, 1.0),
  (3.33, 1.55, 3.18, -.155, 1.0),
  (3.75, 1.57, 3.12, -.105, 1.0),
  (4.2, 1.59, 3.06, -.05, 1.0),
  (4.7, 1.615, 2.985, .012, .98),
  (5.2, 1.64, 2.91, .072, .96),
  (5.65, 1.66, 2.845, .127, .94),
  (5.92, 1.68, 2.80, .155, .86),
  (6.06, 1.73, 2.75, .165, .62),
  (6.14, 1.84, 2.66, .165, .3),
];

/// A wing lies on two drawings that meet at the rib where it starts to taper.
const _halves = [(0, 9), (8, 17)];

Sheet wingSheet(int side, int half) => switch (half) {
  0 => Sheet.above(.30, 3.40, 1.45, 3.30, side),
  _ => Sheet.above(3.26, 6.20, 1.45, 3.30, side),
};

Shape _wing(int side, int half) => skinOf(
  [
    for (final (x, lead, trail, z, fat) in _wingRings.sublist(
      _halves[half].$1,
      _halves[half].$2,
    ))
      [
        for (final (back, high) in _section)
          if (trail - lead case final chord)
            V3(side * x, ahead - lead - back * chord, z + high * chord * fat),
      ],
  ],
  cream,
  isAround: true,
  hasEnds: true,
  print: wingSheet(side, half).print,
);

Shape _struts(Coat coat) => Shape.group([
  for (final side in const [-1.0, 1.0])
    ...() {
      V3 at(double x, double y, double z) => V3(side * x, y, z);
      final a = at(.50, .56, .37);
      final b = at(3.12, .28, -.06);
      final way = b - a;
      return [
        Shape.skin(
          [
            for (final t in steps(0, 1, 9))
              if (a.towards(b, t) case final middle)
                [
                  for (var i = 0; i < 20; i++)
                    spot(
                      middle +
                          const V3(0, 1, 0) * (.062 * cos(pi * i / 10)) +
                          V3.up * (.062 * .45 * sin(pi * i / 10)),
                    ),
                ],
          ],
          surface: cream,
          isAround: true,
          hasEnds: true,
        ),
        for (final (centre, reach) in [
          (a, .13),
          (b + V3(side * .03, 0, -.02), .17),
        ])
          _fairing(centre, way.unit, reach, coat.paint),
        if (a.towards(b, .5) case final middle)
          tubeOf(
            [middle, V3(middle.x + side * .02, middle.y - .05, -.31)],
            const [.018],
            cream,
          ),
        tubeOf(
          [at(.95, -1.02, -.5), at(3.3, -1.06, -.28), at(5.3, -.86, -.03)],
          const [.019],
          steel,
        ),
        for (final x in steps(1.15, 5.1, 12))
          if ((
                between(x, const [(.95, -.5), (3.3, -.28), (5.3, -.03)]),
                between(x, const [(.95, -1.02), (3.3, -1.06), (5.3, -.86)]),
              )
              case (final z, final y)) ...[
            tubeOf(
              [at(x, y - .005, z), at(x, y - .05, z - .045)],
              const [.012],
              dark,
            ),
            if ((x * 10).toInt() % 3 == 0)
              tubeOf(
                [at(x, y + .02, z), at(x, y + .075, z + .042)],
                const [.01],
                steel,
              ),
          ],
      ];
    }(),
]);

/// The smooth cap where a strut meets the hull or the wing.
Shape _fairing(V3 centre, V3 way, double reach, Surface paint) {
  final side = way.cross(V3.up).unit;
  final up = side.cross(way);
  return Shape.skin(
    [
      for (final k in steps(-pi / 2, pi / 2, 13))
        [
          for (var i = 0; i < 28; i++)
            if (way * (reach * sin(k)) +
                    (side * cos(pi * i / 14) + up * sin(pi * i / 14)) *
                        (.105 * cos(k))
                case final from)
              spot(centre + V3(from.x, from.y * 1.25, from.z * .62)),
        ],
    ],
    surface: paint,
    isAround: true,
  );
}

/// All that is painted of a plane in [coat], from its nose to its tail: solids
/// that stand at [at], in [space] or as parts of another one. Their colours
/// are as light as [light] says.
List<Solid> paintedPlane(
  String name,
  Coat coat, {
  required Spot at,
  required Color Function(SignalReader read) light,
  Space? space,
}) {
  Solid part(
    String what,
    Shape shape, [
    Sheet? sheet,
    void Function(Paintwork, Coat)? paint,
  ]) => Solid(
    "$name $what",
    at,
    (read) => shape.tinted(light(read)),
    space: space,
    page: sheet?.page((work) => paint!(work, coat)),
  );

  return [
    part("hull", _front, frontSheet, paintSide),
    part("cowl", _cowl(coat)),
    part("back", _rear, backSheet, paintSide),
    part("fin", _fin(), finSheet, paintFin),
    part("beacon", _beacon(coat)),
    for (final (side, which) in const [(-1, "left"), (1, "right")]) ...[
      for (final half in const [0, 1])
        part(
          "$which wing $half",
          _wing(side, half),
          wingSheet(side, half),
          paintWing,
        ),
      part("$which tailplane", _tailplane(side), tailSheet(side), paintTail),
    ],
    part("struts", _struts(coat)),
    part("gear", _gear),
  ];
}
