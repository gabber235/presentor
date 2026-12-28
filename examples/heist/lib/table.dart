part of "heist.dart";

extension on _Desk {
  void mail() {
    c
      ..save()
      ..transform(
        (Matrix4.identity()
              ..translateByDouble(612, 570, 0, 1)
              ..rotateZ(-.18)
              ..multiply(Matrix4.identity()..setEntry(3, 2, -1 / 2900))
              ..rotateX(.34)
              ..rotateY(.18))
            .storage,
      );
    const letter = Rect.fromLTRB(-655, -300, 655, 386);
    c
      ..drawRect(
        letter.shift(const Offset(35, 68)),
        Paint()
          ..color = const Color(0xB5070A32)
          ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 27),
      )
      ..drawRect(letter, p..color = _sun)
      ..drawPath(
        Path()
          ..moveTo(-655, -300)
          ..lineTo(0, -746)
          ..lineTo(655, -300)
          ..close(),
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(0, -625),
            const Offset(0, -285),
            [_sun, const Color(0xFFD04C2F)],
          ),
      )
      ..drawRect(const Rect.fromLTRB(-595, -440, 595, 321), p..color = _paper);
    for (var i = 0; i < 21; i++) {
      c.drawRect(
        Rect.fromLTWH(-554 + 54.0 * i, -415, 22, 22),
        p..color = _night,
      );
    }
    for (final y in [-214.0, -52.0, 110.0]) {
      c.drawLine(
        Offset(-550, y),
        Offset(552, y),
        p
          ..color = const Color(0xFFA8A7B7)
          ..strokeWidth = 4,
      );
    }
    _Engraving("Michel Sassano", 89, _ink).stamp(c, -200, -292);
    c
      ..drawPath(
        Path()
          ..moveTo(-655, -231)
          ..lineTo(-18, 126)
          ..lineTo(655, -231)
          ..lineTo(655, 386)
          ..lineTo(-655, 386)
          ..close(),
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(-510, -150),
            const Offset(300, 336),
            [_sun, const Color(0xFFFF7628)],
          ),
      )
      ..drawPath(
        Path()
          ..moveTo(-655, 386)
          ..lineTo(-30, -18)
          ..lineTo(655, 386)
          ..close(),
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(-354, 0),
            const Offset(310, 381),
            [_paper, _sun],
          ),
      )
      ..save();
    _Engraving("C", 93, _blue, italic: true).stamp(c, -342, -141);
    c
      ..translate(-274, -96)
      ..rotate(.31)
      ..drawRect(
        const Rect.fromLTWH(147, -5, 963, 93),
        Paint()
          ..color = const Color(0x8B080F3D)
          ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 17),
      );
    pencil();
    c
      ..restore()
      ..restore()
      ..save()
      ..translate(907, 239)
      ..rotate(.23)
      ..drawRect(
        const Rect.fromLTWH(38, 75, 915, 554),
        Paint()
          ..color = const Color(0xAF0A072D)
          ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 34),
      )
      ..drawRect(const Rect.fromLTWH(0, 0, 915, 554), p..color = _white)
      ..drawRect(
        const Rect.fromLTWH(27, 27, 861, 355),
        Paint()
          ..shader = ui.Gradient.linear(Offset.zero, const Offset(730, 362), [
            _blue,
            _ink,
          ]),
      )
      ..save()
      ..translate(78, 128)
      ..scale(18.5);
    printStrip();
    c.restore();
    _Engraving("Clément Storck", 92, _ink, italic: true).stamp(c, 442, 460);
    c
      ..drawCircle(
        const Offset(793, 49),
        57,
        p..color = const Color(0x91070B30),
      )
      ..drawCircle(
        const Offset(785, 46),
        47,
        p..color = const Color(0xFF812652),
      )
      ..drawCircle(const Offset(781, 30), 47, p..color = _red)
      ..drawCircle(const Offset(768, 15), 11, p..color = _paper)
      ..restore();
  }

  void drawer() {
    c
      ..save()
      ..translate(962, 489)
      ..rotate(-.088)
      ..drawRect(
        const Rect.fromLTRB(-1240, -700, 1260, 820),
        p..color = dark ? _night : const Color(0xFF5C75C0),
      )
      ..drawRect(
        const Rect.fromLTRB(-768, -440, 768, -184),
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(0, -420),
            const Offset(0, -175),
            [_night, const Color(0xFF2C3891)],
          ),
      );
    _Engraving("Bitcoin", 138, const Color(0xFFA4BDF7)).stamp(c, 0, -316);
    c.drawPath(
      Path()
        ..moveTo(-768, -184)
        ..lineTo(768, -184)
        ..lineTo(1100, 163)
        ..lineTo(-1100, 163)
        ..close(),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(-60, -190),
          const Offset(18, 166),
          [
            const Color(0xFF162071),
            if (dark) const Color(0xFF455DC6) else const Color(0xFF819FFF),
            _ink,
          ],
          [0, .69, 1],
        ),
    );
    for (var i = -5; i <= 5; i++) {
      c.drawLine(
        Offset(i * 149, -184),
        Offset(i * 216, 163),
        p
          ..strokeWidth = 3
          ..color = const Color(0x4421284F),
      );
    }
    for (final i in [-1, 1]) {
      c.drawPath(
        Path()
          ..moveTo(i * 768, -184)
          ..lineTo(i * 768, -520)
          ..lineTo(i * 1110, -670)
          ..lineTo(i * 1100, 162)
          ..close(),
        p..color = i == 1 ? _ink : _blue,
      );
    }
    c
      ..drawPath(
        Path()
          ..moveTo(-740, -184)
          ..lineTo(-411, -184)
          ..lineTo(590, 163)
          ..lineTo(-154, 163)
          ..close(),
        p..color = const Color(0x3487FFFF),
      )
      ..drawOval(
        const Rect.fromLTRB(-406, 18, -20, 96),
        Paint()
          ..color = const Color(0xB50C082A)
          ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 10),
      )
      ..save()
      ..translate(-359, -44)
      ..rotate(.5)
      ..scale(.64, 1)
      ..drawCircle(const Offset(27, -5), 121, p..color = _red)
      ..drawCircle(
        Offset.zero,
        121,
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(-70, -95),
            const Offset(55, 114),
            [_paper, _sun, _red],
            [0, .58, 1],
          ),
      )
      ..drawCircle(
        Offset.zero,
        99,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..color = _ink,
      );
    _Engraving(r"$", 150, _ink, number: true).stamp(c, 0, -6);
    c
      ..restore()
      ..drawRect(const Rect.fromLTRB(-1150, 159, 1150, 228), p..color = _night)
      ..drawRect(
        const Rect.fromLTRB(-1150, 201, 1150, 254),
        Paint()
          ..color = _sun
          ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 39),
      )
      ..drawRect(const Rect.fromLTRB(-1150, 210, 1150, 238), p..color = _paper)
      ..drawRect(
        const Rect.fromLTRB(-1150, 232, 1150, 811),
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(-85, 231),
            const Offset(-28, 594),
            [_sun, const Color(0xFFFF7335), _grape, const Color(0xFF36298D)],
            [0, .06, .27, 1],
          ),
      );
    _Engraving("Bitcoin Cash", 183, _paper, italic: true).stamp(c, 0, 402);
    c.restore();
  }

  void grid() {
    c
      ..save()
      ..transform(
        (Matrix4.identity()
              ..translateByDouble(228, 55, 0, 1)
              ..rotateZ(.114)
              ..multiply(Matrix4.identity()..setEntry(3, 2, -1 / 2900))
              ..rotateY(-.04)
              ..rotateX(.44))
            .storage,
      )
      ..drawRect(const Rect.fromLTWH(42, 72, 2060, 1460), p..color = _night)
      ..drawRect(
        const Rect.fromLTWH(0, 0, 2060, 1460),
        p..color = dark ? const Color(0xFF313989) : const Color(0xFFE2EBFF),
      )
      ..drawRect(const Rect.fromLTWH(0, 0, 2060, 113), p..color = _mint)
      ..drawRect(const Rect.fromLTWH(0, 0, 113, 1460), p..color = _mint);
    for (var i = 0; i < 15; i++) {
      final d = 113 + 119.0 * i;
      c
        ..drawLine(
          Offset(d, 0),
          Offset(d, 1090),
          p
            ..color = dark ? const Color(0xFF748EF3) : const Color(0xFF8092CF)
            ..strokeWidth = 3,
        )
        ..drawLine(Offset(0, d), Offset(2060, d), p);
      _Engraving(
        String.fromCharCode(65 + i),
        68,
        _ink,
        number: true,
      ).stamp(c, d + 57, 55);
      _Engraving("${i + 1}", 64, _ink, number: true).stamp(c, 55, d + 55);
      for (var j = 0; j < 9; j++) {
        if (j > 2 && i > 2) continue;
        final tile = Rect.fromLTWH(d + 4, 117 + 119.0 * j, 111, 111);
        c.drawRect(tile, p..color = _paper);
        if (_Wallet.printed[j][i] == 1) {
          c.drawRect(tile.deflate(5), p..color = _night);
        }
      }
    }
    const cell = Rect.fromLTWH(470, 470, 119, 119);
    c
      ..drawRect(
        cell,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 12
          ..color = _mint,
      )
      ..drawRect(const Rect.fromLTWH(572, 572, 32, 32), p..color = _mint)
      ..save()
      ..translate(522, 536)
      ..rotate(-.24)
      ..drawRect(
        const Rect.fromLTWH(135, -16, 958, 127),
        Paint()
          ..color = const Color(0x7804002A)
          ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 13),
      );
    pencil();
    c
      ..restore()
      ..restore()
      ..save()
      ..translate(1092, 669)
      ..rotate(-.13)
      ..scale(23)
      ..drawRect(const Rect.fromLTWH(-1, .54, 43, 11), p..color = _night);
    printStrip();
    c.restore();
  }

  void bolts() {
    c
      ..save()
      ..transform(
        (Matrix4.identity()
              ..translateByDouble(944, 497, 0, 1)
              ..rotateZ(-.21)
              ..multiply(Matrix4.identity()..setEntry(3, 2, -1 / 2580))
              ..rotateY(.37)
              ..rotateX(.42))
            .storage,
      );
    for (final x in [-612.0, 535.0]) {
      c
        ..drawRect(Rect.fromLTWH(x, -1060, 380, 2120), p..color = _night)
        ..drawRect(
          Rect.fromLTWH(x - 45, -1060, 377, 2120),
          Paint()
            ..shader = ui.Gradient.linear(
              Offset(x - 45, 0),
              Offset(x + 330, 0),
              [const Color(0xFF748DFF), _blue, const Color(0xFF363FA9)],
              [0, .17, 1],
            ),
        );
      for (var j = -3; j < 4; j++) {
        c
          ..drawCircle(Offset(x + 268, j * 276), 19, p..color = _ink)
          ..drawCircle(
            Offset(x + 269, j * 276 - 5),
            14,
            p..color = const Color(0xFFA2B6FE),
          );
      }
    }
    for (var i = 0; i < 4; i++) {
      final jam = i == 3;
      c
        ..save()
        ..translate(0, -444.0 + i * 278)
        ..drawRect(const Rect.fromLTRB(303, -92, 713, 128), p..color = _night)
        ..drawRect(
          const Rect.fromLTRB(324, -71, 690, 111),
          p..color = jam ? _sun : _mint,
        )
        ..drawRect(
          const Rect.fromLTRB(335, -57, 678, 111),
          p..color = jam ? _paper : _ink,
        )
        ..translate(jam ? -385 : 0, 0)
        ..drawRect(
          const Rect.fromLTRB(-1170, -5, 646, 161),
          Paint()
            ..color = const Color(0xBB040534)
            ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 28),
        )
        ..drawRect(
          const Rect.fromLTRB(-1095, -98, 641, 109),
          Paint()
            ..shader = ui.Gradient.linear(
              const Offset(0, 25),
              const Offset(0, 111),
              jam
                  ? [_red, const Color(0xFF882450)]
                  : [_blue, const Color(0xFF2F227C)],
            ),
        );
      for (var j = 0; j < 12; j++) {
        final x = 492.0 - j * 146;
        final tile = Rect.fromLTWH(x, -124, 143, 147);
        c.drawRect(
          tile,
          p
            ..color = jam
                ? _sun
                : j % 3 == 0
                ? _mint
                : _paper,
        );
        if (j == 0 || _Wallet.printed[i + 32][j + 13] == 1) {
          c.drawRect(tile.deflate(19), p..color = _night);
        }
        c.drawLine(
          tile.bottomLeft.translate(22, 33),
          tile.bottomRight.translate(-22, 33),
          p
            ..strokeWidth = 7
            ..color = jam ? _sun : _mint,
        );
      }
      c.restore();
    }
    c
      ..save()
      ..translate(-643, -469)
      ..scale(.86)
      ..rotate(.2);
    for (var i = 4; i >= 0; i--) {
      c.drawCircle(
        Offset(i * 6, i * 12),
        270,
        p..color = i == 0 ? _mint : _night,
      );
    }
    c.drawCircle(Offset.zero, 247, p..color = _ink);
    for (var i = 0; i < 48; i++) {
      c
        ..drawLine(
          const Offset(0, 189),
          const Offset(0, 227),
          p
            ..color = _paper
            ..strokeWidth = 6,
        )
        ..rotate(pi / 24);
    }
    c
      ..drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTRB(-42, -178, 42, 178),
          const Radius.circular(24),
        ),
        p..color = _sun,
      )
      ..restore()
      ..restore();
  }

  void prize() {
    c
      ..save()
      ..translate(942, 491)
      ..rotate(-.112)
      ..drawRect(const Rect.fromLTRB(-1097, -637, 742, 756), p..color = _blue)
      ..drawRect(const Rect.fromLTRB(-966, -483, 572, 557), p..color = _ink)
      ..drawRect(
        const Rect.fromLTRB(-920, -430, 510, 516),
        Paint()
          ..shader = ui.Gradient.radial(
            const Offset(-415, -72),
            883,
            [_sun, _red, _night],
            [0, .55, 1],
          ),
      )
      ..save()
      ..translate(-840, -416)
      ..scale(1.03);
    _Vault(c, 0, dark).cash();
    c
      ..restore()
      ..save()
      ..translate(-141, 339)
      ..rotate(-.18)
      ..drawRect(const Rect.fromLTRB(-30, -9, 495, 96), p..color = _night);
    _Engraving("17 OCT 2017", 62, _paper, number: true).stamp(c, 231, 39);
    c
      ..restore()
      ..restore()
      ..save()
      ..translate(476, -122)
      ..scale(1.14);
    _Vault(c, 1.52, dark).plate();
    c
      ..restore()
      ..save()
      ..translate(120, 841)
      ..rotate(.105)
      ..scale(16);
    printStrip();
    c.restore();
  }
}
