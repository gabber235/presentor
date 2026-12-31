import "dart:math";

import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart" hide steps;
import "package:presentor_3d/presentor_3d.dart";

import "curve.dart";
import "hull.dart";
import "space.dart";

const _skin = Surface(
  Color(0xffffffff),
  rough: .56,
  grain: Grain(size: .9, depth: .10, patches: 9, uneven: .06),
);
const _nail = Surface(Color(0xffd8a08c), rough: .28);
const _nailEnd = Surface(Color(0xffeed8c6), rough: .32);
const _cotton = Surface(
  Color(0xffc8c2ae),
  rough: .95,
  grain: Grain(size: 1.4, depth: .16, patches: 40, uneven: .10),
);
const _wood = Surface(Color(0xffcea068), rough: .7);
const _lead = Surface(Color(0xff34363c), rough: .35, metal: .4);
const _yellow = Surface(Color(0xffd89a1e), rough: .22);
const _ferrule = Surface(Color(0xffb0ac9e), rough: .28, metal: 1);
const _eraser = Surface(Color(0xffce7870), rough: .8);
const _grip = Surface(
  Color(0xff1a1b1c),
  rough: .55,
  grain: Grain(size: 1.2, depth: .2, patches: 20, uneven: .1),
);
const _bare = Surface(Color(0xffa8a8a4), rough: .30, metal: 1);
const _button = Surface(Color(0xff961a14), rough: .38);

/// One finger: its joints from the knuckle to the tip, how thick it is at each
/// of them, and which way its back is.
class _Finger {
  const _Finger(this.joints, this.radii, this.back);

  final List<V3> joints;
  final List<double> radii;
  final V3 back;

  V3 get _out => back.unit;

  /// The bones, with fuller joints.
  Iterable<Growth> get flesh sync* {
    for (var i = 0; i + 1 < joints.length; i++) {
      yield _bone(
        joints[i],
        joints[i + 1],
        radii[i],
        ending: radii[i + 1],
        soft: i == 0 ? .0064 : .004,
      );
    }
    for (var i = 1; i + 1 < joints.length; i++) {
      final full = radii[i] * 1.07;
      yield _egg(
        joints[i] + _out * (radii[i] * .12),
        V3(full, full, full),
        soft: .003,
      );
    }
  }

  /// The folds in the skin on the back of every joint.
  Iterable<Growth> get creases sync* {
    for (var i = 1; i + 1 < joints.length; i++) {
      final way = (joints[i + 1] - joints[i - 1]).unit;
      final side = way.cross(back).unit * (radii[i] * .6);
      for (final shift in const [-.0030, .0004, .0034]) {
        final at = joints[i] + way * shift + _out * (radii[i] * 1.265);
        yield Growth.groove(spot(at - side), spot(at + side), 1, soft: 3.4);
      }
    }
  }
}

Growth _bone(
  V3 from,
  V3 to,
  double radius, {
  required double soft,
  double? ending,
}) => Growth.bone(
  spot(from),
  spot(to),
  radius * 1000,
  ending: ending == null ? null : ending * 1000,
  soft: soft * 1000,
);

Growth _egg(V3 at, V3 reach, {required double soft}) => Growth.egg(spot(at), (
  reach.x * 1000,
  reach.y * 1000,
  reach.z * 1000,
), soft: soft * 1000);

/// A hand from its wrist to its finger tips.
class _Hand {
  const _Hand({
    required this.wrist,
    required this.arm,
    required this.knuckles,
    required this.sizes,
    required this.palm,
    required this.fingers,
    required this.back,
    required this.low,
    required this.high,
  });

  final V3 wrist;
  final V3 arm;
  final List<V3> knuckles;
  final List<double> sizes;

  /// What fills it between the wrist and the fingers.
  final List<Growth> palm;
  final List<_Finger> fingers;
  final V3 back;

  /// The box that its page is pressed onto from above.
  final V3 low;
  final V3 high;

  V3 get _middle => knuckles.reduce((a, b) => a + b) * (1 / knuckles.length);

  Size get _page => Size((high.x - low.x) * 1000, (high.y - low.y) * 1000);

  Shape get shape {
    final out = back.unit;
    final (x, y, z) = spot((low + high) * .5);
    return Shape.grown(
      [
        _bone(wrist + (arm - wrist) * .92, wrist, .027, ending: .0255, soft: 0),
        for (final (i, knuckle) in knuckles.indexed)
          _bone(
            wrist + (knuckle - _middle) * .37,
            knuckle,
            .0185,
            ending: sizes[i],
            soft: .014,
          ),
        ...palm,
        for (final finger in fingers) ...finger.flesh,
        for (final knuckle in knuckles)
          _egg(knuckle + out * .003, const V3(.0107, .0107, .0099), soft: .006),
        for (final finger in fingers) ...finger.creases,
        for (final knuckle in knuckles.take(3))
          if ((knuckle - wrist).unit case final way)
            _bone(
              knuckle - way * .008 + out * .0085,
              wrist + way * .019 + out * .0185,
              .0028,
              ending: .0022,
              soft: .008,
            ),
      ],
      surface: _skin,
      print: Print.from(Spot(x, y, z: z), _page),
    );
  }

  Widget page(BuildContext context) => CustomPaint(painter: _FleshPaint(this));
}

/// Skin is redder at its joints and tips.
class _FleshPaint extends CustomPainter {
  const _FleshPaint(this.hand);

  final _Hand hand;

  @override
  bool shouldRepaint(_FleshPaint old) => false;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..drawColor(const Color(0xffcb9679), BlendMode.src)
      ..scale(size.width / hand._page.width)
      ..translate(-hand.low.x * 1000, hand.high.y * 1000);
    void warm(V3 at, double reach, double much) {
      final (x, y, _) = spot(at);
      canvas.drawCircle(
        Offset(x, y),
        reach * 1500,
        Paint()
          ..color = const Color(0xffba6854).withValues(alpha: much)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, reach * 800),
      );
    }

    for (final finger in hand.fingers) {
      final joints = finger.joints;
      for (final joint in joints.sublist(1, joints.length - 1)) {
        warm(joint, .009, .34);
      }
      warm(joints.last, .008, .46);
    }
    for (final knuckle in hand.knuckles) {
      warm(knuckle, .011, .28);
    }
  }
}

/// A nail on the finger that ends in [tip], and the white end of it.
Shape _nailOn(_Finger finger, V3 back, double wide) {
  final tip = finger.joints.last;
  final way = (tip - finger.joints[finger.joints.length - 2]).unit;
  final side = way.cross(back).unit;
  final out = side.cross(way).unit;
  Shape part(double from, double to, Surface surface) => skinOf([
    for (final v in steps(from, to, 9))
      [
        for (final u in steps(-1, 1, 11))
          tip +
              way *
                  (wide *
                      (-.32 +
                          v *
                              1.20 *
                              (v > 0
                                  ? 1 - .30 * pow(u.abs(), 2.6)
                                  : 1 - .12 * pow(u.abs(), 3)))) +
              side * (sin(u * 1.02) * wide * .92) +
              out *
                  (cos(u * 1.02) * wide * 1.02 -
                      wide * .02 -
                      .10 * wide * pow(max(v, 0), 2)),
      ],
  ], surface);
  return Shape.group([part(-1, .82, _nail), part(.82, 1, _nailEnd)]);
}

/// A rolled cotton cuff around the [wrist] and the arm that leaves the picture.
Shape _sleeve(V3 wrist, V3 elbow, double wide, int seed) {
  final random = Random(seed);
  final long = (elbow - wrist).length;
  final way = (elbow - wrist).unit;
  final side = way.cross(const V3(.1, .2, 1)).unit;
  final up = side.cross(way);
  final folds = [
    for (var i = 0; i < 34; i++)
      (
        at: .05 + .31 * random.nextDouble(),
        spot: 2 * pi * random.nextDouble(),
        lean: .024 * (random.nextDouble() - .5),
        broad: .006 + .008 * random.nextDouble(),
        high: .06 + .13 * random.nextDouble(),
      ),
  ];
  double folded(double d, double turn) => d <= .042
      ? 0
      : folds
            .map((fold) {
              final off = (turn - fold.spot + pi) % (2 * pi) - pi;
              final line = (d - fold.at - fold.lean * off) / fold.broad;
              return fold.high * exp(-pow(line.abs(), 1.3) - pow(off / .9, 2));
            })
            .reduce((a, b) => a + b);
  return skinOf(
    [
      for (final (d, k) in [
        (.006, .86),
        (.0, .97),
        (.0, 1.04),
        (.006, 1.10),
        (.030, 1.12),
        (.036, 1.10),
        (.039, 1.03),
        for (final d in steps(.045, long, 90)) (d, 1.05 + 1.15 * d),
      ])
        [
          for (var i = 0; i < 48; i++)
            if (2 * pi * i / 48 case final turn)
              if (wide * (k + folded(d, turn)) case final reach)
                wrist +
                    way * d +
                    side * (cos(turn) * reach) +
                    up * (sin(turn) * reach * .86),
        ],
    ],
    _cotton,
    isAround: true,
    crease: 70,
  );
}

Shape _pencil(V3 way) => Shape.group([
  for (final (profile, sides, surface) in const [
    ([(.00025, 0.0), (.0005, .0012), (.00135, .006)], 16, _lead),
    ([(.00135, .006), (.0026, .0135), (.0036, .0185)], 24, _wood),
    ([(.0037, .0170), (.0038, .165)], 6, _yellow),
    (
      [(.0037, .165), (.0040, .166), (.0040, .176), (.0037, .177)],
      24,
      _ferrule,
    ),
    ([(.0036, .177), (.0036, .186), (.0028, .188), (0.0, .1885)], 24, _eraser),
  ])
    turnedAt(V3.zero, way, profile, surface, sides: sides),
]);

const _writingBack = V3(-.10, .25, 1);
const _index = _Finger(
  [
    V3(.052, .010, .064),
    V3(.034, .0275, .0510),
    V3(.0185, .0200, .0300),
    V3(.0108, .0085, .0165),
  ],
  [.0118, .0096, .0082, .0070],
  _writingBack,
);
const _middleFinger = _Finger(
  [
    V3(.071, .001, .062),
    V3(.052, .0230, .0400),
    V3(.0325, .0115, .0210),
    V3(.0185, .0010, .0125),
  ],
  [.0118, .0098, .0084, .0072],
  _writingBack,
);
const _writingThumb = _Finger(
  [
    V3(.090, -.050, .034),
    V3(.056, -.0330, .0430),
    V3(.0290, -.0150, .0320),
    V3(.0125, -.0040, .0205),
  ],
  [.0165, .0125, .0104, .0084],
  V3(-.70, -.35, 1),
);
const _writingWrist = V3(.112, -.082, .030);
const _writingArm = V3(.172, -.140, .034);

final _writing = _Hand(
  wrist: _writingWrist,
  arm: _writingArm,
  knuckles: const [
    V3(.052, .010, .064),
    V3(.071, .001, .062),
    V3(.086, -.013, .054),
    V3(.096, -.030, .042),
  ],
  sizes: const [.0128, .0128, .0122, .0112],
  palm: [
    _egg(const V3(.090, -.064, .040), const V3(.034, .032, .020), soft: .016),
    _bone(
      const V3(.106, -.078, .024),
      const V3(.082, -.040, .012),
      .0165,
      ending: .0135,
      soft: .014,
    ),
    _egg(const V3(.078, -.030, .040), const V3(.022, .018, .015), soft: .012),
  ],
  fingers: const [
    _index,
    _middleFinger,
    _Finger(
      [
        V3(.086, -.013, .054),
        V3(.071, .0080, .0300),
        V3(.0500, -.0020, .0130),
        V3(.0350, -.0120, .0095),
      ],
      [.0110, .0092, .0080, .0068],
      _writingBack,
    ),
    _Finger(
      [
        V3(.096, -.030, .042),
        V3(.083, -.0130, .0200),
        V3(.0630, -.0200, .0090),
        V3(.0480, -.0270, .0075),
      ],
      [.0100, .0082, .0070, .0060],
      _writingBack,
    ),
    _writingThumb,
  ],
  back: _writingBack,
  low: const V3(-.02, -.17, 0),
  high: const V3(.20, .055, .09),
);

/// A right hand with a pencil. The point of the pencil is where it stands; the
/// paper lies flat, the line runs ahead and the wrist comes from the right.
List<Solid> writingHand(Signal<Spot> follows, Space space) => [
  Solid(
    "writing hand",
    const Spot(0, 0),
    (read) => _writing.shape,
    follows: follows,
    space: space,
    page: _writing.page,
    parts: [Solid("pencil", const Spot(0, 0), (read) => _writes)],
  ),
];

final _writes = Shape.group([
  _pencil(const V3(.44, .06, .80)),
  _nailOn(_index, _writingBack + const V3(-.35, .55, 0), .0062),
  _nailOn(_writingThumb, const V3(-.72, -.42, .75), .0076),
  _nailOn(_middleFinger, _writingBack + const V3(-.2, .75, -.1), .0060),
  _sleeve(
    _writingWrist + (_writingArm - _writingWrist) * .50,
    _writingArm + (_writingArm - _writingWrist) * 3.6,
    .0315,
    5,
  ),
]);

const _holdingBack = V3(-1, -.10, .25);
const _holdingWrist = V3(-.040, -.080, -.062);
const _holdingArm = V3(-.082, -.150, -.098);
const _holdingKnuckles = [
  V3(-.040, .002, -.002),
  V3(-.0425, .004, -.0225),
  V3(-.0410, .001, -.0430),
  V3(-.0370, -.005, -.0610),
];
const _holdingThumb = _Finger(
  [
    V3(-.034, -.046, -.020),
    V3(-.024, -.030, .006),
    V3(-.004, -.0225, .0165),
    V3(.0165, -.0135, .0185),
  ],
  [.0160, .0125, .0106, .0088],
  V3(-.1, -.7, .9),
);

final _holding = _Hand(
  wrist: _holdingWrist,
  arm: _holdingArm,
  knuckles: _holdingKnuckles,
  sizes: const [.0125, .0125, .0118, .0108],
  palm: [
    _egg(const V3(-.034, -.036, -.034), const V3(.018, .034, .031), soft: .012),
  ],
  fingers: [
    for (final (i, (z, thick)) in const [
      (-.006, .0100),
      (-.0275, .0102),
      (-.0475, .0096),
      (-.0655, .0084),
    ].indexed)
      _Finger(
        [
          _holdingKnuckles[i],
          V3(-.0170, .0305, z),
          V3(.0170, .0270, z - .002),
          V3(.0265, .0040, z - .003),
        ],
        [.0116, thick, thick * .93, thick * .84],
        _holdingBack + const V3(.35, 1.4, 0),
      ),
    _holdingThumb,
  ],
  back: _holdingBack,
  low: const V3(-.13, -.19, -.14),
  high: const V3(.055, .055, .045),
);

/// A left hand around the grip of the stick, whose top is close to where it
/// stands. The arm comes from below on the left.
List<Solid> holdingHand(Signal<Spot> follows, Space space) => [
  Solid(
    "holding hand",
    const Spot(0, 0),
    (read) => _holding.shape,
    follows: follows,
    space: space,
    page: _holding.page,
    parts: [Solid("stick", const Spot(0, 0), (read) => _holds)],
  ),
];

final _holds = Shape.group([
  turnedAt(V3.zero, const V3(0, .12, 1), const [
    (.0135, -.125),
    (.0145, -.11),
    (.0165, -.095),
    (.0158, -.075),
    (.0172, -.055),
    (.0165, -.035),
    (.0178, -.015),
    (.0185, .004),
    (.0165, .016),
    (.010, .022),
    (0, .0235),
  ], _grip),
  turnedAt(const V3(-.003, -.010, .0165), const V3(0, -.75, .66), const [
    (.0052, 0),
    (.0050, .004),
    (.0038, .0055),
    (0, .006),
  ], _button),
  tubeOf(
    const [V3(0, -.010, -.12), V3(0, -.03, -.22), V3(0, -.025, -.40)],
    const [.0105],
    _bare,
  ),
  _nailOn(_holdingThumb, const V3(-.15, -.55, .95), .0078),
  _sleeve(
    _holdingWrist + (_holdingArm - _holdingWrist) * .50,
    _holdingArm + (_holdingArm - _holdingWrist) * 3.4,
    .0315,
    9,
  ),
]);
