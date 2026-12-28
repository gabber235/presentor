part of "heist.dart";

class _Drawer extends _Scene {
  const _Drawer();

  @override
  String get id => "drawer";

  @override
  List<_Shot> get shots => _drawerShots;

  @override
  void paint(_Frame frame) => frame.drawer();
}

final _drawerShots = [
  _Shot("coin", 5, "The Bitcoin wallet’s almost empty. Somebody beat us?", [
    _open,
    _rollIn,
    _follow,
    _topple,
  ]),
  _Shot("cash", 4, "Wrong drawer. He put it in Bitcoin Cash.", [
    _crane,
    _pan,
    _tug,
    _caught,
  ]),
];

final _open = _Move("drawer opens", 0, 1.05, Curves.easeInOutCubic);
final _rollIn = _Move("coin rolls", .3, 2.35, Curves.easeOutSine);
final _follow = _Move("follow", .9, 2.3, Curves.easeInOutCubic);
final _topple = _Move("coin settles", 2.65, 1.6);
final _crane = _Move("crane", .15, 1.25, Curves.easeInOutCubic);
final _pan = _Move("cash", 1.2, .7, Curves.easeInOutCubic);
final _tug = _Move("drawer tugs", 2.15, .34, Curves.easeOutBack);
final _caught = _Move("drawer catches", 2.45, 1.1);

/// The drawer in its own measure: as wide as a street, deeper than that.
const _half = 1500.0;
const _deep = 5200.0;
const _wallHeight = 980.0;

/// The lens for the one place that has to feel enormous.
const _wide = 1150.0;

extension _Drawers on _Frame {
  /// Looks into the cabinet from ([x], [up], [back]): sideways, above the
  /// floor of the upper drawer and into it.
  Matrix4 _eye(double x, double up, double back, double pitch) =>
      Matrix4.translationValues(960, 540, 0)
        ..multiply(Matrix4.identity()..setEntry(3, 2, -1 / _wide))
        ..translateByDouble(0, 0, _wide, 1)
        ..rotateX(pitch)
        ..translateByDouble(-x, up, back, 1);

  void drawer() {
    final open = this(_open);
    if (open == 1) {
      _inside();
      return;
    }
    final lifted = Curves.easeOutCubic.transform(min(1, open * 5));
    final desk = after(_crewShots, {_flap: 1 - lifted, _land: 0});
    final mouth = desk._envelopePlane;
    final middle = mouth.at(0, -230);
    c
      ..save()
      ..translate(960, 540)
      ..scale(1 + 1.7 * open)
      ..translate(
        -ui.lerpDouble(960, middle.dx, open)!,
        -ui.lerpDouble(540, middle.dy, open)!,
      );
    desk.crew();
    final grown = Curves.easeInCubic.transform(open);
    Offset grow(Offset edge, double x, double y) => Offset.lerp(
      Offset.lerp(middle, edge, lifted),
      middle + Offset(x, y),
      grown,
    )!;
    if (lifted > .3) {
      c
        ..save()
        ..clipPath(
          Path()..addPolygon([
            grow(mouth.at(-640, -380), -420, -240),
            grow(mouth.at(640, -380), 420, -240),
            grow(mouth.at(40, 108), 420, 240),
            grow(mouth.at(-40, 108), -420, 240),
          ], true),
        )
        ..translate(middle.dx, middle.dy)
        ..scale(.37 + .1 * (1 - open))
        ..translate(-960, -540);
      _inside();
      c.restore();
    }
    c.translate(0, 900 * grown);
    after(_crewShots)._screenshot();
    c.restore();
  }

  void _inside() {
    final follow = this(_follow);
    final crane = this(_crane);
    final out = Curves.easeOutCubic.transform(crane);
    final down = Curves.easeInOutCubic.transform(crane);
    double way(double a, double b, double c, double third) =>
        ui.lerpDouble(ui.lerpDouble(a, b, follow), c, third)!;
    final eye = _eye(
      way(-260, 240, -620 + 620 * this(_pan), down),
      way(1900, 760, -300, down),
      way(-500, 3050, -2080, out),
      way(-.5, -.17, -.12, down),
    );
    c.drawPaint(p..color = dark ? const Color(0xFF05071F) : _cobalt);
    if (crane < 1) {
      _emptyDrawer(eye);
      _coin(eye);
    }
    if (eye.storage[15] > .3) _bulgingDrawer(eye);
  }

  void _emptyDrawer(Matrix4 eye) {
    final far = eye.moved(0, 0, -_deep);
    within(far, () {
      const wall = Rect.fromLTRB(-_half, -_wallHeight, _half, 0);
      fill(
        wall,
        wall.topLeft,
        wall.bottomRight,
        dark
            ? const [Color(0xFF1B2470), Color(0xFF33449F), Color(0xFF151A55)]
            : const [Color(0xFFB9C9F4), Color(0xFFF1F3FA), Color(0xFF9DB2EC)],
        const [0, .45, 1],
      );
      words(
        "Bitcoin",
        560,
        dark ? const Color(0xFFB5C8FF) : const Color(0xFF3551C9),
        0,
        -510,
      );
    });
    for (final side in [-1.0, 1.0]) {
      final wall = eye.moved(side * _half, 0)..rotateY(pi / 2);
      within(wall, () {
        const area = Rect.fromLTRB(0, -_wallHeight, _deep, 0);
        final lit = side > 0;
        fill(
          area,
          Offset.zero,
          const Offset(_deep, 0),
          dark
              ? lit
                    ? const [
                        Color(0xFF5A78EE),
                        Color(0xFF2B3BA8),
                        Color(0xFF1C2570),
                      ]
                    : const [
                        Color(0xFF243093),
                        Color(0xFF18205F),
                        Color(0xFF10153F),
                      ]
              : lit
              ? const [Color(0xFFFFFBF0), Color(0xFFDCE5FA), Color(0xFFB4C5F2)]
              : const [Color(0xFFA9BCF0), Color(0xFF8FA6E6), Color(0xFF7D96DE)],
          const [0, .5, 1],
        );
        _seams(area, 650, vertical: true);
      });
    }
    within(eye.clone()..rotateX(pi / 2), _floor);
  }

  void _seams(Rect area, double step, {required bool vertical}) {
    for (var at = step; at < _deep; at += step) {
      c.drawRect(
        vertical
            ? Rect.fromLTWH(area.left + at, area.top, 7, area.height)
            : Rect.fromLTWH(area.left, -at, area.width, 9),
        p..color = (dark ? _night : _cobalt).withValues(alpha: dark ? .5 : .28),
      );
    }
  }

  void _floor() {
    const area = Rect.fromLTRB(-_half, -_deep, _half, 0);
    fill(
      area,
      Offset.zero,
      const Offset(0, -_deep),
      dark
          ? const [Color(0xFF3B52C4), Color(0xFF2A379A), Color(0xFF1B2368)]
          : const [Color(0xFFF7F4EA), Color(0xFFD9E3F9), Color(0xFFB3C5F0)],
      const [0, .5, 1],
    );
    c.drawPath(
      Path()..addPolygon(const [
        Offset(-1100, 0),
        Offset(380, 0),
        Offset(1300, -_deep),
        Offset(-120, -_deep),
      ], true),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          const Offset(0, -_deep),
          dark
              ? const [Color(0x6E9CC6FF), Color(0x2E9CC6FF)]
              : const [Color(0xCCFFFFFF), Color(0x80FFFFFF)],
        ),
    );
    _seams(area, 650, vertical: false);
    if (this(_rollIn) > 0) _coinShadow();
  }

  static const _coinSize = 92.0;

  Offset get _coinSpot {
    final roll = this(_rollIn);
    final back = 70 * sin(pi * min(1, this(_topple) * 4));
    return Offset(
      -640 + 900 * roll - 120 * sin(pi * roll) - .3 * back,
      -(350 + (_deep - 440) * roll - back),
    );
  }

  /// How far the coin has gone over, from standing to flat.
  double get _coinTilt {
    final t = this(_topple);
    if (t < .1) return 0;
    final fall = (t - .1) / .9;
    return pi / 2 * (1 - pow(1 - fall, 1.7) * (1 - .2 * fall));
  }

  void _coinShadow() {
    final spot = _coinSpot;
    final stand = cos(_coinTilt);
    c
      ..save()
      ..translate(spot.dx, spot.dy)
      ..rotate(.24)
      ..drawOval(
        Rect.fromLTRB(
          -26 - 66 * (1 - stand),
          -60 - 560 * stand,
          26 + 66 * (1 - stand),
          30 + 62 * (1 - stand),
        ),
        Paint()
          ..color = (dark ? const Color(0xFF05061F) : _cobalt).withValues(
            alpha: dark ? .72 : .5,
          )
          ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, dark ? 13 : 5),
      )
      ..restore();
  }

  /// One coin. It makes a great deal of noise for very little money.
  void _coin(Matrix4 eye) {
    final spot = _coinSpot;
    final tilt = _coinTilt;
    final spin = 34 * pow(this(_topple), 2.4);
    final pose =
        eye.moved(spot.dx, -_coinSize * cos(tilt) - 9 * sin(tilt), spot.dy)
          ..rotateY(-.72 - spin)
          ..rotateX(tilt)
          ..rotateY(.0)
          ..rotateZ(this(_rollIn) * _deep / _coinSize);
    final round = RRect.fromRectXY(
      Rect.fromCircle(center: Offset.zero, radius: _coinSize),
      _coinSize,
      _coinSize,
    );
    sides(pose, round, 18, const Color(0xFFE58A1C), glow: .55);
    within(pose, () {
      c
        ..drawCircle(
          Offset.zero,
          _coinSize,
          Paint()
            ..shader = ui.Gradient.linear(
              const Offset(-60, -80),
              const Offset(50, 90),
              const [_paper, _sun, Color(0xFFFF8D28)],
              const [0, .5, 1],
            ),
        )
        ..drawCircle(
          Offset.zero,
          _coinSize * .8,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 5
            ..color = _ink,
        );
      words(r"$", 118, _ink, 0, -5, number: true);
    });
  }

  static const _front = Rect.fromLTRB(-_half, 0, _half, 900);

  /// The drawer below: shut, and too full for its rails.
  void _bulgingDrawer(Matrix4 eye) {
    final near = Curves.easeOut.transform(this(_crane));
    final caught = this(_caught);
    final strain =
        sin(caught * 52) *
        exp(-4.5 * caught) *
        (caught > 0 && caught < 1 ? 1 : 0);
    final out =
        430 * this(_tug) - 230 * Curves.easeOut.transform(caught) + 50 * strain;
    final light = min(1.0, .35 * near + .65 * this(_tug));
    within(eye, () {
      _frameOfTheCabinet();
      const inside = Rect.fromLTRB(-_half + 20, 96, _half - 20, 330);
      fill(
        inside,
        inside.topLeft,
        inside.bottomLeft,
        const [Color(0xFFFFF6D6), _sun, Color(0xFFFF7B2A)],
        const [0, .3, 1],
      );
    });
    _looseNotes(eye, out);
    final panel = eye.moved(0, 168 + 7 * strain, 20 + out);
    sheet(
      panel,
      _front,
      _fullPanel[dark],
      (x, y) => 300 * cos(pi * x / 3000) * pow(sin(pi * (y + 60) / 1020), 1.2),
      columns: 26,
      rows: 14,
      shade: dark ? .2 : .1,
    );
    _seamOfLight(panel, light);
  }

  void _frameOfTheCabinet() {
    const outer = Rect.fromLTRB(-3600, 0, 3600, 1700);
    fill(
      outer,
      const Offset(-1700, 0),
      const Offset(1700, 1200),
      dark
          ? const [Color(0xFF3551DD), Color(0xFF1F2A96), Color(0xFF10154C)]
          : const [Color(0xFF7F9BFF), Color(0xFF5C7DF6), Color(0xFF4462DE)],
      const [0, .5, 1],
    );
    c
      ..drawRect(
        const Rect.fromLTRB(-3600, 0, 3600, 11),
        p..color = dark ? const Color(0xFF9DBEFF) : _core,
      )
      ..drawPath(
        Path()
          ..moveTo(-_half - 30, 90)
          ..lineTo(_half + 30, 90)
          ..lineTo(_half + 30, 1120)
          ..quadraticBezierTo(0, 1250, -_half - 30, 1120)
          ..close(),
        p..color = const Color(0xFF070A2A),
      );
    for (final x in [-1650.0, 1650.0]) {
      for (final y in [180.0, 640.0, 1100.0]) {
        c
          ..drawCircle(Offset(x, y + 7), 34, p..color = _ink)
          ..drawCircle(Offset(x, y), 31, p..color = const Color(0xFF86A6FF));
      }
    }
  }

  void _looseNotes(Matrix4 eye, double out) {
    for (final (x, turn, up) in [
      (-1010.0, -.13, 96.0),
      (-260.0, .08, 74.0),
      (520.0, -.05, 88.0),
      (1080.0, .15, 104.0),
    ]) {
      final note = eye.moved(x, 190, 40 + out * .8)
        ..rotateZ(turn)
        ..rotateX(-.5);
      within(note, () {
        final area = Rect.fromLTWH(-210, -up, 420, 260);
        c
          ..drawRect(area, p..color = _sun)
          ..drawRect(
            area.deflate(16),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 7
              ..color = _ink,
          );
      });
    }
  }

  void _seamOfLight(Matrix4 panel, double light) {
    within(panel.moved(0, 0, 60), () {
      const area = Rect.fromLTRB(-1700, -560, 1700, 420);
      c.drawRect(
        area,
        Paint()
          ..blendMode = dark ? BlendMode.plus : BlendMode.srcOver
          ..shader = ui.Gradient.radial(
            const Offset(0, 20),
            430,
            [
              const Color(0xFFFFB63A).withValues(alpha: .62 * light),
              const Color(0xFFFF8A2A).withValues(alpha: .22 * light),
              const Color(0x00FF7B2A),
            ],
            const [0, .4, 1],
            TileMode.clamp,
            (Matrix4.identity()..scaleByDouble(3.7, 1, 1, 1)).storage,
          ),
      );
    });
  }
}

final _fullPanel = _Kept(2700, 810, (f) {
  final c = f.c
    ..scale(.9)
    ..translate(_half, 0);
  const front = _Drawers._front;
  c.drawRect(front, f.p..color = f.dark ? const Color(0xFFA9C2FF) : _core);
  f.fill(
    front.deflate(12),
    const Offset(-1400, 0),
    const Offset(1300, 900),
    f.dark
        ? const [Color(0xFF7E63FF), Color(0xFF6A3FF0), Color(0xFF3C28B4)]
        : const [Color(0xFF9A7BFF), Color(0xFF8A62FA), Color(0xFF7350EA)],
    const [0, .5, 1],
  );
  for (final (inset, width, color) in [
    (60.0, 9.0, const Color(0x66100C50)),
    (68.0, 4.0, const Color(0x99C9B8FF)),
  ]) {
    c.drawRRect(
      RRect.fromRectXY(front.deflate(inset), 40, 40),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..color = color,
    );
  }
  f
    ..words("Bitcoin Cash", 372, const Color(0x80100B45), 8, 462, italic: true)
    ..words("Bitcoin Cash", 372, _paper, 0, 450, italic: true);
});
