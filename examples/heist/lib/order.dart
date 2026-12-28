part of "heist.dart";

final _rollOver = _Move("paper rolls over", 0, 1, Curves.easeInOutCubic);

final _orderShots = [
  const _Shot(
    "code",
    13,
    "Scan it. Just text. Don’t tell me. Phones down.",
    [],
  ),
  _Shot("back", 3, "Everybody in on it?", [_rollOver]),
];

/// The one place where the whole picture stands still.
class _Order extends _Scene {
  const _Order();

  @override
  String get id => "order";

  @override
  bool get movesWhileWaiting => false;

  @override
  List<_Shot> get shots => _orderShots;

  @override
  void paint(_Frame frame) => frame.order();
}

/// Twenty whole pixels to a square and four squares of white around them.
const _codePose = _Pose(960, 540);

extension _PrivateJob on _Frame {
  void order() {
    desk();
    final over = this(_rollOver);
    if (over == 0) {
      lyingCode();
      return;
    }
    turningPaper(_codePose.matrix, over);
  }

  /// The code on the desk, as still as the desk.
  void lyingCode() {
    within(
      _codePose.matrix,
      () => shadow(RRect.fromRectXY(_sheetOfOurs, 1, 1), _paperHeight),
    );
    codePaper();
  }

  /// How far the sheet lies above the desk, as its shadow tells.
  static const _paperHeight = 26.0;

  /// The code a telephone has to read: ink on white and nothing else.
  void codePaper() => c
    ..drawRect(_sheetOfOurs.shift(const Offset(960, 540)), p..color = _white)
    ..save()
    ..translate(550, 130)
    ..scale(_unit)
    ..drawPath(
      _repairedInk,
      Paint()
        ..color = const Color(0xFF000000)
        ..isAntiAlias = false,
    )
    ..restore();

  static final _repairedInk = _squares(_Wallet.evidence.repaired);

  /// The sheet, [over] from its code to the order on its back. It turns the
  /// way the door of the vault did.
  void turningPaper(Matrix4 pose, double over) {
    final front = over < .5;
    final swing = sin(pi * over);
    final wide = _sheetOfOurs.width * cos(pi * over).abs();
    within(pose, () {
      shadow(
        RRect.fromRectXY(
          Rect.fromCenter(center: Offset.zero, width: wide, height: 980),
          2,
          2,
        ),
        _paperHeight + 70 * swing,
      );
    });
    sheet(
      pose.clone()..rotateY(-pi * (front ? over : over - 1)),
      _sheetOfOurs,
      (front ? _codeSide : _orderSide)[dark],
      (x, y) => (front ? 1 : -1) * swing * (.1 * x * x / 490 + .07 * y),
    );
  }
}

final _codeSide = _Kept(980, 980, (f) {
  f.c.translate(-470, -50);
  f.codePaper();
});

/// The back of the sheet says what the reader found on the front.
final _orderSide = _Kept(1960, 1960, (f) {
  final c = f.c
    ..scale(2)
    ..translate(490, 490);
  f.goldPaper(_sheetOfOurs);
  for (final d in [26.0, 37.0]) {
    c.drawRect(
      _sheetOfOurs.deflate(d),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = d == 26 ? 6 : 2
        ..color = _ink,
    );
  }
  final said = _Wallet.evidence.message.split(" ");
  final lines = [
    (said.take(3).join(" "), 138.0, -218.0),
    (said.skip(3).take(2).join(" "), 138.0, -58.0),
    (said.skip(5).join(" "), 176.0, 160.0),
  ];
  c.rotate(-.075);
  for (final (line, height, y) in lines) {
    f.words(line, height, _ink, 0, y, italic: true);
  }
});

extension on _Frame {
  /// Bright yellow paper with the rays of the banknote in it.
  void goldPaper(Rect area) {
    c
      ..save()
      ..clipRect(area)
      ..drawRect(area, p..color = _sun)
      ..translate(area.center.dx, area.center.dy);
    final ray = Path()
      ..lineTo(1400, -52)
      ..lineTo(1400, 52)
      ..close();
    for (var i = 0; i < 42; i++) {
      c
        ..drawPath(ray, p..color = const Color(0x55FFE08A))
        ..rotate(2 * pi / 42);
    }
    c.restore();
  }
}
