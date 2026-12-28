part of "heist.dart";

extension on _Desk {
  void piece() {
    c
      ..save()
      ..transform(
        (Matrix4.identity()
              ..translateByDouble(616, 512, 0, 1)
              ..rotateZ(-.10)
              ..multiply(Matrix4.identity()..setEntry(3, 2, -1 / 2600))
              ..rotateX(.21)
              ..rotateY(-.1))
            .storage,
      )
      ..drawRect(
        const Rect.fromLTRB(-438, -418, 513, 542),
        Paint()
          ..color = const Color(0x9E030324)
          ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 27),
      )
      ..drawRect(const Rect.fromLTRB(-473, -457, 477, 503), p..color = _sun)
      ..drawRect(const Rect.fromLTRB(-473, -471, 477, 490), p..color = _paper)
      ..drawRect(const Rect.fromLTRB(-450, -448, 454, 466), p..color = _ink)
      ..translate(-429, -429)
      ..scale(21)
      ..drawRect(const Rect.fromLTWH(0, 0, 41, 32), p..color = _paper)
      ..drawPath(clue.fragment, p..color = _night);
    for (final (x, y) in _Wallet.gaps) {
      c.drawRect(
        Rect.fromLTWH(x.toDouble(), y.toDouble(), 5, 5),
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(x.toDouble(), y.toDouble()),
            Offset(x + 1.6, y + 5),
            [_night, _blue, _mint],
            [0, .8, 1],
          ),
      );
      for (var i = 1; i < 5; i++) {
        c
          ..drawLine(
            Offset(x + i.toDouble(), y.toDouble()),
            Offset(x + i.toDouble(), y + 5),
            p
              ..color = const Color(0x88223696)
              ..strokeWidth = .08,
          )
          ..drawLine(
            Offset(x.toDouble(), y + i.toDouble()),
            Offset(x + 5, y + i.toDouble()),
            p,
          );
      }
    }
    c.drawRect(
      const Rect.fromLTWH(0, 32, 41, 9),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, 32),
          const Offset(0, 41),
          [_night, _blue],
          [0, 1],
        ),
    );
    for (var i = 0; i < 41; i++) {
      c.drawRect(Rect.fromLTWH(i + .2, 40.5, .65, .31), p..color = _mint);
    }
    c
      ..restore()
      ..save()
      ..translate(1646, 92)
      ..rotate(pi / 2 + .102)
      ..scale(21)
      ..drawRect(
        const Rect.fromLTRB(2, -3.3, 44, 8),
        Paint()
          ..color = const Color(0xB3090A2D)
          ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 1.3),
      )
      ..drawRect(const Rect.fromLTRB(-.45, -1.7, 42.4, 9), p..color = _sun);
    printStrip();
    c.restore();
  }

  void order() {
    c
      ..drawPaint(p..color = dark ? _night : _white)
      ..drawRect(const Rect.fromLTWH(470, 50, 980, 980), p..color = _white)
      ..save()
      ..translate(550, 130)
      ..scale(20)
      ..drawPath(
        clue.repaired,
        Paint()
          ..color = const Color(0xFF000000)
          ..isAntiAlias = false,
      )
      ..restore();
  }

  void admission({required bool flat}) {
    final face = Path()
      ..fillType = PathFillType.evenOdd
      ..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTRB(-680, -292, 680, 292),
          const Radius.circular(33),
        ),
      );
    for (var i = 0; i < 17; i++) {
      face.addOval(
        Rect.fromCircle(center: Offset(87, -277 + 34.0 * i), radius: 9),
      );
    }
    c
      ..drawPath(
        face.shift(const Offset(14, 26)),
        p..color = const Color(0xFFAB4629),
      )
      ..drawPath(
        face,
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(-605, -220),
            const Offset(618, 284),
            [_sun, const Color(0xFFFFDC6D), _sun],
            [0, .49, 1],
          ),
      )
      ..save()
      ..clipRect(const Rect.fromLTRB(122, -292, 680, 292))
      ..translate(397, -8);
    final engraving = Path();
    for (var i = 0; i < 36; i++) {
      final angle = i * pi / 18;
      engraving
        ..moveTo(0, 0)
        ..lineTo(540 * cos(angle), 540 * sin(angle))
        ..lineTo(540 * cos(angle + .073), 540 * sin(angle + .073))
        ..close();
    }
    c.drawPath(engraving, p..color = const Color(0x59FF6F2F));
    _Engraving(
      "G12",
      248,
      _night,
      number: true,
      weight: 800,
      spacing: -13,
    ).stamp(c, -12, 0);
    c.restore();
    if (flat) {
      c.drawRect(const Rect.fromLTRB(-614, -235, 16, 235), p..color = _night);
      return;
    }
    c
      ..save()
      ..translate(-514, -225)
      ..scale(9.8)
      ..drawPath(clue.fragment, p..color = _night)
      ..restore()
      ..drawRect(
        const Rect.fromLTRB(-680, 164, 58, 292),
        p..color = const Color(0xFF8F6621),
      );
    for (var i = 0; i < 16; i++) {
      c.drawRect(Rect.fromLTWH(-568 + i * 34, 195, 22, 55), p..color = _ink);
    }
    c
      ..drawLine(
        const Offset(-770, 161),
        const Offset(85, 161),
        p
          ..color = _paper
          ..strokeWidth = 6,
      )
      ..drawRect(
        const Rect.fromLTRB(-650, -256, 0, 139),
        Paint()
          ..color = const Color(0xBB200835)
          ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 22),
      );
    const cover = Rect.fromLTRB(-679, -300, -32, 102);
    c
      ..drawRect(cover, p..color = _night)
      ..drawRect(
        cover,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..color = _mint,
      );
    for (final point in [
      cover.topLeft,
      cover.topRight,
      cover.bottomRight,
      cover.bottomLeft,
    ]) {
      c.drawRect(
        Rect.fromCenter(center: point, width: 31, height: 31),
        p..color = _paper,
      );
    }
  }

  void send() {
    c
      ..save()
      ..transform(
        (Matrix4.identity()
              ..translateByDouble(818, 438, 0, 1)
              ..rotateZ(-.144)
              ..multiply(Matrix4.identity()..setEntry(3, 2, -1 / 3100))
              ..rotateY(.315)
              ..rotateX(.29))
            .storage,
      )
      ..drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTRB(-802, -381, 842, 477),
          const Radius.circular(44),
        ),
        p..color = _night,
      )
      ..drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTRB(-814, -414, 830, 426),
          const Radius.circular(44),
        ),
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(-814, -414),
            const Offset(830, 426),
            [_blue, _grape, const Color(0xFF29267B)],
            [0, .54, 1],
          ),
      );
    admission(flat: false);
    c
      ..restore()
      ..save()
      ..translate(1363, 848)
      ..rotate(-.08);
    const area = Rect.fromLTRB(-348, -139, 348, 139);
    final key = RRect.fromRectAndRadius(area, const Radius.circular(66));
    c
      ..drawRRect(
        key.shift(const Offset(18, 73)),
        Paint()
          ..color = const Color(0xC806042C)
          ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 20),
      )
      ..drawRRect(
        key.shift(const Offset(4, 38)),
        p..color = const Color(0xFF8B2746),
      )
      ..drawRRect(
        key,
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(-5, -149),
            const Offset(12, 65),
            [const Color(0xFFFFA03E), _red],
          ),
      );
    _Engraving("Send", 153, _night).stamp(c, 0, -12);
    c
      ..restore()
      ..save()
      ..translate(1533, 650)
      ..rotate(.31);
    final pointer = Path()
      ..lineTo(177, -383)
      ..lineTo(220, -223)
      ..lineTo(459, -379)
      ..lineTo(535, -257)
      ..lineTo(290, -110)
      ..lineTo(450, -6)
      ..close();
    c
      ..drawPath(
        pointer.shift(const Offset(18, 44)),
        p..color = const Color(0x9B05052C),
      )
      ..drawPath(
        pointer,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 30
          ..strokeJoin = StrokeJoin.round
          ..color = _night,
      )
      ..drawPath(pointer, p..color = _paper)
      ..drawPath(
        Path()
          ..lineTo(219, -223)
          ..lineTo(290, -110)
          ..close(),
        p..color = _mint,
      )
      ..restore();
  }

  void attachment() {
    c
      ..save()
      ..translate(858, 838)
      ..rotate(.10)
      ..drawPath(
        Path()
          ..moveTo(-970, -319)
          ..lineTo(0, -829)
          ..lineTo(970, -319)
          ..lineTo(970, 664)
          ..lineTo(-970, 664)
          ..close(),
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(0, -812),
            const Offset(0, 137),
            [_grape, _blue, _night],
            [0, .43, 1],
          ),
      )
      ..restore()
      ..save()
      ..translate(985, 463)
      ..rotate(-.113)
      ..drawRect(
        const Rect.fromLTRB(-734, -364, 767, 448),
        Paint()
          ..color = const Color(0xB409082C)
          ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 29),
      )
      ..drawRect(const Rect.fromLTRB(-747, -440, 747, 384), p..color = _white);
    _Engraving("G12.png", 74, _ink, number: true).stamp(c, -496, -377);
    admission(flat: true);
    c
      ..restore()
      ..save()
      ..translate(858, 838)
      ..rotate(.10)
      ..drawPath(
        Path()
          ..moveTo(-970, -319)
          ..lineTo(-2, 133)
          ..lineTo(970, -319)
          ..lineTo(970, 664)
          ..lineTo(-970, 664)
          ..close(),
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(-655, -30),
            const Offset(579, 370),
            [const Color(0xFF6596FF), _blue, const Color(0xFF2C2597)],
            [0, .4, 1],
          ),
      )
      ..drawPath(
        Path()
          ..moveTo(-970, 571)
          ..lineTo(-37, 1)
          ..lineTo(970, 571)
          ..close(),
        p..color = _grape,
      )
      ..drawPath(
        Path()
          ..moveTo(-970, -319)
          ..lineTo(0, 144)
          ..lineTo(970, -319),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 10
          ..color = _mint,
      )
      ..restore();
  }
}
