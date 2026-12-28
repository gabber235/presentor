part of "heist.dart";

final _nearer = _Move("closer", 0, 1.3, Curves.easeInOutCubic);
final _halfHour = _Move("half an hour", .2, 4.4);
final _chatter = _Move("chatter", .4, .3);
final _hush = _Move("hush", 0, .08);
final _fourth = _Move("fourth click", 1.12, .1, Curves.easeInCubic);
final _fourthRing = _Move("fourth ring", 1.22, .3);
final _drops = _Move("handle drops", 1.65, .5, Curves.easeInCubic);
final _doorOpens = _Move("door opens", 2.2, 1.05, Curves.easeInCubic);
final _unrolls = _Move("gold unrolls", 2.85, 1, Curves.easeOutCubic);
final _photoBack = _Move("photo slides in", 3.25, .6, Curves.easeOutCubic);
final _dated = _Move("date", 3.75, .25, Curves.easeOutExpo);

final _prizeShots = [
  _Shot(
    "search",
    4.6,
    "Two million possibilities left. Half an hour into the search…",
    [_nearer, _halfHour, _chatter],
  ),
  _Shot("click", 5.4, "First match. They’re in.", [
    _hush,
    _fourth,
    _fourthRing,
    _drops,
    _doorOpens,
    _unrolls,
    _photoBack,
    _dated,
  ]),
];

class _Prize extends _Scene {
  const _Prize();

  @override
  String get id => "prize";

  @override
  List<_Shot> get shots => _prizeShots;

  @override
  void paint(_Frame frame) => frame.prize();
}

extension _Winning on _Frame {
  static const _hole = _Pose(
    900,
    250,
    zoom: 2.25,
    roll: -.17,
    pitch: .74,
    yaw: .3,
  );
  static const _ajar = _Pose(930, 540, zoom: 1.02, roll: -.05, pitch: .16);
  static const _screenshotRest = _Pose(
    1452,
    800,
    zoom: .84,
    roll: .07,
    pitch: .12,
  );

  void prize() {
    final opens = this(_doorOpens);
    if (opens > 0) _gold();
    if (opens == 1) {
      _photoOnTheDesk();
      return;
    }
    if (opens == 0) desk();
    final view = _Lock._gapView
        .towards(_hole, this(_nearer))
        .towards(_ajar, Curves.easeOutCubic.transform(min(1, opens * 2.2)));
    final drop = this(_drops);
    final plane = view.matrix
      ..translateByDouble(-850, 0, 6 * _jolt(_fourthRing, 30), 1)
      ..rotateY(-1.9 * opens)
      ..translateByDouble(850, 0, 0, 1);
    lock(
      plane,
      arrive: 1,
      seated: [1, 1, 1, this(_fourth)],
      push: 2.4 * _rattle * sin(clock * 90),
      filled: _guess,
      turned: 1.67 + 1.9 * drop,
    );
    if (opens == 0) _passingDay();
  }

  double get _rattle => this(_chatter) * (1 - this(_hush));

  /// The computer fills the missing squares with one possibility after the
  /// other. The first that fits stays.
  double _guess(int square) {
    if (this(_fourth) > 0) return 1;
    if (_rattle == 0) return 0;
    final step = (clock * 15).floor();
    return ((step * 7 + square * 13 + (step ~/ 3) * square) % 5 < 2
            ? .92
            : .12) *
        _rattle;
  }

  /// The shadow of the window goes over the desk with the sun.
  void _passingDay() {
    final day = this(_halfHour);
    final x = -1900 + 4100 * day;
    c
      ..save()
      ..skew(-.5 + .5 * day, 0);
    for (var pane = 0; pane < 3; pane++) {
      final area = Rect.fromLTWH(x + pane * 560, -40, 470, 1200);
      c.drawRect(
        area,
        Paint()
          ..blendMode = dark ? BlendMode.plus : BlendMode.srcOver
          ..color = dark ? const Color(0x2E6FA0FF) : const Color(0x55FFF6D8),
      );
    }
    c.restore();
  }

  /// The money, coming out like a note out of a machine.
  void _gold() {
    _goldenWorld();
    note(this(_unrolls), 0);
  }

  void _goldenWorld() {
    c.drawPaint(
      Paint()
        ..shader = ui.Gradient.radial(
          const Offset(700, 480),
          1500,
          dark
              ? const [
                  Color(0xFFFFE7A6),
                  _sun,
                  Color(0xFFE8551F),
                  Color(0xFF3A1040),
                ]
              : const [
                  _white,
                  Color(0xFFFFE9B0),
                  Color(0xFFFFC04A),
                  Color(0xFFF08A38),
                ],
          const [0, .3, .68, 1],
        ),
    );
    c
      ..save()
      ..translate(700, 480)
      ..rotate(clock * .05);
    final ray = Path()
      ..lineTo(1900, -90)
      ..lineTo(1900, 90)
      ..close();
    for (var i = 0; i < 12; i++) {
      c
        ..drawPath(ray, p..color = const Color(0x24FFFFFF))
        ..rotate(pi / 6);
    }
    c.restore();
  }

  static const _noteView = _Pose(
    910,
    470,
    zoom: 1.06,
    roll: -.085,
    pitch: .2,
    yaw: .1,
  );

  /// The banknote between [from] and [to] of its length, with the rest
  /// still, or again, on the roll.
  void note(double to, double from) {
    if (to <= from) return;
    final plane = _noteView.matrix;
    final left = _note.left + _note.width * from;
    final right = _note.left + _note.width * to;
    final open = Rect.fromLTRB(left, _note.top, right, _note.bottom);
    within(plane, () {
      shadow(RRect.fromRectXY(open, 2, 2), 46);
      c.drawImageRect(
        _banknote[false],
        Rect.fromLTRB(2370 * from, 0, 2370 * to, 1103),
        open,
        Paint()..filterQuality = FilterQuality.medium,
      );
      _stampDate(open);
    });
    if (to < 1) _rollOfGold(plane, right, 1 - to);
    if (from > 0) _rollOfGold(plane, left, from);
  }

  void _stampDate(Rect open) {
    final dated = this(_dated);
    if (dated == 0) return;
    c
      ..save()
      ..clipRect(open)
      ..translate(-330, 262)
      ..rotate(-.03)
      ..scale(1 + .6 * (1 - dated));
    const band = Rect.fromLTRB(-300, -56, 300, 56);
    c.drawRect(band, p..color = _night.withValues(alpha: dated));
    words("17 OCT 2017", 82, _paper, 0, -3, number: true);
    c.restore();
  }

  void _rollOfGold(Matrix4 plane, double x, double left) {
    final radius = 24 + 74 * sqrt(left);
    final area = Rect.fromLTRB(
      x - radius,
      _note.top - 14,
      x + radius,
      _note.bottom + 14,
    );
    within(plane.moved(0, 0, radius), () {
      shadow(RRect.fromRectXY(area, 12, 12), radius);
      fill(
        area,
        area.topLeft,
        area.topRight,
        const [
          Color(0xFFB9561B),
          Color(0xFFFFD774),
          _paper,
          Color(0xFFFFB02E),
          Color(0xFF9C3F17),
        ],
        const [0, .3, .42, .7, 1],
      );
      for (final y in [area.top, area.bottom]) {
        final end = Rect.fromCenter(
          center: Offset(x, y),
          width: 2 * radius,
          height: radius * .6,
        );
        c
          ..drawOval(end, p..color = const Color(0xFFFFE9A8))
          ..drawOval(
            end.deflate(radius * .22),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 4
              ..color = const Color(0xFFD9822B),
          );
      }
    });
  }

  void _photoOnTheDesk() {
    final pose = const _Pose(
      1700,
      1500,
      zoom: 1.2,
      roll: .3,
    ).towards(_screenshotRest, this(_photoBack)).matrix;
    within(pose, () => shadow(RRect.fromRectXY(_photo, 5, 5), 40));
    photo(pose, tiles: 0, named: true);
    pushpin(pose, 1, 1);
  }
}
