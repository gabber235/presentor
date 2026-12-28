part of "heist.dart";

final _print = _Move("print", .12, .5, Curves.easeInOutCubic);
final _develop = _Move("develop", .2, .75, Curves.easeInOutCubic);
final _send = _Move("send", .95, .7, Curves.easeInQuad);
final _pencilIn = _Move("pencil in", 1.35, .5, Curves.easeOutCubic);
final _write = _Move("write", 1.85, 1.15, Curves.easeInOut);
final _land = _Move("screenshot lands", 3.35, .27, Curves.easeInQuad);
final _bounce = _Move("bounce", 3.62, 1.5);
final _flap = _Move("flap falls", 4.85, .32, Curves.easeInCubic);
final _pinched = _Move("flap on the pencil", 5.17, 1.1);
final _rollOff = _Move("pencil rolls off", 6.55, .8, Curves.easeInCubic);
final _pin = _Move("pin", 7.65, .13, Curves.easeInCubic);
final _pinned = _Move("pinned", 7.78, .7);

final _crewShots = [
  _Shot(
    "print",
    9,
    "Michel Sassano was about to email his friend Clément Storck. Clément’s screenshot got there first.",
    [
      _print,
      _develop,
      _send,
      _pencilIn,
      _write,
      _land,
      _bounce,
      _flap,
      _pinched,
      _rollOff,
      _pin,
      _pinned,
    ],
  ),
];

class _Crew extends _Scene {
  const _Crew();

  @override
  String get id => "crew";

  @override
  List<_Shot> get shots => _crewShots;

  @override
  void paint(_Frame frame) => frame.crew();
}

/// The screenshot around its own middle.
const _photo = Rect.fromLTRB(-400, -250, 400, 250);

/// The envelope around its own middle. Its flap hinges on the upper edge.
const _letter = Rect.fromLTRB(-655, -386, 655, 386);

extension _CrewDesk on _Frame {
  static const _filled = _Pose(960, 560, zoom: 2.55);
  static const _landed = _Pose(1330, 690, zoom: 1.02, roll: .2, pitch: .1);

  void crew() {
    if (this(_send) > 0) {
      desk();
      envelope();
      _screenshot();
      return;
    }
    final developed = this(_develop);
    final opening = after(_openingShots)
      ..broadcast()
      .._depth(developed);
    _screenshot();
    opening._depth(1 - developed);
  }

  /// The strip becomes a photograph, fills the picture, goes off to the
  /// right with somebody else and comes back from there on another desk.
  void _screenshot() {
    final develop = this(_develop);
    final land = this(_land);
    if (land > 0) {
      final hit = _jolt(_bounce, 34);
      final pose = _Pose(
        2700 - 480 * land,
        420 + 130 * land,
        zoom: 1.35 - .1 * land,
        roll: .75,
      ).towards(_landed, land).matrix..translateByDouble(0, 0, 60 * hit, 1);
      if (land == 1) {
        within(_landed.matrix, () {
          shadow(RRect.fromRectXY(_photo, 4, 4), 26 + 60 * hit.abs());
        });
      }
      photo(pose, tiles: 0, named: true);
      if (this(_pin) > 0) pushpin(pose, this(_pin), this(_pinned));
      return;
    }
    if (this(_send) == 1) return;
    final from = after(_openingShots)._stripPlane
      ..scaleByDouble(13 * 41 / 700, 13 * 41 / 700, 13 * 41 / 700, 1)
      ..translateByDouble(350, 77 + 60, 0, 1);
    final to = _filled
        .towards(
          const _Pose(3900, 260, zoom: 2.2, roll: .5, yaw: -.5),
          this(_send),
        )
        .matrix;
    final pose = from.towards(to, develop);
    photo(pose, tiles: 1 - this(_print), developed: develop);
  }

  /// A screenshot of the strip on a white card, with who sent it.
  void photo(
    Matrix4 pose, {
    required double tiles,
    double developed = 1,
    bool named = false,
  }) {
    final card = RRect.fromRectXY(_photo, 6, 6);
    if (developed > .02) {
      final grown = RRect.fromRectXY(
        Rect.lerp(
          const Rect.fromLTWH(-350, -137, 700, 154),
          _photo,
          developed,
        )!,
        6 * developed,
        6 * developed,
      );
      sides(pose, grown, 10, const Color(0xFFD9DEEF), glow: .5);
      within(pose, () {
        c
          ..drawRRect(grown, p..color = _white)
          ..save()
          ..clipRRect(grown);
        const print = Rect.fromLTRB(-376, -226, 376, 106);
        fill(
          print,
          print.topLeft,
          print.bottomRight,
          const [Color(0xFF4470FF), Color(0xFF2B2FA8), _ink],
          const [0, .5, 1],
        );
        if (named) {
          words("Clément Storck", 86, _ink, 0, 176, italic: true);
        }
        c.restore();
      });
    }
    evidence(
      pose.moved(-350, -137),
      700 / 41,
      thick: 15.8 * tiles,
      rise: (x, y) => 17 * tiles,
    );
    if (developed < 1) return;
    within(pose, () {
      c.clipRRect(card);
      fill(
        _photo,
        _photo.topLeft,
        const Offset(120, 250),
        const [Color(0x00FFFFFF), Color(0x33FFFFFF), Color(0x00FFFFFF)],
        const [.3, .42, .43],
      );
    });
  }

  /// A push pin through the upper right of a photograph, [down] into it.
  void pushpin(Matrix4 photo, double down, double settled) {
    final sink = 1 - down + .12 * sin(settled * 18) * exp(-5 * settled);
    final foot = photo.moved(318, -196);
    within(foot, () {
      shadow(
        RRect.fromRectXY(const Rect.fromLTRB(-30, -30, 30, 30), 30, 30),
        44 + 300 * sink,
        strength: down,
      );
    });
    for (final (z, height, r, color) in [
      (26.0 + 1150 * sink, 16.0, 40.0, const Color(0xFFE0401C)),
      (60.0 + 1150 * sink, 34.0, 26.0, _red),
      (76.0 + 1150 * sink, 16.0, 38.0, _red),
    ]) {
      final disc = RRect.fromRectXY(
        Rect.fromCircle(center: Offset.zero, radius: r),
        r,
        r,
      );
      sides(foot.moved(0, 0, z), disc, height, color, glow: .3);
      within(foot.moved(0, 0, z), () => c.drawRRect(disc, p..color = color));
    }
    within(
      foot.moved(0, 0, 76 + 1150 * sink),
      () => c.drawCircle(
        const Offset(-12, -13),
        12,
        p..color = const Color(0xFFFFC3A8),
      ),
    );
  }

  double _jolt(_Move move, double pace) {
    final t = this(move);
    return t == 0 || t == 1 ? 0 : sin(t * pace) * exp(-6 * t);
  }

  void desk() => c.drawImage(_deskTop[dark], Offset.zero, p..color = _white);

  Matrix4 get _envelopePlane {
    final hit = _jolt(_bounce, 30);
    return _Pose(
      690 - 8 * hit,
      640 + 12 * hit,
      zoom: .98 - .012 * hit,
      roll: -.13 - .012 * hit,
      pitch: .36,
      yaw: .06,
    ).matrix;
  }

  void envelope() {
    final plane = _envelopePlane;
    final flap =
        -2.42 * this(_flap) -
        .16 * _jolt(_pinched, 26) -
        .56 * this(_rollOff) * this(_flap);
    final body = RRect.fromRectXY(_letter, 10, 10);
    within(plane, () => shadow(body, 46));
    _flapOf(plane, flap, behind: true);
    sides(plane, body, 14, const Color(0xFFF09A22), glow: .4);
    within(plane, () {
      c.drawRRect(body, p..color = const Color(0xFF1A2266));
      _innerPaper(_pageRaised);
    });
    within(plane, _pocket);
    _pencilWrites(plane);
    _flapOf(plane, flap, behind: false);
  }

  /// How far the letter sticks out, until the screenshot knocks it in.
  double get _pageRaised => -230 * (1 - min(1, this(_bounce) * 12));

  void _innerPaper(double raised) {
    final page = Rect.fromLTRB(-600, -346 + raised, 600, 330);
    c.drawRect(page, p..color = _paper);
    for (var i = 0; i < 22; i++) {
      c.drawRect(
        Rect.fromLTWH(-566 + 52.0 * i, page.top + 22, 20, 20),
        p..color = _night,
      );
    }
    words("Michel Sassano", 92, _ink, -540, page.top + 118, from: 0);
    c.drawLine(
      Offset(-540, page.top + 190),
      Offset(540, page.top + 190),
      p
        ..color = const Color(0xFFB4B2BE)
        ..strokeWidth = 4,
    );
    if (this(_write) == 0) return;
    final ink = _writtenC;
    final metric = ink.computeMetrics().first;
    c.drawPath(
      metric
          .extractPath(0, metric.length * this(_write))
          .shift(Offset(-70, page.top + 300)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 17
        ..color = _blue,
    );
  }

  /// The one letter Michel got to.
  static final _writtenC = Path()
    ..addArc(
      Rect.fromCircle(center: Offset.zero, radius: 58),
      -.7,
      -2 * pi + 1.5,
    );

  void _pocket() {
    final front = Path()
      ..moveTo(-655, -386)
      ..lineTo(-30, 118)
      ..quadraticBezierTo(0, 138, 30, 118)
      ..lineTo(655, -386)
      ..lineTo(655, 386)
      ..lineTo(-655, 386)
      ..close();
    c
      ..drawPath(
        front.shift(const Offset(6, 13)),
        Paint()
          ..color = _night.withValues(alpha: .34)
          ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 11),
      )
      ..drawPath(
        front,
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(-500, -200),
            const Offset(420, 380),
            const [Color(0xFFFFCE55), _sun, Color(0xFFF7941F)],
            const [0, .45, 1],
          ),
      )
      ..drawPath(
        Path()
          ..moveTo(-655, 386)
          ..lineTo(-24, -10)
          ..quadraticBezierTo(0, -22, 24, -10)
          ..lineTo(655, 386)
          ..close(),
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(-200, -20),
            const Offset(160, 386),
            const [Color(0xFFFFDB80), Color(0xFFFFB52E)],
          ),
      )
      ..drawPath(
        Path()
          ..moveTo(-655, 386)
          ..lineTo(-24, -10)
          ..quadraticBezierTo(0, -22, 24, -10)
          ..lineTo(655, 386),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = const Color(0xAAFFF0C0),
      );
  }

  /// The flap at [angle] around the upper edge: open at 0, shut at minus pi.
  void _flapOf(Matrix4 plane, double angle, {required bool behind}) {
    if ((angle > -pi / 2) != behind) return;
    final hinge = plane.moved(0, -386)..rotateX(angle);
    final flap = Path()
      ..moveTo(-655, 0)
      ..lineTo(-40, -440)
      ..quadraticBezierTo(0, -466, 40, -440)
      ..lineTo(655, 0)
      ..close();
    if (!behind) {
      final cast = plane.moved(0, -386)
        ..rotateX(-pi + .001)
        ..scaleByDouble(1, .78 + .2 * sin(angle), 1, 1);
      within(
        cast,
        () => c.drawPath(
          flap.shift(const Offset(24, -34)),
          Paint()
            ..color = const Color(0x8803041C)
            ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 22),
        ),
      );
    }
    within(hinge, () {
      c.drawPath(
        flap,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset.zero,
            const Offset(60, -450),
            behind
                ? const [Color(0xFF2C36A8), Color(0xFF4668FF)]
                : const [Color(0xFFF9A126), Color(0xFFFFDD85)],
          ),
      );
      if (!behind) return;
      c
        ..save()
        ..clipPath(flap);
      for (var i = -14; i < 14; i++) {
        c.drawRect(
          Rect.fromLTWH(i * 50, -470, 10, 470),
          p..color = const Color(0x3BA9C4FF),
        );
      }
      c.restore();
    });
  }

  void _pencilWrites(Matrix4 plane) {
    final enter = this(_pencilIn);
    if (enter == 0 || this(_rollOff) == 1) return;
    final write = this(_write);
    final off = this(_rollOff);
    final metric = _writtenC.computeMetrics().first;
    final tip = metric.getTangentForOffset(metric.length * write)!.position;
    final landed = min(1.0, this(_bounce) * 12);
    final at =
        Offset(-70, -346 + _pageRaised + 300) +
        tip +
        Offset(620, -260) * (1 - enter) +
        Offset(-900, 900) * off;
    final hop = 150 * _jolt(_bounce, 13).abs() + 20 * landed;
    final pose = plane.moved(at.dx, at.dy, hop)
      ..rotateZ(-.4 + .25 * _jolt(_bounce, 15) - 1.9 * off)
      ..scaleByDouble(.86, .86, .86, 1);
    within(
      plane.moved(at.dx + 14 + hop * .4, at.dy + 26 + hop * .5)
        ..rotateZ(-.4 + .25 * _jolt(_bounce, 15) - 1.9 * off)
        ..scaleByDouble(.86, .86, .86, 1),
      () => c.drawRect(
        const Rect.fromLTRB(30, -34, 1080, 40),
        Paint()
          ..color = const Color(0x8003051E)
          ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 13),
      ),
    );
    within(pose, () => pencil(turned: off * 9));
  }

  /// A six sided pencil with its point in the corner of the plane.
  void pencil({double turned = 0}) {
    c
      ..drawPath(
        Path()
          ..lineTo(139, -41)
          ..lineTo(139, 41)
          ..close(),
        p..color = const Color(0xFFFFE2AF),
      )
      ..drawPath(
        Path()
          ..lineTo(139, 6)
          ..lineTo(139, 41)
          ..close(),
        p..color = const Color(0xFFCA7D45),
      )
      ..drawPath(
        Path()
          ..lineTo(43, -13)
          ..lineTo(43, 13)
          ..close(),
        p..color = _night,
      );
    const facets = [Color(0xFFFFE28E), _sun, Color(0xFFF2762A)];
    final shift = turned % 1;
    for (var i = -1; i < 3; i++) {
      final top = -41 + 27.4 * (i + shift);
      c.drawRect(
        Rect.fromLTRB(138, max(-41, top), 1010, min(41, top + 28)),
        p..color = facets[(i + 3 - turned.floor()) % 3],
      );
    }
    for (final x in [173.0, 197.0]) {
      c.drawRect(Rect.fromLTWH(x, -41, 11, 82), p..color = _ink);
    }
    const ferrule = Rect.fromLTRB(936, -41, 1018, 41);
    fill(
      ferrule,
      ferrule.topLeft,
      ferrule.bottomLeft,
      const [_mint, _paper, _blue, _ink],
      const [0, .32, .55, 1],
    );
    c.drawRRect(
      RRect.fromRectAndCorners(
        const Rect.fromLTRB(1018, -41, 1096, 41),
        topRight: const Radius.circular(24),
        bottomRight: const Radius.circular(24),
      ),
      p..color = _red,
    );
  }
}

/// The desk of the crew: a window beside it, light across it.
final _deskTop = _Kept(1920, 1080, (f) {
  final c = f.c
    ..drawPaint(
      Paint()
        ..shader = ui.Gradient.radial(
          const Offset(520, 330),
          1650,
          f.dark
              ? const [
                  Color(0xFF3F55B8),
                  Color(0xFF2A2C80),
                  Color(0xFF14143F),
                  Color(0xFF080922),
                ]
              : const [
                  Color(0xFFFFFDF6),
                  Color(0xFFF3F2EE),
                  Color(0xFFDFE7F8),
                  Color(0xFFB9C8EE),
                ],
          const [0, .36, .74, 1],
        ),
    );
  if (!f.dark) f.draftingLines(0);
  if (f.dark) {
    for (var i = 0; i < 17; i++) {
      c.drawLine(
        Offset(-60, 40 + i * 84),
        Offset(1980, -150 + i * 84),
        f.p
          ..strokeWidth = 3
          ..color = const Color(0x2E070A30),
      );
    }
  }
  c
    ..save()
    ..skew(-.62, 0);
  for (final (x, width) in [(330.0, 330.0), (720.0, 330.0), (1640.0, 90.0)]) {
    c.drawRect(
      Rect.fromLTWH(x, -20, width, 1140),
      f.p..color = f.dark ? const Color(0x1C8FC4FF) : const Color(0x96FFFFFF),
    );
  }
  c.restore();
});
