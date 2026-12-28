part of "heist.dart";

final _rollAway = _Move("gold rolls away", .1, 1.35, Curves.easeInOutCubic);
final _unpin = _Move("pin pops", 1.6, .55, Curves.easeOutCubic);
final _comesLoose = _Move("strip comes loose", 1.75, .85, Curves.easeOutBack);
final _photoGone = _Move("photo slides off", 2.35, .75, Curves.easeInCubic);
final _upright = _Move("strip upright", 2.7, 1.3, Curves.easeInOutCubic);
final _tipLeft = _Move("tip left", .15, .95, Curves.easeInOutCubic);
final _seat = _Move("strip seats", 1.1, .2, Curves.easeInCubic);
final _thump = _Move("thump", 1.3, .6);
final _mend = _Move("last tiles turn", 1.55, 2);
final _leanIn = _Move("lean in to the holes", .9, 2.6, Curves.easeInOutCubic);
final _squareUp = _Move("square up", 3.5, 1.7, Curves.easeInOutCubic);

final _pieceShots = [
  _Shot(
    "ask",
    7,
    "Our code holds a message for you. Which end had the big square? Left or right?",
    [_rollAway, _unpin, _comesLoose, _photoGone, _upright],
    opens: _tryAgain,
  ),
  _Shot("seat", 6, "Watch the holes above it.", [
    _tipLeft,
    _seat,
    _thump,
    _mend,
    _leanIn,
    _squareUp,
  ]),
];

/// How far the strip went the wrong way, and how far the picture that shows
/// why has come back.
final _astray = Signal.constant(0.0, debugLabel: "wrong way");
final _proof = Signal.constant(0.0, debugLabel: "held frame");

void _tryAgain(AnimationRef ref) => ref
  ..set(_astray, 0.0)
  ..set(_proof, 0.0);

/// The strip lies down to the right, the held frame comes back above it, and
/// the strip is up again for another try.
final _tryRight = [
  _astray(1, 1.2.seconds, from: 0, curve: Curves.easeInOutCubic),
  wait(500.ms),
  _proof(1, 700.ms, from: 0, curve: Curves.easeOutCubic),
  wait(2200.ms),
  _proof(0, 500.ms, curve: Curves.easeInCubic),
  _astray(0, 900.ms, curve: Curves.easeInOutCubic),
].sequence();

class _Piece extends _Scene {
  const _Piece();

  @override
  String get id => "piece";

  @override
  List<_Shot> get shots => _pieceShots;

  @override
  List<Signal<Object?>> get choices => [_astray, _proof];

  @override
  void paint(_Frame frame) => frame.piece();

  @override
  Widget? controls(BuildContext context, WidgetRef ref) {
    final asking =
        ref.watch(_upright.done) == 1 && ref.watch(_tipLeft.done) == 0;
    final presentor = Presentation.maybePresentorOf(context);
    if (!asking || presentor == null) return null;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SlideButton(
            label: "Lay the big square to the left",
            onTap: presentor.nextStage,
          ),
        ),
        Expanded(
          child: SlideButton(
            label: "Lay the big square to the right",
            onTap: () => presentor.scripts.play(_tryRight, key: _astray),
          ),
        ),
      ],
    );
  }
}

/// Our own sheet: its white margin included, a unit square for every tile.
const _sheetOfOurs = Rect.fromLTRB(-490, -490, 490, 490);
const _slot = Rect.fromLTRB(-410, 230, 410, 410);

extension _LastPiece on _Frame {
  static const _asked = _Pose(690, 492, zoom: .9, roll: -.06, pitch: .46);
  static const _closeBy = _Pose(935, 600, zoom: 1.3, roll: -.045, pitch: .56);
  static const _waiting = Offset(742, -20);
  static const _pit = 30.0;

  void piece() {
    final still = this(_squareUp);
    desk();
    if (still == 1) {
      lyingCode();
      return;
    }
    final plane =
        _asked.towards(_closeBy, this(_leanIn)).towards(_codePose, still).matrix
          ..translateByDouble(0, 0, 9 * _jolt(_thump, 30), 1);
    if (this(_seat) == 0) {
      c.drawImageRect(
        _openSheet[dark],
        const Rect.fromLTWH(0, 0, 2880, 1620),
        const Rect.fromLTWH(0, 0, 1920, 1080),
        Paint()..filterQuality = FilterQuality.medium,
      );
    } else {
      _ourSheet(plane, still);
    }
    _loosePhoto();
    if (this(_seat) < 1) _looseStrip(plane);
    _goldRollsAway();
    _heldFrame(plane);
  }

  /// The sheet on the desk with the holes in it. [still] turns the model
  /// into plain ink on white.
  void _ourSheet(Matrix4 plane, double still) {
    final body = RRect.fromRectXY(_sheetOfOurs, 1, 1);
    final paper = Color.lerp(_paper, _white, still)!;
    within(
      plane.moved(0, 0, -_pit),
      () => shadow(body, _PrivateJob._paperHeight),
    );
    sides(plane, body, _pit * (1 - still), _sun, glow: .6);
    final seated = this(_seat) == 1;
    if (!seated) _hollow(plane, _slot);
    final gaps = this(_mend) == 1 ? const <(int, int)>[] : _Wallet.gaps;
    for (final (x, y) in gaps) {
      final area = Rect.fromLTWH(-410 + _unit * x, -410 + _unit * y, 100, 100);
      _hollow(plane, area);
      _comingUp(plane, area, x, y, paper);
    }
    within(plane, () {
      final face = Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(_sheetOfOurs);
      if (!seated) face.addRect(_slot);
      for (final (x, y) in gaps) {
        face.addRect(
          Rect.fromLTWH(-410 + _unit * x, -410 + _unit * y, 100, 100),
        );
      }
      c.drawPath(face, p..color = paper);
    });
    tiles(
      plane.moved(-410, -410),
      _unit,
      _inkSoFar(seated),
      (x, y) => 15 * (1 - still) * _turnedUp(x, y),
      top: Color.lerp(_night, const Color(0xFF000000), still)!,
      rim: 1 - still,
      smooth: this(_leanIn) == 0,
    );
  }

  /// The ink on the sheet: what was left of it, the strip once it is
  /// [seated], and what the reader found since.
  List<Int8List> _inkSoFar(bool seated) {
    if (this(_mend) == 1) return _Wallet.evidence.repaired;
    int shown(int x, int y, int square) {
      final stands = y >= 32 ? seated : _turnedUp(x, y) > 0;
      return stands ? square : 0;
    }

    return [
      for (final (y, line) in _Wallet.evidence.repaired.indexed)
        Int8List.fromList([
          for (final (x, square) in line.indexed) shown(x, y, square),
        ]),
    ];
  }

  void _hollow(Matrix4 plane, Rect area) {
    within(plane.moved(0, 0, -_pit), () {
      fill(area.inflate(2), area.topLeft, area.bottomRight, [
        if (dark) _night else const Color(0xFF26368F),
        if (dark) const Color(0xFF2B46D8) else const Color(0xFF5D7DFF),
      ]);
    });
    sides(
      plane,
      RRect.fromRectXY(area, 0, 0),
      _pit,
      const Color(0xFF2F4BE0),
      hollow: true,
    );
  }

  /// How far the square ([x], [y]) stands. The ones in the holes come one
  /// by one, over all four holes at once.
  double _turnedUp(int x, int y) {
    final up = _outOfTheHole(x, y);
    return up == null ? 1 : Curves.easeOutBack.transform(max(0, 2 * up - 1));
  }

  /// How far the square ([x], [y]) has come out of its hole, or null where
  /// the sheet has none.
  double? _outOfTheHole(int x, int y) {
    for (final (hole, (left, top)) in _Wallet.gaps.indexed) {
      final column = x - left;
      final row = y - top;
      if (column < 0 || column > 4 || row < 0 || row > 4) continue;
      final order = ((column * 7 + row * 11 + hole * 6) % 25 + hole / 4) / 25;
      return ((this(_mend) - .8 * order) / .2).clamp(0, 1);
    }
    return null;
  }

  /// The squares the reader found, coming up out of the hole.
  void _comingUp(Matrix4 plane, Rect area, int left, int top, Color paper) {
    if (this(_mend) == 0) return;
    c
      ..save()
      ..clipPath(
        Path()..addPolygon([
          plane.at(area.left, area.top),
          plane.at(area.right, area.top),
          plane.at(area.right, area.bottom),
          plane.at(area.left, area.bottom),
        ], true),
      );
    for (var y = 0; y < 5; y++) {
      for (var x = 0; x < 5; x++) {
        final up = _outOfTheHole(left + x, top + y)!;
        if (up == 0) continue;
        final depth = _pit * (1 - min(1, 2 * up));
        final face = RRect.fromRectXY(
          Rect.fromLTWH(
            area.left + _unit * x,
            area.top + _unit * y,
            _unit,
            _unit,
          ),
          0,
          0,
        );
        final level = plane.moved(0, 0, -depth);
        sides(level, face, _pit - depth, _sun, glow: .6);
        final inked = _Wallet.evidence.repaired[top + y][left + x] == 1;
        within(
          level,
          () =>
              c.drawRRect(face.inflate(.4), p..color = inked ? _night : paper),
        );
      }
    }
    c.restore();
  }

  /// The screenshot from the desk of the crew, let go by its pin.
  void _loosePhoto() {
    final gone = this(_photoGone);
    if (gone == 1) return;
    final pose = _Winning._screenshotRest
        .towards(const _Pose(2300, 1240, zoom: .84, roll: .5, pitch: .12), gone)
        .matrix;
    within(pose, () => shadow(RRect.fromRectXY(_photo, 5, 5), 24));
    photo(pose, tiles: 0, named: true);
    if (this(_unpin) < 1) pushpin(pose, 1 - this(_unpin), 1);
  }

  /// The strip from where it was printed to where the audience decides.
  void _looseStrip(Matrix4 plane) {
    final loose = this(_comesLoose);
    if (loose == 0) return;
    final up = this(_upright);
    final wrong = live(_astray) ?? 0;
    final way = this(_tipLeft) > 0 ? -this(_tipLeft) : wrong;
    final undecided = up * (1 - way.abs());
    final lean = .1 * sin(clock * 1.7) * undecided;
    final angle = .13 + (pi / 2 - .13) * up + pi / 2 * way + lean;
    final spot = Offset.lerp(
      Offset.lerp(const Offset(700, 180), _waiting, up),
      _slot.center,
      way.abs(),
    )!;
    final down = this(_tipLeft) > 0
        ? this(_seat)
        : Curves.easeInCubic.transform(max(0, wrong * 6 - 5));
    final height = 96 + 34 * sin(pi * way.abs()) - 96 * down;
    var middle = plane.moved(spot.dx, spot.dy, height)..rotateZ(angle);
    if (loose < 1) {
      final printed = _Winning._screenshotRest.matrix.moved(0, -60)
        ..scaleByDouble(700 / 820, 700 / 820, 700 / 820, 1);
      middle = printed.towards(middle, loose);
    }
    final card = RRect.fromRectXY(
      Rect.fromCenter(
        center: Offset.zero,
        width: 41 * _unit,
        height: 9 * _unit,
      ),
      0,
      0,
    );
    within(middle.moved(0, 0, -height * min(1, loose)), () {
      shadow(card, height * .6 * loose);
    });
    evidence(
      middle.moved(-20.5 * _unit, -4.5 * _unit),
      _unit,
      thick: 26 * min(1, loose),
      rise: (x, y) => 15 * min(1, loose),
    );
  }

  /// The gold side of the sheet rolls up and takes its world along.
  void _goldRollsAway() {
    final away = this(_rollAway);
    if (away == 1) return;
    final before = after(_prizeShots);
    final plane = _Winning._noteView.matrix;
    final from = 1.5 * away - .18;
    final edge = _note.left + _note.width * from;
    c
      ..save()
      ..clipPath(
        Path()..addPolygon([
          plane.at(edge, -1500),
          plane.at(2600, -1500),
          plane.at(2600, 1500),
          plane.at(edge, 1500),
        ], true),
      );
    if (away == 0) {
      c
        ..restore()
        ..save();
    }
    before._goldenWorld();
    c.restore();
    before.note(1, max(0, from));
    if (away > 0 && (from <= 0 || from >= 1)) {
      _rollOfGold(plane, edge, from.clamp(0, 1));
    }
    before._photoOnTheDesk();
  }

  /// The frame the room stopped, held against the strip that went wrong.
  void _heldFrame(Matrix4 plane) {
    final shown = (live(_proof) ?? 0) * (1 - min(1, 4 * this(_tipLeft)));
    if (shown == 0) return;
    final pose = plane.moved(0, -138 - 1500 * (1 - shown), 70)
      ..rotateZ(-.1 * (1 - shown))
      ..scaleByDouble(820 / 700, 820 / 700, 820 / 700, 1);
    within(plane.moved(0, -138 - 1500 * (1 - shown)), () {
      shadow(RRect.fromRectXY(_photo.inflate(60), 6, 6), 60);
    });
    photo(pose, tiles: 0, named: true);
    dial(
      _Pose(
        1610,
        860 + 700 * (1 - shown),
        zoom: .62,
        roll: -.1,
        pitch: .3,
      ).matrix,
      1.6 - .9 * Curves.easeInOutCubic.transform(shown),
      .8,
    );
  }
}

/// The sheet with its holes, for as long as the room makes up its mind.
final _openSheet = _Kept(2880, 1620, (f) {
  f.c.scale(1.5);
  f
      .after(_pieceShots, {for (final move in _pieceShots.last.moves) move: 0})
      ._ourSheet(_LastPiece._asked.matrix, 0);
});
