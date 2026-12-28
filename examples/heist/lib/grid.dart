part of "heist.dart";

final _lightRises = _Move("light rises", 0, .8, Curves.easeInOutCubic);
final _lensDown = _Move("lens down", .7, 1, Curves.easeOutBack);
final _lensOver = _Move("lens over", 1.7, 1.45, Curves.easeInOutSine);
final _lensUp = _Move("lens up", 3.2, .5, Curves.easeInBack);
final _heavy = _Move("heavy equipment", 3.7, 1.05, Curves.easeInQuart);
final _thud = _Move("thud", 4.75, .55);
final _tap = _Move("tap", .5, .18);
final _opened = _Move("spreadsheet", .6, .02);
final _nextCell = _Move("next cell", 1.3, .02);
final _whole = _Move("whole sheet", 0, .95, Curves.easeInOutCubic);
final _known = _Move("known squares", .4, 1.35);
final _place = _Move("strip into the sheet", 1.25, .55, Curves.easeInCubic);
final _placed = _Move("strip placed", 1.8, .6);
final _down = _Move("down to the cells", 2.05, 1.7, Curves.easeInOutCubic);

final _gridShots = [
  _Shot(
    "lens",
    5.3,
    "Even cleaned up, the picture won’t scan. So they bring in the heavy equipment.",
    [_lightRises, _lensDown, _lensOver, _lensUp, _heavy, _thud],
  ),
  _Shot("tap", 1.9, "A Google spreadsheet.", [_tap, _opened, _nextCell]),
  _Shot(
    "place",
    3.8,
    "They draw in what they can trust. Your strip. Scraps from the top and left.",
    [_whole, _known, _place, _placed, _down],
  ),
];

class _Grid extends _Scene {
  const _Grid();

  @override
  String get id => "grid";

  @override
  List<_Shot> get shots => _gridShots;

  @override
  void paint(_Frame frame) => frame.grid();
}

/// The side of a square of the code on the board, and on our own sheet.
const _unit = 20.0;

extension _Workbench on _Frame {
  static const _overDesk = _Pose(930, 560, zoom: .92, roll: -.09, pitch: .42);
  static const _corner = _Pose(1866, 1866, zoom: 4.3);
  static const _wholeSheet = _Pose(984, 556, zoom: 1.14);
  static const _low = _Pose(
    1010,
    470,
    zoom: 1.75,
    roll: -.12,
    pitch: .84,
    yaw: .2,
  );

  void grid() {
    if (this(_opened) == 1) {
      spreadsheet();
      return;
    }
    if (this(_heavy) < 1) {
      final rises = this(_lightRises);
      if (rises < 1) after(_drawerShots).drawer();
      if (rises == 0) return;
      final slot = Rect.lerp(
        const Rect.fromLTRB(-20, 200, 1940, 200),
        const Rect.fromLTRB(-20, -60, 1940, 1140),
        rises,
      )!;
      c
        ..save()
        ..clipRect(slot);
      _examine();
      c.restore();
      _edgesOfLight(slot, min(1 - rises, 40 * rises));
    }
    _press();
  }

  void _edgesOfLight(Rect slot, double bright) {
    if (bright <= 0) return;
    for (final y in [slot.top, slot.bottom]) {
      fill(
        Rect.fromLTRB(0, y - 90, 1920, y + 90),
        Offset(0, y - 90),
        Offset(0, y + 90),
        [
          const Color(0x00FFC45A),
          const Color(0xFFFFF0C4).withValues(alpha: min(1, bright * 1.6)),
          const Color(0x00FFC45A),
        ],
        const [0, .5, 1],
      );
    }
  }

  /// The picture on the desk, and a lens that makes it lovely and no use.
  void _examine() {
    desk();
    final plane = _overDesk.matrix;
    within(plane, () {
      final page = Rect.fromCenter(
        center: const Offset(-322, 52),
        width: 1692,
        height: 1261,
      );
      shadow(RRect.fromRectXY(page.deflate(8), 3, 3), 16);
      _softPageAt(page);
    });
    photo(
      plane.moved(720, 372)
        ..rotateZ(.12)
        ..scaleByDouble(.62, .62, .62, 1),
      tiles: 0,
      named: true,
    );
    if (this(_lensDown) > 0 && this(_lensUp) < 1) _lens(plane);
  }

  void _softPageAt(Rect page) => c.drawImageRect(
    _softPage[dark],
    const Rect.fromLTWH(0, 0, 2200, 1640),
    page,
    Paint()..filterQuality = FilterQuality.medium,
  );

  void _lens(Matrix4 plane) {
    final away = 1 - this(_lensDown) + this(_lensUp);
    final over = this(_lensOver);
    final spot = Offset(
      110 - 250 * over + 60 * sin(over * 5) + 900 * away,
      -130 + 190 * over - 700 * away,
    );
    const glass = 196.0;
    final hover = 150 + 340 * away;
    within(plane.moved(spot.dx, spot.dy), () {
      shadow(
        RRect.fromRectXY(
          Rect.fromCircle(center: Offset.zero, radius: glass + 24),
          glass + 24,
          glass + 24,
        ),
        hover * .55,
        strength: .8,
      );
    });
    final top = plane.moved(spot.dx, spot.dy, hover);
    within(top, () {
      c
        ..save()
        ..clipPath(
          Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: glass)),
        );
      _softPageAt(
        Rect.fromCenter(
          center: (const Offset(-322, 52) - spot) * 1.9,
          width: 1692 * 1.9,
          height: 1261 * 1.9,
        ),
      );
      c.drawPaint(
        Paint()
          ..shader = ImageShader(
            _fibres[dark],
            TileMode.repeated,
            TileMode.repeated,
            (Matrix4.translationValues(
              -spot.dx * 1.9,
              -spot.dy * 1.9,
              0,
            )..scaleByDouble(.7, .7, 1, 1)).storage,
          ),
      );
      _gleamOfTheLens(glass);
      c.restore();
    });
    _rimOfTheLens(top, glass);
  }

  void _gleamOfTheLens(double glass) {
    final area = Rect.fromCircle(center: Offset.zero, radius: glass);
    c
      ..drawOval(
        area,
        Paint()
          ..shader = ui.Gradient.radial(
            const Offset(-40, -60),
            glass * 1.25,
            const [Color(0x2EFFFFFF), Color(0x00FFFFFF), Color(0x66123070)],
            const [0, .6, 1],
          ),
      )
      ..drawArc(
        area.deflate(26),
        3.5,
        1,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 17
          ..strokeCap = StrokeCap.round
          ..color = const Color(0x99FFFFFF),
      );
  }

  void _rimOfTheLens(Matrix4 top, double glass) {
    final handle = top.clone()..rotateZ(.82);
    final grip = RRect.fromLTRBR(
      glass + 14,
      -32,
      glass + 420,
      32,
      const Radius.circular(30),
    );
    sides(handle, grip, 46, const Color(0xFFC9402A), glow: .3);
    within(handle, () {
      c.drawRRect(
        grip,
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(0, -32),
            const Offset(0, 32),
            const [_paper, _sun, _red],
            const [0, .3, 1],
          ),
      );
    });
    final outer = RRect.fromRectXY(
      Rect.fromCircle(center: Offset.zero, radius: glass + 24),
      glass + 24,
      glass + 24,
    );
    sides(top, outer, 34, const Color(0xFF3E5CF0));
    within(top, () {
      c.drawCircle(
        Offset.zero,
        glass + 12,
        _brushed(this)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 25,
      );
    });
  }

  /// The heavy equipment comes down. It has one key.
  void _press() {
    final falls = this(_heavy);
    if (falls == 0) return;
    final thud = this(_thud);
    final shake = thud == 0 || thud == 1
        ? 0.0
        : 15 * sin(thud * 38) * exp(-5 * thud);
    if (falls < 1) {
      c.drawRect(
        const Rect.fromLTWH(0, 0, 1920, 1080),
        p..color = _night.withValues(alpha: .55 * falls),
      );
    }
    final plate = _Pose(
      960,
      540 - 1290 * (1 - falls) + shake,
      pitch: -.02,
    ).matrix;
    final face = RRect.fromLTRBR(
      -1120,
      -720,
      1120,
      640,
      const Radius.circular(60),
    );
    within(plate, () {
      shadow(face, 90 * (1 - falls));
      c.drawImageRect(
        _machine[dark],
        const Rect.fromLTWH(0, 0, 2240, 1360),
        face.outerRect,
        Paint()..filterQuality = FilterQuality.medium,
      );
    });
    sides(plate, face, 260 * (1 - falls), const Color(0xFF3553D8));
    _key(plate);
  }

  void _key(Matrix4 plate) {
    final down = sin(pi * this(_tap)).clamp(0.0, 1.0);
    final cap = RRect.fromLTRBR(-66, -66, 66, 66, const Radius.circular(20));
    within(plate, () => shadow(cap, 40 - 34 * down));
    final top = plate.moved(0, 0, 46 - 40 * down);
    sides(top, cap, 46 - 40 * down, const Color(0xFFB9BFD8), glow: .4);
    within(top, () {
      c
        ..drawRRect(cap, p..color = const Color(0xFFF2F4FB))
        ..drawRRect(
          cap.deflate(9),
          Paint()
            ..shader = ui.Gradient.linear(
              const Offset(0, -57),
              const Offset(0, 57),
              const [Color(0xFFDDE2F0), _white],
            ),
        )
        ..drawPath(
          Path()
            ..moveTo(26, -22)
            ..lineTo(26, 10)
            ..lineTo(-24, 10)
            ..moveTo(-8, -7)
            ..lineTo(-26, 10)
            ..lineTo(-8, 27),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 9
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..color = _ink,
        );
    });
  }

  /// A spreadsheet. Nothing about it moves but its cursor, until the crew
  /// starts to fill it in and the light of the vault comes back.
  void spreadsheet() {
    final low = this(_down);
    final pose = _corner.towards(_wholeSheet, this(_whole)).towards(_low, low);
    final hit = this(_placed) > 0 && this(_placed) < 1
        ? 7 * sin(this(_placed) * 30) * exp(-6 * this(_placed))
        : 0.0;
    final plane = pose.matrix..translateByDouble(0, 0, hit, 1);
    if (this(_whole) > 0) desk();
    workbook(plane, low);
    _knownSquares(plane, low, smooth: low == 0 || low == 1);
  }

  void workbook(Matrix4 plane, double low) {
    final deep = Curves.easeInOut.transform(
      ((this(_whole) - .3) / .7).clamp(0, 1),
    );
    const head = 24.0;
    final sheetArea = Rect.fromLTRB(-410 - head, -410 - head, 410, 410);
    if (this(_whole) > 0) {
      final slab = RRect.fromRectXY(sheetArea, 1, 1);
      within(plane, () => shadow(slab, 30 * deep));
      sides(plane, slab, 16 * deep, const Color(0xFF5E78E8), glow: .3);
    }
    within(plane, () {
      final ground = dark ? const Color(0xFF26319B) : const Color(0xFFD3DEFA);
      final line = dark ? const Color(0xFF5F79EA) : const Color(0xFF9AAEE6);
      c
        ..drawRect(sheetArea, p..color = Color.lerp(_white, ground, deep)!)
        ..drawRect(
          Rect.fromLTRB(-410 - head, -410 - head, 410, -410),
          p..color = Color.lerp(const Color(0xFFF0F2F6), _mint, deep)!,
        )
        ..drawRect(
          Rect.fromLTRB(-410 - head, -410 - head, -410, 410),
          p..color = Color.lerp(const Color(0xFFF0F2F6), _mint, deep)!,
        );
      c.drawPoints(
        ui.PointMode.lines,
        [
          for (var at = -410.0; at <= 410; at += _unit) ...[
            Offset(at, -410 - head),
            Offset(at, 410),
            Offset(-410 - head, at),
            Offset(410, at),
          ],
        ],
        Paint()
          ..strokeWidth = .45 + .25 * deep
          ..color = Color.lerp(const Color(0xFFCDD3DD), line, deep)!,
      );
      _headings(this(_whole) == 0 ? 23 : 41, low);
      if (deep < 1) _cursor();
    });
  }

  void _headings(int count, double low) {
    if (low >= 1) return;
    for (var i = 0; i < count; i++) {
      final at = -400 + _unit * i;
      final column = i < 26
          ? String.fromCharCode(65 + i)
          : "A${String.fromCharCode(39 + i)}";
      const ink = Color(0xFF3C4460);
      words(column, 10, ink, at, -422, weight: 500);
      words("${i + 1}", 9.5, ink, -422, at, number: true, weight: 500);
    }
  }

  void _cursor() {
    final cell = this(_nextCell) == 1 ? 2.0 : 1.0;
    final area = Rect.fromLTWH(-410 + _unit * cell, -390, _unit, _unit);
    c
      ..drawRect(
        area,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3
          ..color = _blue,
      )
      ..drawRect(
        Rect.fromCenter(center: area.bottomRight, width: 4.2, height: 4.2),
        p..color = _white,
      )
      ..drawRect(
        Rect.fromCenter(center: area.bottomRight, width: 3.2, height: 3.2),
        p..color = _blue,
      );
  }

  /// What they can trust goes in along the top and the left. The strip of
  /// the audience goes in at the bottom.
  void _knownSquares(Matrix4 plane, double low, {required bool smooth}) {
    final known = this(_known);
    if (known == 0) return;
    bool shown(int x, int y) {
      final far = y < 9 ? x + y * .4 : y + x * .4;
      return (x < 9 || y < 9) && y < 32 && known * 47 > far;
    }

    final paper = Path();
    final ink = [for (var y = 0; y < 32; y++) Int8List(41)];
    for (var y = 0; y < 32; y++) {
      for (var x = 0; x < 41; x++) {
        if (!shown(x, y)) continue;
        paper.addRect(
          Rect.fromLTWH(-410 + _unit * x, -410 + _unit * y, _unit, _unit),
        );
        ink[y][x] = _Wallet.printed[y][x];
      }
    }
    within(plane, () => c.drawPath(paper, p..color = _paper));
    tiles(
      plane.moved(-410, -410),
      _unit,
      ink,
      (x, y) => 15 * low,
      rim: low,
      smooth: smooth,
    );
    final place = this(_place);
    if (place == 0) return;
    evidence(
      plane.moved(
        -410 + 1100 * (1 - place),
        230 + 160 * (1 - place),
        6 + 260 * (1 - place),
      )..rotateZ(.2 * (1 - place)),
      _unit,
      thick: 6,
      rise: (x, y) => 15 * max(low, 1 - place),
      smooth: smooth,
    );
  }
}

/// The grain of the paper, wonderfully crisp and no help at all.
final _fibres = _Kept(512, 512, (f) {
  final chance = Random(12);
  for (var i = 0; i < 620; i++) {
    final at = Offset(chance.nextDouble() * 512, chance.nextDouble() * 512);
    final way = chance.nextDouble() * 2 * pi;
    final long = 9 + chance.nextDouble() * 34;
    f.c.drawPath(
      Path()
        ..moveTo(at.dx, at.dy)
        ..quadraticBezierTo(
          at.dx + cos(way + .5) * long * .5,
          at.dy + sin(way + .5) * long * .5,
          at.dx + cos(way) * long,
          at.dy + sin(way) * long,
        ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = i.isEven ? const Color(0x4D5A4020) : const Color(0x73FFFFFF),
    );
  }
});

final _machine = _Kept(2240, 1360, (f) {
  final c = f.c..translate(1120, 720);
  final face = RRect.fromLTRBR(
    -1120,
    -720,
    1120,
    640,
    const Radius.circular(60),
  );
  c
    ..drawRRect(face, f.p..color = f.dark ? const Color(0xFF8FB2FF) : _core)
    ..drawRRect(
      face.deflate(8),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(-900, -700),
          const Offset(900, 640),
          f.dark
              ? const [
                  Color(0xFF4E77FB),
                  _blue,
                  Color(0xFF262ACA),
                  Color(0xFF181259),
                ]
              : const [
                  Color(0xFF6B8CFF),
                  Color(0xFF4C70FF),
                  Color(0xFF3E62F5),
                  Color(0xFF3553DD),
                ],
          const [0, .35, .7, 1],
        ),
    )
    ..save()
    ..clipRect(const Rect.fromLTRB(-1112, 540, 1112, 632));
  for (var i = -13; i < 14; i++) {
    c.drawPath(
      Path()..addPolygon([
        Offset(i * 90, 632),
        Offset(i * 90 + 45, 632),
        Offset(i * 90 + 115, 540),
        Offset(i * 90 + 70, 540),
      ], true),
      f.p..color = _sun,
    );
  }
  c.restore();
  for (var i = -5; i < 6; i++) {
    for (final y in [-440.0, 470.0]) {
      c
        ..drawCircle(Offset(i * 190, y + 7), 27, f.p..color = _ink)
        ..drawCircle(
          Offset(i * 190, y),
          25,
          f.p..color = const Color(0xFF86A9FF),
        )
        ..drawCircle(
          Offset(i * 190 - 7, y - 8),
          8,
          f.p..color = const Color(0xFFD3E1FF),
        );
    }
  }
  final well = RRect.fromLTRBR(-116, -116, 116, 116, const Radius.circular(40));
  c
    ..drawRRect(
      well.shift(const Offset(0, 6)),
      f.p..color = const Color(0xFF8AA5FF),
    )
    ..drawRRect(well, f.p..color = const Color(0xFF141A60));
});
