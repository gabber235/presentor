part of "heist.dart";

final _gather = _Move("squares gather", .1, 2.2);
final _backOff = _Move("four bars", .1, 2.3, Curves.easeInOutCubic);
final _clicks = [
  _Move("click one", .55, .17, Curves.easeInCubic),
  _Move("click two", 1.15, .17, Curves.easeInCubic),
  _Move("click three", 1.75, .17, Curves.easeInCubic),
];
final _ringing = [
  _Move("ring one", .72, .5),
  _Move("ring two", 1.32, .5),
  _Move("ring three", 1.92, .5),
];
final _try = _Move("fourth tries", 2.4, .3, Curves.easeInCubic);
final _springs = _Move("fourth springs back", 2.7, .95);
final _lonely = _Move("lean in", 2.9, 3.4, Curves.easeInOutSine);
final _load = _Move("handle under load", 4.7, .9);

final _barShots = [
  _Shot(
    "bars",
    3.2,
    "Some squares help the reader repair others. Listen for four clicks.",
    [_gather, _backOff],
  ),
  _Shot("clicks", 6.8, "That’s three.", [
    ..._clicks,
    ..._ringing,
    _try,
    _springs,
    _lonely,
    _load,
  ]),
];

class _Bars extends _Scene {
  const _Bars();

  @override
  String get id => "bolts";

  @override
  List<_Shot> get shots => _barShots;

  @override
  void paint(_Frame frame) => frame.bars();
}

/// Four rows of squares, each pushing a tongue into the lock beside them.
/// The last row misses three squares, so its push never arrives.
extension _Lock on _Frame {
  static const _lockView = _Pose(
    1020,
    560,
    zoom: 1.32,
    roll: -.13,
    pitch: .62,
    yaw: .26,
  );
  static const _gapView = _Pose(
    1010,
    470,
    zoom: 1.52,
    roll: -.15,
    pitch: .66,
    yaw: .26,
  );
  static const _cube = 56.0;
  static const _high = 46.0;
  static const _first = -470.0;
  static const _mouthOfLock = 350.0;
  static const _travel = 74.0;
  static const _missing = {9, 10, 11};

  double _rowAt(int row) => -186 + 124.0 * row;

  void bars() {
    final back = this(_backOff);
    desk();
    final view = _Workbench._low
        .towards(_lockView, back)
        .towards(_gapView, this(_lonely));
    var plane = view.matrix;
    for (final ring in _ringing) {
      plane = plane.moved(0, 0, 7 * _jolt(ring, 34));
    }
    if (back < .6) {
      final sink = plane.moved(
        0,
        0,
        -2600 * Curves.easeInCubic.transform(back / .6),
      );
      after(_gridShots)
        ..workbook(sink, 1)
        .._knownSquares(sink, 1, smooth: back == 0);
    }
    final slack = this(_springs) == 0
        ? this(_try)
        : exp(-5 * this(_springs)) *
              cos(this(_springs) * 26) *
              (1 - this(_springs));
    final load = this(_load);
    final strain = load == 0 || load == 1
        ? 0.0
        : sin(load * 60) * sin(pi * load);
    lock(
      plane,
      arrive: this(_gather),
      seated: [for (final click in _clicks) this(click), 0],
      push: slack * 118 + 3 * strain,
      filled: (_) => 0,
      turned:
          .35 +
          .42 * _clicks.fold(0.0, (sum, click) => sum + this(click)) +
          .06 * sin(pi / 2 * min(1, load * 3)),
    );
  }

  /// The whole mechanism on its plate. [seated] says how far each tongue is
  /// in, [push] how far the last row has moved without it, [filled] how much
  /// of its missing squares is there.
  void lock(
    Matrix4 plane, {
    required double arrive,
    required List<double> seated,
    required double push,
    required double Function(int square) filled,
    required double turned,
  }) {
    final built = Curves.easeOutCubic.transform(
      ((arrive - .15) / .5).clamp(0, 1),
    );
    final base = plane.moved(0, 0, -420 * (1 - built));
    if (built > 0) _backPlate(base, built);
    dial(base.moved(-664, -16)..scaleByDouble(.44, .44, .44, 1), turned, built);
    if (built > 0) _keeper(base, seated);
    for (var row = 0; row < 4; row++) {
      _tongue(base, row, seated[row], built);
      for (var square = 13; square >= 0; square--) {
        _square(plane, row, square, arrive, seated[row], push, filled);
      }
    }
  }

  void _backPlate(Matrix4 base, double built) {
    final plate = RRect.fromLTRBR(
      -850,
      -330,
      640,
      330,
      const Radius.circular(40),
    );
    within(base.moved(0, 0, -50), () => shadow(plate, 60 * built));
    sides(base, plate, 50, const Color(0xFF3553D8));
    within(base, () {
      c.drawImageRect(
        _lockPlate[dark],
        const Rect.fromLTWH(0, 0, 2980, 1320),
        plate.outerRect,
        Paint()..filterQuality = FilterQuality.medium,
      );
    });
  }

  /// The block the tongues go into, with a lamp for every row.
  void _keeper(Matrix4 base, List<double> seated) {
    const tall = 84.0;
    final block = RRect.fromLTRBR(
      _mouthOfLock,
      -290,
      560,
      290,
      const Radius.circular(8),
    );
    within(base, () => shadow(block, tall * .8));
    final top = base.moved(0, 0, tall);
    sides(top, block, tall, const Color(0xFF4666F2));
    for (var row = 0; row < 4; row++) {
      final y = _rowAt(row);
      final mouth = [
        base.at(_mouthOfLock, y - 34, 4),
        base.at(_mouthOfLock, y + 34, 4),
        base.at(_mouthOfLock, y + 34, 62),
        base.at(_mouthOfLock, y - 34, 62),
      ];
      final waiting = seated[row] < 1;
      c.drawPath(
        Path()..addPolygon(mouth, true),
        p
          ..color = waiting
              ? row == 3
                    ? const Color(0xFFFFE9A8)
                    : const Color(0xFF0A0E38)
              : const Color(0xFF0E8C86),
      );
    }
    within(top, () {
      c.drawRRect(
        block,
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(350, -290),
            const Offset(560, 290),
            dark
                ? const [
                    Color(0xFF7C9BFF),
                    Color(0xFF3F5DF0),
                    Color(0xFF2A35B8),
                  ]
                : const [
                    Color(0xFF8AA4FF),
                    Color(0xFF6283FF),
                    Color(0xFF4F70F2),
                  ],
            const [0, .4, 1],
          ),
      );
      for (var row = 0; row < 4; row++) {
        _lamp(Offset(455, _rowAt(row)), seated[row]);
      }
    });
  }

  void _lamp(Offset at, double on) {
    c.drawCircle(at, 33, p..color = const Color(0xFF121860));
    if (on > .9) {
      c.drawCircle(
        at,
        62,
        Paint()
          ..color = _mint.withValues(alpha: .55)
          ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 20),
      );
    }
    c
      ..drawCircle(at, 24, p..color = on > .9 ? _mint : const Color(0xFF2A3488))
      ..drawCircle(
        at - const Offset(8, 8),
        7,
        p..color = _white.withValues(alpha: on > .9 ? .9 : .25),
      );
  }

  double _pushOf(int row, double seated) => -_travel * (1 - seated);

  void _tongue(Matrix4 base, int row, double seated, double built) {
    if (built < .2) return;
    final y = _rowAt(row);
    final left = _first + 14 * _cube + _pushOf(row, seated);
    const body = 88.0;
    final right = min(_mouthOfLock, left + body);
    if (right <= left) return;
    final block = RRect.fromLTRBR(left, y - 26, right, y + 26, Radius.zero);
    final top = base.moved(0, 0, 40);
    sides(top, block, 40, row == 3 ? _red : const Color(0xFF1FB9A4), glow: .3);
    within(top, () => c.drawRRect(block, p..color = row == 3 ? _sun : _mint));
  }

  /// One square of a row. It comes out of the sheet from wherever it lay:
  /// neighbours in a row were strangers on the paper.
  void _square(
    Matrix4 plane,
    int row,
    int square,
    double arrive,
    double seated,
    double push,
    double Function(int square) filled,
  ) {
    var up = 1.0;
    if (row == 3 && _missing.contains(square)) {
      up = filled(square - 9);
      if (up <= 0) return;
    }
    final late = ((square * 5 + row * 3) % 14) / 14;
    final t = ((arrive - .42 * late) / .56).clamp(0.0, 1.0);
    if (t == 0) return;
    final go = Curves.easeInOutCubic.transform(t);
    final column = (square * 11 + row * 17) % 41;
    final line = (square * 7 + row * 5) % 9;
    final from = Offset(-400 + _unit * column, -400 + _unit * line);
    final loose = row == 3 && square < 9 ? push : 0.0;
    final to = Offset(
      _first + _cube * (square + .5) + _pushOf(row, seated) + loose,
      _rowAt(row),
    );
    final at = Offset.lerp(from, to, go)!;
    final half = 10 + 17 * go;
    final height = 15 + (_high - 15) * go;
    final pose = plane.moved(at.dx, at.dy, height * up + 260 * sin(pi * go));
    final face = RRect.fromLTRBR(-half, -half, half, half, Radius.zero);
    final dyed = row == 3;
    sides(
      pose,
      face,
      height * up,
      dyed ? const Color(0xFFE2571F) : _blue,
      glow: .55,
    );
    final inked = _Wallet.printed[row * 7 + 3][square + 10] == 1;
    within(pose, () {
      c.drawRRect(face, p..color = dyed ? _sun : _paper);
      if (inked) c.drawRRect(face.deflate(half * .24), p..color = _night);
    });
  }
}

/// The plate the lock is built on: rails for four rows and a seat for the
/// dial.
final _lockPlate = _Kept(2980, 1320, (f) {
  final c = f.c
    ..scale(2)
    ..translate(850, 330);
  final plate = RRect.fromLTRBR(
    -850,
    -330,
    640,
    330,
    const Radius.circular(40),
  );
  c
    ..drawRRect(plate, f.p..color = f.dark ? const Color(0xFF7FA3FF) : _core)
    ..drawRRect(
      plate.deflate(4),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(-850, -330),
          const Offset(500, 330),
          f.dark
              ? const [Color(0xFF3A57DC), Color(0xFF2531A6), Color(0xFF171B62)]
              : const [Color(0xFF7391FF), Color(0xFF5A7CFA), Color(0xFF4A69E8)],
          const [0, .5, 1],
        ),
    );
  for (var row = 0; row < 4; row++) {
    final rail = RRect.fromLTRBR(
      -560,
      -186 + 124.0 * row - 38,
      360,
      -186 + 124.0 * row + 38,
      const Radius.circular(10),
    );
    c
      ..drawRRect(
        rail.shift(const Offset(0, 3)),
        f.p..color = const Color(0xFF7E9AFF),
      )
      ..drawRRect(rail, f.p..color = f.dark ? _night : const Color(0xFF22348F));
  }
  for (final x in [-815.0, -510.0, 605.0]) {
    for (final y in [-295.0, 295.0]) {
      c
        ..drawCircle(Offset(x, y + 3), 13, f.p..color = _ink)
        ..drawCircle(Offset(x, y), 12, f.p..color = const Color(0xFF8FB0FF));
    }
  }
});
