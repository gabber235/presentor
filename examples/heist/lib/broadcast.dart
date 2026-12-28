part of "heist.dart";

final _retreat = _Move("retreat", .1, 1.75, Curves.easeInOutCubicEmphasized);
final _ident = _Move("station", 1.42, .22, Curves.easeOutExpo);
final _toss = _Move("toss", 1.85, .75, Curves.easeOutBack);
final _firstTo = _Move("first to", 2.1, .3, Curves.easeOutCubic);
final _scan = _Move("scan", 2.62, .34, Curves.easeOutBack);
final _keepsIt = _Move("keeps it", 3.16, .3, Curves.easeOutCubic);
final _clear = _Move("clear", 5, .42, Curves.easeInCubic);
final _center = _Move("center", 5.1, .8, Curves.easeInOutCubic);
final _lean = _Move("lean", 5.2, 1.3, Curves.easeInOutCubic);
final _aim = _Move("aim", 5.75, .38, Curves.easeOutBack);
final _hunt = _Move("focus", 6.25, 2.1);
final _refuse = _Move("refuse", 8.4, .26, Curves.easeOutBack);
final _drop = _Move("brackets drop", 9.15, .8);

final _offerShot = _Shot(
  "offer",
  10,
  "France 2. Roger Ver offers the money to the first viewer who can scan the code on his paper wallet.",
  [
    _retreat,
    _ident,
    _toss,
    _firstTo,
    _scan,
    _keepsIt,
    _clear,
    _center,
    _lean,
    _aim,
    _hunt,
    _refuse,
    _drop,
  ],
);

final _sitBack = _Move("sit back", 0, 1.2, Curves.easeInOutCubic);
final _keptA = _Move("kept a", 1, .3, Curves.easeOutCubic);
final _copy = _Move("copy", 1.3, .34, Curves.easeOutBack);
final _profile = _Move("profile", .55, 1.05, Curves.easeInOutCubic);
final _part = _Move("two layers part", 1.6, 1.05, Curves.easeInOutSine);
final _slap = _Move("layers slap shut", 2.75, .11, Curves.easeInCubic);
final _relent = _Move("only the corner", 3, .55, Curves.easeInOutCubic);
final _fall = _Move("corner drops", 3.5, .85);
final _over = _Move("programme over", 4.4, .05);
final _quote = _Move("quote", 4.62, .5);
final _signed = _Move("signed", 5.3, .2, Curves.easeOutCubic);
final _erase = _Move("deleted", 7.1, .85, Curves.easeInQuad);

final _copyShot = _Shot(
  "copy",
  8.4,
  "France 2 blurred it. Viewers asked Ver for his copy. His answer? “I deleted it.”",
  [
    _sitBack,
    _keptA,
    _copy,
    _profile,
    _part,
    _slap,
    _relent,
    _fall,
    _over,
    _quote,
    _signed,
    _erase,
  ],
);

final _tipUp = _Move("rewind key", .05, .4, Curves.easeOutBack);
final _rewind = _Move("rewind", .6, 1.5, Curves.easeInOutQuad);
final _rise = _Move("remote", 1.05, .95, Curves.easeOutQuart);
final _findOne = _Move("find one", 2.35, .3, Curves.easeOutCubic);
final _sharp = _Move("sharp", 2.75, .34, Curves.easeOutBack);
final _squareWord = _Move("square", 3.15, .3, Curves.easeOutCubic);
final _nudge = _Move("stop key", 4.2, .5);

final _remoteShot = _Shot(
  "remote",
  6.6,
  "You’ve got the replay. If you see even one sharp black square, yell “Stop!”",
  [_tipUp, _rewind, _rise, _findOne, _sharp, _squareWord, _nudge],
);

final _dismiss = _Move("dismiss", 0, .4, Curves.easeInCubic);
final _approach = _Move("approach", .15, 1.2, Curves.easeInOutCubic);
final _play = _Move("play", 1.42, 3.3);
final _brake = _Move("brake", 4.5, .33, Curves.easeOutQuad);

final _watchShot = _Shot("watch", 5, "Ready? Yell “Stop!” when you see it.", [
  _dismiss,
  _approach,
  _play,
  _brake,
], opens: (ref) => ref.set(_held, null));

final _jogs = [
  _Move("jog one", .3, .42, Curves.easeInOut),
  _Move("jog two", 1.05, .6, Curves.easeInOut),
];
final _found = _Move("found", 1.9, 1.05, Curves.easeInOutCubic);

final _jogShot = _Shot("rewind", 3, "Back a touch. There.", [..._jogs, _found]);

/// Where the tape is when the strip is sharp.
const _spot = .71;

/// Where the presenter stopped the tape, or null while it runs.
final _held = Signal<double?>.constant(null, debugLabel: "held tape");

typedef _Sheet = ({_Pose pose, double slip});

extension _Broadcast on _Frame {
  static const _full = _Pose(960, 540);
  static const _room = _Pose(
    800,
    566,
    zoom: .66,
    roll: -.028,
    pitch: -.13,
    yaw: .2,
  );
  static const _lent = _Pose(
    842,
    556,
    zoom: .8,
    roll: -.012,
    pitch: -.09,
    yaw: .1,
  );
  static const _tapeView = _Pose(800, 545, zoom: .9, pitch: -.05, yaw: .06);
  static const _offered = _Pose(352, 6, zoom: .8, roll: .075, yaw: .08);
  static const _tested = _Pose(-40, 6, zoom: .98, roll: -.012);

  _Pose get _set => _full
      .towards(_room, this(_retreat))
      .towards(_lent, this(_lean))
      .towards(_room, this(_sitBack))
      .towards(_tapeView, this(_approach))
      .towards(_macroPose, _descent);

  /// How far the tape is, from 0 to 1.
  double get _tape {
    final held = live(_held);
    final jog = this(_jogs[0]) + 1.9 * this(_jogs[1]);
    if (held != null) return held + (_spot - held) * jog / 2.9;
    return this(_play) - (1 - _spot) * jog / 2.9;
  }

  /// The plane of the glass.
  Matrix4 get _screen =>
      _set.matrix..translateByDouble(0, -262 * _descent, 0, 1);

  void broadcast() {
    final over = _isOver;
    television(
      _screen,
      picture: _programme,
      power: 1,
      glow: over ? const Color(0xFF2F55FF) : const Color(0xFF6C9CFF),
      tuned: .82 + 2.6 * this(_lean) + _focusHunt * .9 - 6 * this(_rewind),
      near: max(1 - 5 * this(_retreat), 3 * this(_descend)).clamp(0, 1),
    );
    final rise = this(_rise);
    if (rise > 0 && _descent < .5) _remoteInHand(rise);
  }

  bool get _isOver => this(_over) > .5 && this(_rewind) < .24;

  void _remoteInHand(double rise) {
    final play = this(_approach);
    final leave = this(_found);
    remote(
      _Pose(
        1662 + 24 * play + 520 * leave,
        1480 - 706 * rise + 26 * play,
        zoom: .66 - .04 * play,
        roll: -.16 + .1 * play,
        pitch: -.34,
        yaw: -.1,
      ).matrix,
      wound: 1.2 - 7 * this(_rewind) + 1.2 * play + 7 * _tape,
      pressed: max(sin(pi * this(_nudge)), this(_brake)),
      lit: max(sin(pi * this(_nudge)), this(_brake) * (1 - leave)),
    );
  }

  void _programme() {
    final tearing = sin(pi * this(_rewind));
    if (tearing <= .02) {
      _content();
      return;
    }
    final slide = this(_rewind) * 2600 % 1080 - 540;
    c
      ..save()
      ..translate(0, 14 * sin(this(_rewind) * 90));
    _content();
    c.restore();
    for (final (at, height, push) in [
      (0.0, 96.0, 92.0),
      (430.0, 44.0, -70.0),
    ]) {
      final y = (slide + at + 540) % 1080 - 540;
      c
        ..save()
        ..clipRect(Rect.fromLTWH(-960, y, 1920, height))
        ..translate(push * tearing, 0);
      _content();
      c
        ..restore()
        ..drawRect(
          Rect.fromLTWH(-960, y + height - 7, 1920, 7),
          p..color = _white.withValues(alpha: .5 * tearing),
        );
    }
  }

  void _content() {
    if (_isOver) {
      _signedOff();
    } else {
      c.drawImage(_studio[dark], const Offset(-960, -540), p..color = _white);
      _paperOnAir();
    }
    _shine();
    _titles();
    if (this(_tipUp) > 0) _rewindKeys();
  }

  _Sheet get _onAir {
    final rewound = Curves.easeInOutCubic.transform(
      ((this(_rewind) - .24) / .62).clamp(0, 1),
    );
    final aired =
        const _Pose(-14, 17, zoom: .87, roll: -.068, pitch: -.03, yaw: -.0716)
            .towards(_offered, this(_toss))
            .towards(_tested, this(_center))
            .towards(const _Pose(330, 4, zoom: .92, yaw: -1.5), this(_profile))
            .towards(
              const _Pose(330, 4, zoom: .84, roll: .05, yaw: -.34),
              this(_relent),
            );
    final swing = sin(pi * rewound);
    final held = _Pose(
      -900 + 1252 * rewound,
      6 - 60 * swing,
      zoom: .7 + .1 * rewound,
      roll: .075 - .5 * (1 - rewound),
      yaw: 1.2 * (1 - rewound),
    );
    final tape = _tape;
    final dip = Curves.easeInOut.transform(((tape - .575) / .05).clamp(0, 1));
    final follow = Curves.easeInOut.transform(((tape - .8) / .05).clamp(0, 1));
    final pass = sin(pi * tape);
    final drift = sin(2 * pi * tape);
    final rolling = _Pose(
      -160 - 34 * pass,
      -70 - 28 * drift + 140 * dip,
      zoom: .98,
      roll: -.02 + .09 * pass - .03 * drift,
      yaw: .09 * pass,
    );
    if (this(_rewind) == 0) return (pose: aired, slip: 0);
    return (
      pose: held.towards(rolling, this(_approach)),
      slip: 143 * (dip - follow),
    );
  }

  double get _sway => min(1.0, this(_retreat)) * (1 - this(_found));

  /// The plane of the page on the glass.
  Matrix4 get _pagePlane =>
      _closeUp(_onAir.pose.matrix)
        ..translateByDouble(0, 3 * _sway * sin(clock * 1.1), 0, 1);

  void _paperOnAir() {
    final slip = _onAir.slip;
    final sway = _sway;
    final plane = _pagePlane;
    within(
      plane,
      () => shadow(RRect.fromRectXY(_page, 2, 2), 34 * this(_retreat)),
    );
    final flat = this(_profile) > 0 && this(_rewind) == 0;
    double curl(double x, double y) =>
        flat ? 0 : sway * 9 * sin(x / 260 + clock * 1.3) * (.4 + x.abs() / 700);
    _secondLayer(plane);
    if (slip == 0) {
      sheet(plane, _page, _softPage[dark], curl, columns: 24);
    } else {
      _slippedPatch(plane, slip, curl);
    }
    if (this(_part) > 0 && this(_rewind) == 0) _looseCorner(plane);
    if (this(_aim) > 0 && this(_sitBack) < .3) within(plane, _viewfinder);
    if (this(_lift) > 0) within(plane, _holeInThePage);
  }

  /// The station's patch lags behind the paper, and what it fails to cover
  /// is sharp.
  void _slippedPatch(
    Matrix4 plane,
    double slip,
    double Function(double, double) curl,
  ) {
    sheet(plane, _page, _sharpPage[dark], curl, columns: 24);
    final patch = _patch.shift(Offset(0, -slip));
    final corners = [
      for (final v in [
        patch.topLeft,
        patch.topRight,
        patch.bottomRight,
        patch.bottomLeft,
      ])
        plane.at(v.dx, v.dy, curl(v.dx, v.dy)),
    ];
    c
      ..save()
      ..clipPath(Path()..addPolygon(corners, true));
    sheet(plane, _page, _blurredInk[dark], curl, columns: 24);
    c.restore();
    within(plane, () => milk(patch));
  }

  /// Turning on its edge the paper fills the picture, so every eye is on
  /// the gap between its layers.
  Matrix4 _closeUp(Matrix4 plane) {
    final close = this(_rewind) > 0 ? 0.0 : this(_profile) - this(_relent);
    if (close == 0) return plane;
    final from = plane.at(550, -200);
    final to = Offset.lerp(from, const Offset(300, -60), close)!;
    return Matrix4.translationValues(to.dx, to.dy, 0)
      ..scaleByDouble(1 + .9 * close, 1 + .9 * close, 1, 1)
      ..translateByDouble(-from.dx, -from.dy, 0, 1)
      ..multiply(plane);
  }

  void _secondLayer(Matrix4 plane) {
    final gap = this(_part) - this(_slap);
    if (gap <= .002 || this(_rewind) > 0) return;
    final strain = 1 + .05 * sin(this(_part) * 40) * gap;
    double lift(double y) =>
        230 * gap * strain * pow((410 - y) / 820, 1.25).toDouble();
    final gleam = Path();
    final spine = [for (var i = 0; i <= 12; i++) -410 + 820.0 * i / 12];
    gleam.addPolygon([
      for (final y in spine) plane.at(550, y),
      for (final y in spine.reversed) plane.at(550, y, -lift(y)),
    ], true);
    c.drawPath(
      gleam,
      Paint()
        ..shader = ui.Gradient.linear(
          plane.at(550, -410),
          plane.at(550, 410),
          [_white, const Color(0xFFFFE9A6), const Color(0x00FFBD2D)],
          const [0, .45, 1],
        ),
    );
    sheet(
      plane,
      _page,
      _blankBack[dark],
      (x, y) => -lift(y),
      columns: 2,
      rows: 12,
    );
    final edge = Path();
    for (final (i, y) in spine.indexed) {
      final v = plane.at(550, y, -lift(y));
      i == 0 ? edge.moveTo(v.dx, v.dy) : edge.lineTo(v.dx, v.dy);
    }
    c.drawPath(
      edge,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..color = _paper,
    );
  }

  void _looseCorner(Matrix4 plane) {
    final near = plane.at(550, -410 + _corner);
    final foot = plane.at(550, 410);
    c.drawLine(
      near,
      foot,
      p
        ..strokeWidth = 2 + 6 * (this(_profile) - this(_relent))
        ..color = _white,
    );
    final spring = this(_slap);
    if (spring == 0) return;
    final fallen = this(_fall);
    within(plane, () {
      c.drawPath(
        _cornerShape.shift(const Offset(550 - _corner, -410)),
        p..color = _paper,
      );
    });
    if (fallen > 0) {
      final hang = plane.at(489, -349);
      _yellowCorner(
        Offset(
          hang.dx +
              (640 - hang.dx) * fallen +
              46 * sin(fallen * 11) * (1 - fallen),
          hang.dy + (490 - hang.dy) * Curves.easeInQuad.transform(fallen),
        ),
        -.75 + 5.5 * fallen * (1 - fallen) + (.75 + 3 * pi / 4 - .0) * fallen,
        .86,
        1 - .7 * sin(fallen * 14).abs() * (1 - fallen),
      );
      return;
    }
    final open = 1.25 + .5 * sin(this(_relent) * 17) * (1 - this(_relent));
    final hinge = [
      plane.at(550 - _corner, -410),
      plane.at(550, -410 + _corner),
    ];
    final tip = plane.at(
      489 - _corner / 2 * cos(open) + 0,
      -349 + _corner / 2 * cos(open),
      _corner * .7 * sin(open),
    );
    c.drawPath(
      Path()..addPolygon([hinge[0], hinge[1], tip], true),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.lerp(hinge[0], hinge[1], .5)!,
          tip,
          const [Color(0xFFE8841A), _sun],
        ),
    );
  }

  /// The yellow corner on its own: a right triangle around its middle.
  void _yellowCorner(Offset at, double turned, double size, [double flat = 1]) {
    c
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(turned)
      ..scale(size, size * flat)
      ..translate(-_corner / 3, -_corner * 2 / 3)
      ..drawPath(
        _cornerShape,
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(0, _corner),
            const Offset(_corner * .6, _corner * .4),
            const [Color(0xFFFFD766), Color(0xFFF59A1C)],
          ),
      )
      ..restore();
  }

  static final _cornerShape = Path()
    ..moveTo(0, 0)
    ..lineTo(0, _corner)
    ..lineTo(_corner, _corner)
    ..close();

  /// The programme is over. He answered, and there is nothing left to see.
  void _signedOff() {
    c.drawRect(
      _glass,
      Paint()
        ..shader = ui.Gradient.radial(
          const Offset(-120, -60),
          1200,
          const [Color(0xFF2B4BFF), Color(0xFF1A2BD0), Color(0xFF101A8C)],
          const [0, .5, 1],
        ),
    );
    const said = "“I deleted it.”";
    final typed = (this(_quote) * said.length).round();
    final gone = this(_rewind) > .06 ? 0 : (this(_erase) * said.length).round();
    final left = max(0, typed - gone);
    final type = _Frame._type(
      said.substring(0, left),
      250,
      _white,
      weight: 700,
    );
    const start = -800.0;
    final wide = left == 0 ? 0.0 : type.width;
    type
      ..paintWords(c, Offset(start, -96 - type.height / 2))
      ..dispose();
    final blinking = left == typed || left == 0;
    if (!blinking || clock * 1.7 % 1 < .55) {
      c.drawRect(
        Rect.fromLTWH(start + wide + 16, -204, 26, 214),
        p..color = _sun,
      );
    }
    final signed = this(_signed);
    if (signed > 0) {
      c
        ..save()
        ..clipRect(const Rect.fromLTWH(-820, 150, 900, 130));
      words(
        "Roger Ver",
        96,
        const Color(0xFFB9C8FF),
        start + 6,
        214 + 120 * (1 - signed),
        from: 0,
      );
      c.restore();
    }
    if (this(_tipUp) == 0) {
      _yellowCorner(const Offset(640, 494), 3 * pi / 4, .86);
    }
  }

  void _rewindKeys() {
    final gone = Curves.easeInCubic.transform(
      ((this(_rewind) - .8) / .2).clamp(0, 1),
    );
    if (gone > .99) return;
    final up = this(_tipUp);
    final second = Curves.easeOutBack.transform(((up - .55) / .45).clamp(0, 1));
    for (final i in [1, 0]) {
      if (i == 1 && second <= 0) continue;
      _yellowCorner(
        Offset(640 + 108 * second * i, 494 - 90 * up - 700 * gone * gone),
        3 * pi / 4 - pi / 2 * up,
        .86 * (1 + .1 * sin(pi * up)),
      );
    }
  }

  double get _focusHunt {
    final hunt = this(_hunt);
    return sin(hunt * 15) * sin(pi * hunt);
  }

  /// The viewfinder of a phone that tries, and lets go.
  void _viewfinder() {
    final aim = this(_aim);
    final refused = this(_refuse);
    final fallen = this(_drop);
    if (fallen == 1) return;
    final wide = 296 + 160 * (1 - aim) + 24 * _focusHunt - 14 * refused;
    c
      ..save()
      ..translate(_code.center.dx, _code.center.dy);
    final color = Color.lerp(_ink, _red, refused.clamp(0, 1))!;
    for (var i = 0; i < 4; i++) {
      final fall = Curves.easeInQuad.transform(
        ((fallen - .1 * [2, 0, 1, 3][i]) / .7).clamp(0, 1),
      );
      c
        ..save()
        ..translate(0, 1000 * fall)
        ..rotate(i * pi / 2)
        ..translate(-wide, -wide)
        ..rotate(.7 * fall * (i.isEven ? 1 : -1))
        ..drawPath(
          Path()
            ..moveTo(0, 104)
            ..lineTo(0, 0)
            ..lineTo(104, 0),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 16
            ..strokeJoin = StrokeJoin.round
            ..strokeCap = StrokeCap.round
            ..color = color.withValues(alpha: aim.clamp(0, 1)),
        )
        ..restore();
    }
    if (refused > 0) _cross(refused, fallen);
    c.restore();
  }

  void _cross(double refused, double fallen) {
    c
      ..scale(refused * (1 - Curves.easeInBack.transform(min(1, fallen * 2))))
      ..drawCircle(const Offset(8, 12), 112, p..color = const Color(0x66200835))
      ..drawCircle(Offset.zero, 110, p..color = _red)
      ..rotate(pi / 4);
    for (final bar in const [
      Rect.fromLTRB(-60, -13, 60, 13),
      Rect.fromLTRB(-13, -60, 13, 60),
    ]) {
      c.drawRect(bar, p..color = _paper);
    }
  }

  /// A bar of light that crosses the glass, backwards when the tape runs
  /// backwards.
  void _shine() {
    final x =
        -1500 +
        700 * this(_lean) +
        2900 * this(_retreat) * .3 -
        2600 * this(_rewind);
    c
      ..save()
      ..translate(x, 0)
      ..skew(-.55, 0);
    for (final (left, width) in [(0.0, 230.0), (262.0, 46.0)]) {
      c.drawRect(
        Rect.fromLTWH(left, -560, width, 1120),
        p..color = _white.withValues(alpha: .06 * this(_retreat)),
      );
    }
    c.restore();
  }

  void _titles() {
    final color = dark ? _white : _ink;
    final accent = dark ? _sun : _blue;
    final ident = this(_ident) * (1 - this(_clear));
    if (ident > 0) {
      c
        ..save()
        ..clipRect(const Rect.fromLTRB(-900, -500, 900, -400))
        ..translate(0, -110 * (1 - ident))
        ..drawCircle(const Offset(-822, -450), 17, p..color = _red);
      words("FRANCE 2", 62, color, -782, -452, from: 0, spacing: 4);
      words("12 OCT 2017", 54, color, 330, -452, from: 0, number: true);
      c.restore();
    }
    final off = this(_clear);
    _title("First to", 172, color, -170, this(_firstTo), off);
    _title("scan", 238, accent, 14, this(_scan), off, italic: true);
    _title("keeps it.", 172, color, 200, this(_keepsIt), off);
    final asked = this(_relent);
    _title("Kept a", 190, color, -104, this(_keptA), asked);
    _title("copy?", 238, accent, 104, this(_copy), asked, italic: true);
    final sent = this(_dismiss);
    _title("Find one", 172, color, -170, this(_findOne), sent);
    _title("sharp", 238, accent, 14, this(_sharp), sent, italic: true);
    _title("square.", 172, color, 200, this(_squareWord), sent);
  }

  /// A line of the programme's own lettering. It comes up from behind its
  /// own foot and goes out of the left side of the picture.
  void _title(
    String line,
    double size,
    Color color,
    double y,
    double shown,
    double gone, {
    bool italic = false,
  }) {
    if (shown <= 0 || gone >= 1) return;
    c
      ..save()
      ..clipRect(Rect.fromLTRB(-960, y - size * .62, 960, y + size * .5))
      ..translate(-1150 * gone, size * 1.1 * (1 - shown));
    words(line, size, color, -850, y, from: 0, italic: italic);
    c.restore();
  }
}

final _studio = _Kept(1920, 1080, (f) => f.room(1));

/// The page with nothing but the ink the patch leaves of the code.
final _blurredInk = _Kept(
  2200,
  1640,
  (f) => _printPage(f, blurred: true, milky: false),
);

final _blankBack = _Kept(550, 410, (f) {
  f.c.drawPaint(
    Paint()
      ..shader = ui.Gradient.linear(Offset.zero, const Offset(550, 410), const [
        _paper,
        Color(0xFFEBD9A6),
      ]),
  );
});
