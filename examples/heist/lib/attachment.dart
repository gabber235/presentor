part of "heist.dart";

final _handOver = _Move("hand to the block", .15, .7, Curves.easeInOutCubic);
final _handTug = _Move("tug", .95, .35, Curves.easeInCubic);
final _skates = _Move("block skates off", 1.2, 1, Curves.easeOutCubic);
final _toCrop = _Move("hand to the crop", 1.75, .6, Curves.easeInOutCubic);
final _cropDown = _Move("crop pulled down", 2.45, .5, Curves.easeInOutCubic);
final _handOff = _Move("hand leaves", 3.05, .6, Curves.easeInCubic);
final _edgeWise = _Move("edge on", 3.2, 1.5, Curves.easeInOutCubic);
final _coverBack = _Move("cover the whole", .1, 1, Curves.easeInOutCubic);
final _pressFlat = _Move("press flat", 1.25, .3, Curves.easeInCubic);
final _pressed = _Move("pressed", 1.55, .6);
final _backUp = _Move("back up", 1.75, 1.15, Curves.easeInOutCubic);
final _fresh = _Move("fresh picture", .1, 1.2, Curves.easeInOutCubic);
final _handBack = _Move("hand on the picture", 1.1, .8, Curves.easeInOutCubic);
final _sameTug = _Move("same tug", 2.05, .35, Curves.easeInCubic);
final _whollyMoves = _Move("all of it moves", 2.2, .9, Curves.easeOutCubic);
final _letGo = _Move("let go", 3.05, .6, Curves.easeInCubic);
final _letterUp = _Move("envelope", .1, .95, Curves.easeOutCubic);
final _dropIn = _Move("picture drops in", 1.25, .95, Curves.easeInCubic);
final _shut = _Move("flap shuts", 2.15, .42, Curves.easeInCubic);
final _slapShut = _Move("paper slap", 2.57, .7);
final _toTheCorner = _Move(
  "to the yellow corner",
  2.55,
  2.05,
  Curves.easeInOutCubic,
);

final _attachmentShots = [
  _Shot(
    "tug",
    5.2,
    "The box moves. PowerPoint kept the crop. Even a blur can leave clues.",
    [_handOver, _handTug, _skates, _toCrop, _cropDown, _handOff, _edgeWise],
  ),
  _Shot("flatten", 3, "Cover both with solid colour.", [
    _coverBack,
    _pressFlat,
    _pressed,
    _backUp,
  ]),
  _Shot("png", 3.8, "Export a new flat PNG. Reopen it.", [
    _fresh,
    _handBack,
    _sameTug,
    _whollyMoves,
    _letGo,
  ]),
  _Shot("seat", 5, "Which seat? That’s all I meant to send.", [
    _letterUp,
    _dropIn,
    _shut,
    _slapShut,
    _toTheCorner,
  ]),
];

class _Attachment extends _Scene {
  const _Attachment();

  @override
  String get id => "attachment";

  @override
  List<_Shot> get shots => _attachmentShots;

  @override
  void paint(_Frame frame) => frame.attachment();
}

extension _Sending on _Frame {
  static const _table = _Pose(800, 400, roll: -.12, pitch: .6, yaw: .22);
  static const _edgeOn = _Pose(
    560,
    640,
    zoom: 1.7,
    roll: -.05,
    pitch: 1.42,
    yaw: .1,
  );
  static const _overCode = _Pose(
    1180,
    640,
    zoom: 1.75,
    roll: .02,
    pitch: 1.42,
    yaw: -.1,
  );
  static const _shown = _Pose(
    850,
    570,
    zoom: 1,
    roll: -.06,
    pitch: .4,
    yaw: .1,
  );
  static const _picked = _Pose(900, 470, zoom: 1.24, roll: -.04, pitch: .08);
  static const _envelope = _Pose(960, 760, zoom: 1.12, roll: -.04, pitch: .16);
  static const _corner = _Pose(
    985,
    540,
    zoom: 1.8,
    roll: -.2,
    pitch: .72,
    yaw: -.08,
  );

  void attachment() {
    desk();
    final low = this(_edgeWise);
    final plane =
        _Tidying._aside
            .towards(_table, this(_handOver))
            .towards(_edgeOn, low)
            .towards(_overCode, this(_coverBack))
            .towards(_shown, this(_backUp))
            .matrix
          ..translateByDouble(
            0,
            1300 * this(_letterUp),
            9 * _jolt(_pressed, 30),
            1,
          );
    if (this(_letterUp) < 1) {
      slab(plane.moved(0, 0, -10));
      _originalTicket(
        plane.moved(_Tidying._ticketAt.dx, _Tidying._ticketAt.dy),
      );
      final key = this(_edgeWise);
      if (key < 1) {
        sendKey(
          plane.moved(_Tidying._keyAt.dx + 1900 * key, _Tidying._keyAt.dy, -10),
          0,
        );
      }
      if (this(_handOff) < 1) _tuggingHand(plane);
    }
    if (this(_letterUp) > 0) _letterBehind();
    if (this(_fresh) > 0) _freshPicture(plane);
    if (this(_letterUp) > 0) _letterInFront();
  }

  /// The slide as it was: a picture that kept everything, and on top of it
  /// a block that keeps nothing.
  void _originalTicket(Matrix4 plane) {
    final crop = _cropLine + (_ticket.bottom - _cropLine) * this(_cropDown);
    croppedTicket(plane, crop, covered: this(_pressFlat) == 1);
    cropBar(plane, crop, 1 - this(_coverBack));
    if (this(_pressFlat) == 1) return;
    final back = this(_coverBack);
    final skated = _coverCode.shift(
      Offset(110 * this(_handTug) + 560 * this(_skates), 26 * this(_skates)),
    );
    final press = this(_pressFlat);
    looseBlock(
      plane,
      Rect.lerp(skated, _coverAll, back)!,
      (18 + 52 * this(_edgeWise)) * (1 - press),
      thick: 34 * (1 - press),
      handles: 1 - press,
    );
  }

  void _tuggingHand(Matrix4 plane) {
    const at = _Tidying._keyAt;
    final onKey = Offset(at.dx + 112, at.dy + 44);
    final onBlock = _coverCode.center + const Offset(70, 60);
    const onBar = Offset(20, _cropLine - 4);
    var spot = Offset.lerp(onKey, onBlock, this(_handOver))!;
    spot += Offset(150 * this(_handTug), 8 * this(_handTug));
    spot = Offset.lerp(spot, onBar, this(_toCrop))!;
    spot += Offset(0, 107 * this(_cropDown));
    spot += const Offset(900, 900) * this(_handOff);
    final travel = sin(pi * this(_handOver)) + sin(pi * this(_toCrop));
    hand(
      plane.moved(spot.dx, spot.dy)..rotateZ(_Tidying._pointing),
      70 -
          12 * this(_handOver) -
          32 * this(_toCrop) +
          150 * travel +
          260 * this(_handOff),
    );
  }

  /// The export: one flat picture that leaves the slide behind.
  void _freshPicture(Matrix4 original) {
    final fresh = this(_fresh);
    final sink = this(_dropIn);
    final pull = this(_sameTug) * 60 + this(_whollyMoves) * 90;
    final from = original.moved(
      _Tidying._ticketAt.dx,
      _Tidying._ticketAt.dy,
      4,
    );
    final to = _picked
        .towards(
          const _Pose(960, 380, zoom: 1.02, roll: -.04, pitch: .16),
          this(_letterUp),
        )
        .towards(
          const _Pose(966, 1040, zoom: 1.02, roll: -.04, pitch: .16),
          sink,
        )
        .matrix;
    final pose = from.towards(to, fresh)
      ..translateByDouble(pull * (1 - this(_letterUp)), 0, 0, 1);
    within(pose.moved(0, 0, -40 * fresh), () {
      shadow(
        RRect.fromRectXY(_ticket, 2, 2),
        70 * fresh * (1 - sink),
        strength: min(1, 6 * fresh),
      );
    });
    croppedTicket(pose, _ticket.bottom, covered: true);
    final named = ((fresh - .6) / .4).clamp(0.0, 1.0) * (1 - this(_letterUp));
    if (named > 0) _fileName(pose, named);
    if (this(_handBack) > 0 && this(_letGo) < 1) _secondTug(pose);
  }

  void _fileName(Matrix4 pose, double shown) {
    final label = RRect.fromLTRBR(
      -550,
      262,
      -240,
      262 + 74 * shown,
      const Radius.circular(12),
    );
    within(pose, () {
      c
        ..drawRRect(label, p..color = _blue)
        ..clipRRect(label);
      words("G12.png", 54, _white, -395, 298, number: true);
    });
  }

  void _secondTug(Matrix4 pose) {
    final come = this(_handBack);
    final go = this(_letGo);
    final spot = _coverCode.center + const Offset(70, 60);
    hand(
      pose.moved(
        spot.dx + 1100 * (1 - come) + 900 * go,
        spot.dy + 700 * (1 - come) + 700 * go,
      )..rotateZ(_Tidying._pointing),
      12 + 150 * sin(pi * come) + 200 * go,
    );
  }

  Matrix4 get _letterPlane {
    final up = this(_letterUp);
    return _envelope
        .towards(
          const _Pose(960, 1900, zoom: 1.12, roll: .1, pitch: .16),
          1 - up,
        )
        .towards(_corner, this(_toTheCorner))
        .matrix;
  }

  /// Shut at minus pi. The draught of the vault keeps its tip moving.
  double get _flapAngle {
    final draught = .3 + .09 * sin(clock * 5) + .05 * sin(clock * 8.3);
    return -(pi - draught * this(_toTheCorner)) * this(_shut) -
        .12 * _jolt(_slapShut, 24);
  }

  void _letterBehind() {
    final plane = _letterPlane;
    final body = RRect.fromRectXY(_letter, 10, 10);
    within(plane, () => shadow(body, 46));
    _flapOf(plane, _flapAngle, behind: true);
    sides(plane, body, 14, const Color(0xFFF09A22), glow: .4);
    within(plane, () => c.drawRRect(body, p..color = const Color(0xFF1A2266)));
  }

  void _letterInFront() {
    final plane = _letterPlane;
    within(plane, _pocket);
    _flapOf(plane, _flapAngle, behind: false);
    _lastLight(this(_toTheCorner));
  }

  /// The room goes dark around the yellow corner.
  void _lastLight(double amount) {
    if (amount == 0) return;
    c.drawPaint(
      Paint()
        ..blendMode = BlendMode.multiply
        ..shader = ui.Gradient.radial(
          const Offset(900, 420),
          1180,
          [
            _white,
            Color.lerp(_white, const Color(0xFFE0B4C8), amount)!,
            Color.lerp(_white, const Color(0xFF452A78), amount)!,
          ],
          const [.2, .5, 1],
        ),
    );
  }
}
