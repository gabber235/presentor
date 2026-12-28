part of "heist.dart";

/// The admission ticket around its own middle, torn off at [_perforation].
const _ticket = Rect.fromLTRB(-550, -245, 550, 245);
const _perforation = 186.0;

/// The square of the ticket with its white margin, and the printed number.
const _ticketCode = Rect.fromLTWH(-356, -222, 348, 348);
const _ticketNumber = "1210 1710 2017";

/// Up to where the ticket shows once its number is cropped away.
const _cropLine = 138.0;

final _ticketFace = _Kept(2200, 980, (f) => _printTicket(f, covered: false));
final _coveredTicket = _Kept(2200, 980, (f) => _printTicket(f, covered: true));

void _printTicket(_Frame f, {required bool covered}) {
  final c = f.c
    ..scale(2)
    ..translate(550, 245);
  f.goldPaper(_ticket);
  final face = Path()
    ..fillType = PathFillType.evenOdd
    ..addRect(_ticket.inflate(4));
  for (final x in [_ticket.left, _ticket.right]) {
    face.addOval(Rect.fromCircle(center: Offset(x, 0), radius: 34));
  }
  c.drawRect(
    const Rect.fromLTRB(_perforation, -245, 550, 245),
    f.p..color = const Color(0xFFFF9A2B),
  );
  for (var i = 0; i < 18; i++) {
    c.drawCircle(
      Offset(_perforation, -238 + i * 28),
      6.5,
      f.p..color = const Color(0xFF7A3512),
    );
  }
  f.words("G12", 176, _night, 368, -4, number: true, weight: 800, spacing: -6);
  if (covered) {
    c.drawRect(_coverAll, f.p..color = _night);
    return;
  }
  c
    ..drawRect(_ticketCode, f.p..color = _white)
    ..save()
    ..translate(_ticketCode.left + 24, _ticketCode.top + 24)
    ..scale(12)
    ..drawPath(
      _squares(_Wallet._encode(_ticketNumber, 2)),
      f.p..color = _night,
    )
    ..restore();
  f.words(
    _ticketNumber,
    64,
    _night,
    _ticketCode.center.dx,
    190,
    number: true,
    weight: 700,
  );
}

/// The loose block over the code, and the one that covers all of it.
final _coverCode = _ticketCode.inflate(12);
const _coverAll = Rect.fromLTRB(-526, -234, 168, 234);

extension _TicketProps on _Frame {
  /// The picture of the ticket as it lies in the slide, shown down to
  /// [crop].
  void croppedTicket(Matrix4 plane, double crop, {bool covered = false}) {
    final area = Rect.fromLTRB(_ticket.left, _ticket.top, _ticket.right, crop);
    final card = RRect.fromRectXY(area, 2, 2);
    within(plane.moved(0, 0, -8), () => shadow(card, 16));
    sides(plane, card, 8, _sun, glow: .5);
    within(plane, () {
      c.drawImageRect(
        (covered ? _coveredTicket : _ticketFace)[dark],
        Rect.fromLTRB(0, 0, 2200, 2 * (crop + 245)),
        area,
        Paint()..filterQuality = FilterQuality.medium,
      );
    });
  }

  /// The bar that pulls the lower edge of the picture up and down.
  void cropBar(Matrix4 plane, double y, double seen) {
    if (seen == 0) return;
    for (final (x, wide) in [(0.0, 150.0), (-542.0, 60.0), (542.0, 60.0)]) {
      final bar = RRect.fromRectXY(
        Rect.fromCenter(center: Offset(x, y), width: wide * seen, height: 20),
        5,
        5,
      );
      within(plane, () => shadow(bar, 12));
      sides(plane.moved(0, 0, 16), bar, 16, const Color(0xFF17A78F));
      within(
        plane.moved(0, 0, 16),
        () => c.drawRRect(bar, p..color = _mint),
      );
    }
  }

  /// A loose block with its handles, floating [gap] above the picture.
  void looseBlock(
    Matrix4 plane,
    Rect area,
    double gap, {
    double thick = 34,
    double handles = 1,
  }) {
    final block = RRect.fromRectXY(area, 3, 3);
    within(plane, () => shadow(block, gap + .4 * thick));
    final top = plane.moved(0, 0, gap + thick);
    sides(top, block, thick, const Color(0xFF3A49B8), glow: .35);
    within(top, () => c.drawRRect(block, p..color = _night));
    if (handles == 0) return;
    for (final x in [area.left, area.center.dx, area.right]) {
      for (final y in [area.top, area.center.dy, area.bottom]) {
        if (Offset(x, y) == area.center) continue;
        final knob = RRect.fromRectXY(
          Rect.fromCenter(
            center: Offset(x, y),
            width: 22 * handles,
            height: 22 * handles,
          ),
          4,
          4,
        );
        sides(top.moved(0, 0, 8), knob, 8, const Color(0xFF8FA0D8));
        within(
          top.moved(0, 0, 8),
          () => c.drawRRect(knob, p..color = _white),
        );
      }
    }
  }

  /// A key with [word] on it, pressed [down].
  void sendKey(Matrix4 plane, double down) {
    final key = RRect.fromLTRBR(-196, -88, 196, 88, const Radius.circular(46));
    final well = key.inflate(20);
    within(plane, () {
      shadow(well, 18);
      c
        ..drawRRect(well, p..color = dark ? _ink : const Color(0xFF2B3C9E))
        ..drawRRect(
          well,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = const Color(0xFF7F9BFF),
        );
    });
    final high = 58 - 46 * down;
    final top = plane.moved(0, 0, high);
    sides(top, key, high, const Color(0xFFC23A1E), glow: .4);
    within(top, () {
      c
        ..drawRRect(key, p..color = const Color(0xFFFFB07A))
        ..drawRRect(
          key.deflate(6),
          Paint()
            ..shader = ui.Gradient.linear(
              const Offset(-80, -88),
              const Offset(60, 88),
              const [Color(0xFFFF9A4E), _red],
            ),
        );
      words("Send", 112, _night, 0, -6);
    });
  }

  /// A hand cut from card, the tip of its finger in the corner of [plane].
  void hand(Matrix4 plane, double height) {
    const parts = [
      (Rect.fromLTRB(392, -118, 640, 132), 22.0, 46.0, _blue),
      (Rect.fromLTRB(196, -92, 420, 112), 56.0, 34.0, _white),
      (Rect.fromLTRB(168, 46, 300, 104), 29.0, 46.0, _white),
      (Rect.fromLTRB(158, -8, 296, 52), 30.0, 52.0, _white),
      (Rect.fromLTRB(-6, -76, 300, -10), 33.0, 58.0, _white),
    ];
    for (final (area, round, _, _) in parts.take(2).followedBy([parts.last])) {
      within(plane, () {
        shadow(RRect.fromRectXY(area, round, round), height, strength: .55);
      });
    }
    for (final (area, round, high, color) in parts) {
      final piece = RRect.fromRectXY(area, round, round);
      final top = plane.moved(0, 0, height + high);
      sides(
        top,
        piece,
        high,
        color == _white ? const Color(0xFFB4BFEA) : color,
        glow: .3,
      );
      within(top, () {
        c.drawRRect(
          piece,
          Paint()
            ..shader = ui.Gradient.linear(
              area.topLeft,
              area.bottomLeft,
              color == _white
                  ? const [_white, Color(0xFFDDE4FA)]
                  : const [Color(0xFF6E8DFF), _blue],
            ),
        );
      });
    }
  }
}
