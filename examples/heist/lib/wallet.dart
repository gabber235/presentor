part of "heist.dart";

class _Wallet {
  _Wallet() {
    for (final (x, y) in gaps) {
      for (final row in torn.skip(y).take(5)) {
        row.fillRange(x, x + 5, 0);
      }
    }
  }

  static const instruction = "When I reach for Send, yell STOP!";
  static final printed = encode(instruction);
  static List<Int8List> encode(String text) => qr.Encoder.encode(
    text,
    qr.ErrorCorrectionLevel.h,
    hints: qr.EncodeHints()
      ..put(qr.EncodeHintType.qrVersion, 6)
      ..put(qr.EncodeHintType.qrMaskPattern, 5),
  ).matrix!.bytes;
  static final ink = _squares(printed);
  static final evidence = _Wallet();
  static const gaps = [(12, 9), (24, 13), (9, 20), (26, 25)];
  final torn = [for (final line in printed.take(32)) Int8List.fromList(line)];
  final edge = [for (final line in printed.skip(32)) Int8List.fromList(line)];

  late final String message = _read([...torn, ...edge]);
  late final repaired = _squares(encode(message));
  late final fragment = _squares(torn);
  late final strip = _squares(edge);

  String _read(List<Int8List> joined) {
    const scale = 5;
    const side = 49 * scale;
    final pixels = Int32List(side * side)..fillRange(0, side * side, -1);
    for (final (y, line) in joined.indexed) {
      for (final (x, value) in line.indexed) {
        if (value == 0) continue;
        final start = ((y + 4) * side + x + 4) * scale;
        for (var i = 0; i < scale; i++) {
          final from = start + i * side;
          pixels.fillRange(from, from + scale, -16777216);
        }
      }
    }
    final photo = qr.RGBLuminanceSource(side, side, pixels);
    final reader = qr.QRCodeReader();
    return reader.decode(qr.BinaryBitmap(qr.HybridBinarizer(photo))).text;
  }

  static Path _squares(List<Int8List> tiles) {
    final all = Path();
    for (var y = 0; y < tiles.length; y++) {
      for (var x = 0; x < 41; x++) {
        if (tiles[y][x] != 0) {
          all.addRect(Rect.fromLTWH(x.toDouble(), y.toDouble(), 1, 1));
        }
      }
    }
    return all;
  }

  static final face = _print();
  static ui.Image _print() {
    final film = ui.PictureRecorder();
    final c = Canvas(film)
      ..scale(2)
      ..translate(550, 410);
    final p = Paint();
    c
      ..drawRect(const Rect.fromLTRB(-550, -410, 550, 410), p..color = _paper)
      ..drawRect(const Rect.fromLTRB(-550, -410, -165, 410), p..color = _sun)
      ..save()
      ..clipRect(const Rect.fromLTRB(-550, -410, -165, 410))
      ..translate(-350, -14);
    for (var i = 0; i < 32; i++) {
      c
        ..rotate(pi / 16)
        ..drawPath(
          Path()
            ..lineTo(0, 500)
            ..lineTo(39, 500)
            ..close(),
          p..color = const Color(0xFFFF8A26),
        );
    }
    c.drawCircle(Offset.zero, 140, p..color = _night);
    _Engraving(r"$", 215, _paper, number: true).stamp(c, 0, -13);
    c.restore();
    _Engraving("Bitcoin", 58, _ink).stamp(c, -355, -314);
    _Engraving("Cash", 58, _ink).stamp(c, -355, -253);
    _Engraving("1,000", 86, _ink, number: true).stamp(c, -355, 258);
    for (var i = 0; i < 17; i++) {
      c.drawLine(
        Offset(-165, -410.0 + i * 49),
        Offset(-165, -383.0 + i * 49),
        p
          ..color = _ink
          ..strokeWidth = 3,
      );
    }
    c
      ..save()
      ..translate(-57, -300)
      ..scale(13)
      ..drawPath(
        ink,
        p
          ..color = _night
          ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 1.3),
      )
      ..restore();
    for (var i = 0; i < 16; i++) {
      c.drawRect(
        Rect.fromLTWH(-58 + i * 33, 290, 24, 44),
        p
          ..color = _ink
          ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 14),
      );
    }
    c
      ..drawRect(
        const Rect.fromLTRB(-550, -410, 550, 410),
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(-550, -400),
            const Offset(450, -389),
            [
              const Color(0x20FFFFFF),
              const Color(0x1800004F),
              const Color(0x4CFFFEFE),
              const Color(0x00FFFFFF),
              const Color(0x132A1034),
            ],
            [0, .37, .38, .48, 1],
          ),
      )
      ..drawPath(
        Path()
          ..moveTo(430, -410)
          ..lineTo(523, -298)
          ..lineTo(550, -320)
          ..lineTo(550, -410)
          ..close(),
        Paint()..color = const Color(0x609F5526),
      )
      ..drawPath(
        Path()
          ..moveTo(430, -410)
          ..lineTo(550, -300)
          ..lineTo(550, -410)
          ..close(),
        Paint()..color = _sun,
      );
    final picture = film.endRecording();
    final page = picture.toImageSync(2200, 1640);
    picture.dispose();
    return page;
  }
}
