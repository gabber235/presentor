part of "heist.dart";

final _foldShut = _Move("paper folds shut", 0, .6, Curves.easeInCubic);
final _ticketOpens = _Move("ticket", .6, .75, Curves.easeOutCubic);
final _slideUnder = _Move("slide", .35, 1.1, Curves.easeOutCubic);
final _blockIn = _Move("block", 2, .7, Curves.easeInOutCubic);
final _blockLands = _Move("block lands", 2.7, .18, Curves.easeInCubic);
final _barsIn = _Move("crop bars", 3.25, .3, Curves.easeOutBack);
final _cropUp = _Move("crop", 3.7, .8, Curves.easeInOutCubic);
final _keyIn = _Move("send key", 4.5, .7, Curves.easeOutBack);
final _threeQuarters = _Move("three quarters", 0, 2.6, Curves.easeInOutCubic);
final _reach = _Move("reach", .7, 1.75, Curves.easeInOutCubic);
final _lower = _Move("lower the finger", 2.35, .6, Curves.easeInCubic);
final _braked = _Move("brake", 2.95, .7);

final _trapShots = [
  _Shot(
    "cover",
    5.6,
    "Oh, you wanted the slides. Hang on, that’s my ticket for tomorrow. Cover that. Crop there.",
    [
      _foldShut,
      _ticketOpens,
      _slideUnder,
      _blockIn,
      _blockLands,
      _barsIn,
      _cropUp,
      _keyIn,
    ],
  ),
  _Shot("send", 5.4, "And…", [_threeQuarters, _reach, _lower, _braked]),
];

class _Trap extends _Scene {
  const _Trap();

  @override
  String get id => "send";

  @override
  List<_Shot> get shots => _trapShots;

  @override
  void paint(_Frame frame) => frame.trap();
}

/// The slide with the ticket in it, around its own middle.
const _slide = Rect.fromLTRB(-700, -394, 700, 394);

extension _Tidying on _Frame {
  static const _fromAbove = _Pose(850, 412, zoom: .95, roll: -.035, pitch: .2);
  static const _aside = _Pose(
    566,
    268,
    zoom: 1.1,
    roll: -.13,
    pitch: .66,
    yaw: .24,
  );
  static const _ticketAt = Offset(0, -10);
  static const _keyAt = Offset(430, 530);

  /// How the hand points: in from the lower right.
  static const _pointing = .52;

  /// Where the slide lies while the finger is over Send.
  Matrix4 get slidePlane =>
      _fromAbove.towards(_aside, this(_threeQuarters)).matrix;

  void trap() {
    desk();
    final plane = slidePlane;
    final arrives = this(_slideUnder);
    if (arrives > 0) {
      slab(plane.moved(-1500 * (1 - arrives), 700 * (1 - arrives), -10));
    }
    final open = this(_ticketOpens);
    if (open < 1) {
      _foldingPaper(plane, open);
      return;
    }
    final crop = _ticket.bottom + (_cropLine - _ticket.bottom) * this(_cropUp);
    final picture = plane.moved(_ticketAt.dx, _ticketAt.dy);
    croppedTicket(picture, crop);
    cropBar(picture, crop, this(_barsIn));
    if (this(_blockIn) > 0) {
      looseBlock(
        picture,
        _coverCode.shift(Offset(1500 * (1 - this(_blockIn)), 0)),
        110 - 92 * this(_blockLands),
      );
    }
    final key = this(_keyIn);
    if (key > 0) {
      sendKey(plane.moved(_keyAt.dx, _keyAt.dy + 420 * (1 - key), -10), 0);
    }
    if (this(_reach) > 0) _finger(plane);
  }

  /// The hand comes from the right and stops a hair above the key.
  void _finger(Matrix4 plane) {
    final reach = this(_reach);
    final shake = 10 * _jolt(_braked, 40);
    final tremble = 1.6 * sin(clock * 9) * reach;
    hand(
      plane.moved(
        _keyAt.dx + 112 + 700 * (1 - reach),
        _keyAt.dy + 44 + 640 * (1 - reach),
      )..rotateZ(_pointing),
      330 - 60 * reach - 200 * this(_lower) + shake + tremble,
    );
  }

  /// The slide itself: a thin board, white like every other slide.
  void slab(Matrix4 plane) {
    final body = RRect.fromRectXY(_slide, 10, 10);
    within(plane.moved(0, 0, -22), () => shadow(body, 34));
    sides(plane, body, 22, const Color(0xFF6E8AF0), glow: .2);
    within(plane, () {
      c.drawRRect(
        body,
        Paint()
          ..shader = ui.Gradient.linear(
            _slide.topLeft,
            _slide.bottomRight,
            dark
                ? const [_white, Color(0xFFD9E2FB)]
                : const [_white, Color(0xFFC3D0F8)],
          ),
      );
    });
  }

  /// The sheet with the order folds shut along its middle and opens again
  /// as a ticket, torn along that same fold.
  void _foldingPaper(Matrix4 plane, double open) {
    final to = plane.moved(_ticketAt.dx, _ticketAt.dy);
    final from = _codePose.matrix;
    final shut = this(_foldShut);
    final travel = .35 * shut + .65 * open;
    final pose = Matrix4.fromList([
      for (var i = 0; i < 16; i++)
        ui.lerpDouble(from.storage[i], to.storage[i], travel)!,
    ]);
    final ticket = shut == 1;
    final area = ticket ? _ticket : _sheetOfOurs;
    final crease = ticket ? _perforation : 0.0;
    final angle = 1.52 * (ticket ? 1 - open : shut);
    final print = (ticket ? _ticketFace : _orderSide)[dark];
    within(pose, () {
      shadow(
        RRect.fromRectXY(
          Rect.fromLTRB(
            crease + (area.left - crease) * cos(angle),
            area.top,
            crease + (area.right - crease) * cos(angle),
            area.bottom,
          ),
          2,
          2,
        ),
        20 + 60 * sin(angle),
        strength: .8,
      );
    });
    for (final side in [-1, 1]) {
      final leaf = pose.moved(crease, 0)..rotateY(side * angle);
      final part = side < 0
          ? Rect.fromLTRB(area.left, area.top, crease, area.bottom)
          : Rect.fromLTRB(crease, area.top, area.right, area.bottom);
      within(leaf, () {
        c.drawImageRect(
          print,
          Rect.fromLTRB(
            2 * (part.left - area.left),
            0,
            2 * (part.right - area.left),
            2 * area.height,
          ),
          part.shift(Offset(-crease, 0)),
          Paint()..filterQuality = FilterQuality.medium,
        );
        c.drawRect(
          part.shift(Offset(-crease, 0)),
          p
            ..color = _night.withValues(
              alpha: (side < 0 ? .3 : .62) * sin(angle),
            ),
        );
      });
    }
  }
}
