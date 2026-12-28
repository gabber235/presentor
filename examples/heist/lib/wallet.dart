part of "heist.dart";

/// The message of the talk as a real code, really damaged and really read
/// back: what the reader finds decides the tiles that repair the paper.
class _Wallet {
  _Wallet._() {
    for (final (x, y) in gaps) {
      for (final row in torn.skip(y).take(5)) {
        row.fillRange(x, x + 5, 0);
      }
    }
  }

  static const instruction = "When I reach for Send, yell STOP!";
  static const gaps = [(12, 9), (24, 13), (9, 20), (26, 25)];
  static final printed = _encode(instruction, 6);
  static final evidence = _Wallet._();

  final torn = [for (final line in printed.take(32)) Int8List.fromList(line)];
  final strip = [for (final line in printed.skip(32)) Int8List.fromList(line)];
  late final String message = _read([...torn, ...strip]);
  late final List<Int8List> repaired = _encode(message, 6);

  static List<Int8List> _encode(String text, int version) =>
      qr.Encoder.encode(
        text,
        qr.ErrorCorrectionLevel.h,
        hints: qr.EncodeHints()
          ..put(qr.EncodeHintType.qrVersion, version)
          ..put(qr.EncodeHintType.qrMaskPattern, 5),
      ).matrix!.bytes;

  static String _read(List<Int8List> joined) {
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
    return qr.QRCodeReader()
        .decode(qr.BinaryBitmap(qr.HybridBinarizer(photo)))
        .text;
  }
}

/// The dark squares of [tiles] as one shape, a unit to a square.
Path _squares(List<List<int>> tiles) {
  final all = Path();
  for (final (y, line) in tiles.indexed) {
    for (var x = 0; x < line.length; x++) {
      if (line[x] == 0) continue;
      final from = x;
      while (x + 1 < line.length && line[x + 1] != 0) {
        x++;
      }
      all.addRect(Rect.fromLTRB(from + 0, y + 0, x + 1, y + 1));
    }
  }
  return all;
}

/// The sheet of the talk around its own middle.
const _page = Rect.fromLTRB(-550, -410, 550, 410);

/// Where its square and the line of print below it stand on the page.
const _code = Rect.fromLTWH(-57, -300, 533, 533);
const _key = Rect.fromLTWH(-57, 286, 533, 52);

/// The part of the page the station covered.
final _patch = _code.inflate(20);

final _sharpPage = _Kept(2200, 1640, (f) => _printPage(f, blurred: false));
final _softPage = _Kept(2200, 1640, (f) => _printPage(f, blurred: true));

void _printPage(_Frame f, {required bool blurred, bool milky = true}) {
  final c = f.c
    ..scale(2)
    ..translate(550, 410);
  c.drawRect(_page, f.p..color = _paper);
  _printStub(f);
  final haze = blurred ? 17.0 : 0.0;
  c
    ..save()
    ..translate(_code.left, _code.top)
    ..scale(13)
    ..drawPath(
      _squares(_Wallet.printed),
      Paint()
        ..color = _night
        ..maskFilter = blurred
            ? ui.MaskFilter.blur(ui.BlurStyle.normal, haze / 13)
            : null,
    )
    ..restore();
  if (blurred && milky) f.milk(_patch);
  for (var i = 0; i < 16; i++) {
    c.drawRect(
      Rect.fromLTWH(_key.left + 4 + i * 33, _key.top + 4, 24, 44),
      Paint()
        ..color = _ink
        ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 13),
    );
  }
  f.milk(_key.inflate(16));
  _foldCorner(f);
}

void _printStub(_Frame f) {
  const stub = Rect.fromLTRB(-550, -410, -165, 410);
  final c = f.c
    ..drawRect(stub, f.p..color = _sun)
    ..save()
    ..clipRect(stub)
    ..translate(-357, -46);
  final ray = Path()
    ..lineTo(0, 700)
    ..lineTo(52, 700)
    ..close();
  for (var i = 0; i < 40; i++) {
    c
      ..rotate(pi / 20)
      ..drawPath(ray, f.p..color = const Color(0xFFFF9A2B));
  }
  c.restore();
  for (final d in [22.0, 32.0]) {
    c.drawRect(
      stub.deflate(d),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = d == 22 ? 5 : 1.6
        ..color = _ink,
    );
  }
  for (final (r, color) in [(158.0, _ink), (146.0, _sun), (140.0, _night)]) {
    c.drawCircle(const Offset(-357, -46), r, f.p..color = color);
  }
  f
    ..words(r"$", 226, _paper, -357, -60, number: true)
    ..words("1,000", 92, _ink, -357, 246, number: true, spacing: -2);
  for (final y in [-318.0, 336.0]) {
    for (var i = -3; i < 4; i++) {
      c
        ..save()
        ..translate(-357 + i * 38, y)
        ..rotate(pi / 4)
        ..drawRect(
          const Rect.fromLTRB(-7, -7, 7, 7),
          f.p..color = _ink,
        )
        ..restore();
    }
  }
  for (var i = 0; i < 17; i++) {
    c.drawLine(
      Offset(-165, -410.0 + i * 49),
      Offset(-165, -383.0 + i * 49),
      f.p
        ..color = _ink
        ..strokeWidth = 3,
    );
  }
}

/// The corner of the page folded over, in the colour of its back.
const _corner = 122.0;

void _foldCorner(_Frame f) {
  f.c
    ..drawPath(
      Path()
        ..moveTo(550 - _corner, -412)
        ..lineTo(552, -412)
        ..lineTo(552, -410 + _corner)
        ..close(),
      Paint()..blendMode = BlendMode.clear,
    )
    ..drawPath(
      Path()
        ..moveTo(550 - _corner, -410)
        ..lineTo(550 - _corner - 14, -410 + _corner + 22)
        ..lineTo(550, -410 + _corner)
        ..close(),
      Paint()
        ..color = const Color(0x7A5A2C12)
        ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 7),
    )
    ..drawPath(
      Path()
        ..moveTo(550 - _corner, -410)
        ..lineTo(550 - _corner, -410 + _corner)
        ..lineTo(550, -410 + _corner)
        ..close(),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(550 - _corner, -410 + _corner),
          const Offset(550 - _corner / 2, -410 + _corner / 2),
          [const Color(0xFFFFD766), const Color(0xFFF59A1C)],
        ),
    );
}

extension on _Frame {
  /// The milky glass the station laid over the secret.
  void milk(Rect area) {
    fill(area, area.topLeft, area.bottomRight, const [
      Color(0x66FFFFFF),
      Color(0x24FFFFFF),
      Color(0x3DFFFFFF),
    ], const [0, .55, 1]);
    c.drawRect(
      area.deflate(1),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0x99FFFFFF),
    );
  }
}
