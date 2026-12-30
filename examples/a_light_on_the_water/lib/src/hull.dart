import "dart:math";

import "package:flutter/widgets.dart";
import "package:presentor_3d/presentor_3d.dart";

import "curve.dart";
import "space.dart";
import "stage.dart";

/// The paint of the plane, at half its light: at night what is outside keeps
/// back, so that the eye stays with the dials.
const cream = Surface(Color(0xffa29b89), rough: .38);
const accent = Surface(Color(0xff94361c), rough: .38);
const steel = Surface(Color(0xff969898), rough: .34, metal: 1);
const dark = Surface(Color(0xff0e0e0f), rough: .7);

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
]);
final _roundTop = Ruler(const [
  (0, 2.3),
  (1.0, 2.6),
  (2.5, 3.0),
  (3.8, 2.8),
  (4.8, 2.2),
]);
final _roundBottom = Ruler(const [
  (0, 2.4),
  (1.0, 3.2),
  (3.0, 3.4),
  (5.0, 2.6),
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
  if (s < 2.5 || s > 4.74) return skin;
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
  final rim = _canopyBase.at(max(s, 2.54));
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

/// The side of the hull lies flat on a page of three metres and a half.
const _sidePage = Size(3000, 1100);
const _sideScale = 1.5;
final _onSide = Print.from(
  Spot.facing(
    0,
    -(ahead - (_sideFrom + _sidePage.width * _sideScale / 2000)) * 1000,
    (_sideTop - _sidePage.height * _sideScale / 2000) * 1000,
    out: const (-1, 0, 0),
  ).copyWith(scale: _sideScale),
  _sidePage,
);
const _sideFrom = -.45;
const _sideTop = .92;

Shape _painted(List<List<V3>> rows, {bool isAround = true}) => Shape.skin(
  [
    for (final row in rows) [for (final at in row) spot(at)],
  ],
  surface: cream,
  isAround: isAround,
  print: _onSide,
);

final _hull = Shape.group([
  _painted([
    for (final s in [
      ...const [.05, .07, .10, .15, .22, .31, .42, .55],
      ...steps(.7, opens, 24),
    ])
      ringAt(s, 72),
  ]),
  _painted([
    for (final s in steps(opens - .012, _shuts, 40)) _sidesAt(s),
  ], isAround: false),
  for (final side in const [-1, 1])
    _painted([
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
    ]),
]);

/// The nose and the sides, in their paint.
final hull = Solid(
  "hull",
  plane,
  (read) => _hull,
  space: night,
  page: (context) => const CustomPaint(painter: _SidePaint()),
);

class _SidePaint extends CustomPainter {
  const _SidePaint();

  @override
  bool shouldRepaint(_SidePaint old) => false;

  static Path _band(Ruler upper, Ruler lower) {
    Offset at(Ruler ruler, double s) => Offset(s, -ruler.at(s));
    final along = steps(-.45, 5, 200);
    return Path()..addPolygon([
      for (final s in along) at(upper, s),
      for (final s in along.reversed) at(lower, s),
    ], true);
  }

  static final _waist = Ruler(const [
    (-.45, .10),
    (.6, .14),
    (2.2, .33),
    (3.0, .40),
    (3.8, .33),
    (5.6, .36),
  ]);

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..drawColor(cream.color, BlendMode.src)
      ..scale(1000 / _sideScale)
      ..translate(-_sideFrom, _sideTop);
    void fill(Path path, Color color) =>
        canvas.drawPath(path, Paint()..color = color);
    fill(
      _band(Ruler(const [(-.45, 2.2), (2.5, 2.2), (5.2, .8)]), _waist),
      accent.color,
    );
    fill(
      _band(
        _waist,
        Ruler(const [
          (-.45, -.07),
          (.6, -.03),
          (2.2, .16),
          (3.0, .23),
          (3.8, .19),
          (5.6, .24),
        ]),
      ),
      const Color(0xff142030),
    );
    fill(
      _band(
        Ruler(const [
          (-.45, -.11),
          (.6, -.07),
          (2.2, .12),
          (3.0, .19),
          (3.8, .15),
          (5.6, .205),
        ]),
        Ruler(const [
          (-.45, -.14),
          (.6, -.10),
          (2.2, .09),
          (3.0, .16),
          (3.8, .12),
          (5.6, .18),
        ]),
      ),
      accent.color,
    );
    fill(
      Path()..addPolygon(const [
        Offset(0, -.55),
        Offset(.2, -.29),
        Offset(1.0, -.405),
        Offset(2.60, -.68),
        Offset(2.60, -.9),
        Offset(0, -.9),
      ], true),
      const Color(0xff202226),
    );
    void seam(List<Offset> points) => canvas.drawPath(
      Path()..addPolygon(points, false),
      Paint()
        ..color = const Color(0x8c000000)
        ..style = PaintingStyle.stroke
        ..strokeWidth = .0035,
    );
    final rivet = Paint()..color = const Color(0x5a000000);
    void rivets(Offset a, Offset b) {
      final count = (b - a).distance ~/ .032;
      for (var i = 0; i <= count; i++) {
        canvas.drawCircle(Offset.lerp(a, b, i / count)!, .0036, rivet);
      }
    }

    for (final s in const [.97, 1.8, 2.52, 3.92]) {
      final top = -_top.at(s);
      final bottom = -_bottom.at(s);
      seam([Offset(s, top), Offset(s, bottom)]);
      for (final shift in const [-.016, .016]) {
        rivets(Offset(s + shift, top), Offset(s + shift, bottom));
      }
    }
    for (final (a, b) in const [
      (Offset(.3, -.02), Offset(.97, -.06)),
      (Offset(1.0, .2), Offset(3.8, .05)),
      (Offset(1.0, -.28), Offset(2.5, -.42)),
    ]) {
      seam([a, b]);
      rivets(a + const Offset(0, .02), b + const Offset(0, .02));
    }
    seam(const [
      Offset(.72, -.18),
      Offset(.93, -.2),
      Offset(.93, -.38),
      Offset(.72, -.36),
      Offset(.72, -.18),
    ]);
  }
}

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

final _cowl = Shape.group([
  for (final x in const [-.2, .2]) ...[
    turnedAt(V3(x, ahead - .045, .08), const V3(0, 1, 0), const [
      (.125, 0),
      (.135, .022),
      (.1425, .026),
      (.15, .022),
      (.155, 0),
      (.155, -.05),
    ], accent),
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
    accent,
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

/// What sits on the nose.
final cowl = Solid("cowl", plane, (read) => _cowl, space: night);

/// The section of the wing: its share of the way back and its height.
final _section = () {
  const count = 31;
  const camber = .02;
  double thick(double x) =>
      5 *
      .125 *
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
    for (final x in along.reversed) (x, bow(x) + thick(x)),
    for (final x in along.sublist(1, count - 1)) (x, bow(x) - thick(x)),
  ];
}();

const _wingPage = Size(2950, 925);
const _wingScale = 2.0;
const _wingFrom = .30;
const _wingFront = 1.45;

Shape _wing(int side) => Shape.skin(
  [
    for (final (x, lead, trail, z, fat) in const [
      (.35, 1.55, 3.18, -.40, 1),
      (.7, 1.55, 3.18, -.40, 1),
      (1.05, 1.55, 3.18, -.40, 1),
      (1.35, 1.55, 3.18, -.395, 1),
      (1.7, 1.55, 3.18, -.355, 1),
      (2.1, 1.55, 3.18, -.305, 1),
      (2.55, 1.55, 3.18, -.25, 1),
      (3.0, 1.55, 3.18, -.195, 1),
      (3.33, 1.55, 3.18, -.155, 1),
      (3.75, 1.57, 3.12, -.105, 1),
      (4.2, 1.59, 3.06, -.05, 1),
      (4.7, 1.615, 2.985, .012, .98),
      (5.2, 1.64, 2.91, .072, .96),
      (5.65, 1.66, 2.845, .127, .94),
      (5.92, 1.68, 2.80, .155, .86),
      (6.06, 1.73, 2.75, .165, .62),
      (6.14, 1.84, 2.66, .165, .3),
    ])
      [
        for (final (back, high) in _section)
          if (trail - lead case final chord)
            spot(
              V3(side * x, ahead - lead - back * chord, z + high * chord * fat),
            ),
      ],
  ],
  surface: cream,
  isAround: true,
  hasEnds: true,
  print: Print.from(
    Spot(
      side * (_wingFrom * 1000 + _wingPage.width * _wingScale / 2),
      -(ahead - _wingFront) * 1000 + _wingPage.height * _wingScale / 2,
      roll: side < 0 ? 180 : 0,
      scale: _wingScale,
    ),
    _wingPage,
  ),
);

final _wings = Shape.group([_wing(-1), _wing(1)]);

/// Both wings, in their paint.
final wings = Solid(
  "wings",
  plane,
  (read) => _wings,
  space: night,
  page: (context) => const CustomPaint(painter: _WingPaint()),
);

class _WingPaint extends CustomPainter {
  const _WingPaint();

  @override
  bool shouldRepaint(_WingPaint old) => false;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..drawColor(cream.color, BlendMode.src)
      ..scale(1000 / _wingScale)
      ..translate(-_wingFrom, 1.5 - _wingFront);
    void fill(List<Offset> points, Color color) => canvas.drawPath(
      Path()..addPolygon(points, true),
      Paint()..color = color,
    );
    fill(const [
      Offset(4.45, -.1),
      Offset(6.3, -.1),
      Offset(6.3, 1.85),
      Offset(4.75, 1.85),
    ], accent.color);
    fill(const [
      Offset(4.28, -.1),
      Offset(4.37, -.1),
      Offset(4.67, 1.85),
      Offset(4.58, 1.85),
    ], const Color(0xff142030));
    canvas.drawRRect(
      RRect.fromLTRBR(.6, .16, 1.24, 1.30, const Radius.circular(.022)),
      Paint()..color = const Color(0xff1f1f1f),
    );
    void line(Offset a, Offset b, double wide, double much) => canvas.drawLine(
      a,
      b,
      Paint()
        ..color = Color.from(alpha: much, red: 0, green: 0, blue: 0)
        ..strokeWidth = wide,
    );
    final rivet = Paint()..color = const Color(0x46000000);
    void rivets(Offset a, Offset b) {
      final count = (b - a).distance ~/ .032;
      for (var i = 0; i <= count; i++) {
        canvas.drawCircle(Offset.lerp(a, b, i / count)!, .0036, rivet);
      }
    }

    for (final x in const [.66, 1.33, 2.0, 2.66, 3.33, 4.0, 4.65, 5.3, 5.9]) {
      final back = max(x - 3.33, 0) / 2.6;
      final front = Offset(x, .05 + .12 * back);
      final end = Offset(x, 1.32 - .24 * back);
      line(front.translate(.013, 0), end.translate(.013, 0), .004, .45);
      for (final shift in const [-.006, .006]) {
        rivets(front.translate(shift, 0), end.translate(shift, 0));
      }
    }
    for (final (a, b) in const [
      (Offset(.4, .22), Offset(3.33, .22)),
      (Offset(3.33, .22), Offset(5.95, .33)),
      (Offset(.4, .75), Offset(3.33, .75)),
      (Offset(3.33, .75), Offset(5.95, .72)),
    ]) {
      rivets(a, b);
    }
    line(const Offset(.4, 1.34), const Offset(3.33, 1.34), .018, .8);
    line(const Offset(3.33, 1.34), const Offset(5.9, 1.05), .018, .8);
    line(const Offset(3.33, 1.34), const Offset(3.33, 1.7), .010, .8);
    for (var x = .5; x < 5.9; x += .083) {
      final top = x < 3.33 ? 1.375 : 1.375 - .285 * (x - 3.33) / 2.57;
      final end = 1.66 - max(x - 3.33, 0) * .135;
      line(Offset(x, top), Offset(x, end), .013, .14);
    }
  }
}

final _struts = Shape.group([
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
          _fairing(centre, way.unit, reach),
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
Shape _fairing(V3 centre, V3 way, double reach) {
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
    surface: accent,
    isAround: true,
  );
}

/// What holds the wings up and what sprays below them.
final struts = Solid("struts", plane, (read) => _struts, space: night);
