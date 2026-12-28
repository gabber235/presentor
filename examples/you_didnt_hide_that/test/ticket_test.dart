import "dart:io";
import "dart:typed_data";
import "dart:ui" as ui;

import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";
import "package:you_didnt_hide_that/pixels.dart";

const _ink = Color(0xFF141414);
const _white = Color(0xFFFFFFFF);

void _text(
  Canvas canvas,
  String text,
  Offset center,
  double size, {
  bool digit = false,
}) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontFamily: ibmPlexSansFamily,
        fontStyle: digit ? FontStyle.italic : FontStyle.normal,
        fontVariations: [FontVariation("wght", digit ? 550 : 700)],
        color: digit ? _ink : _white,
        fontSize: size,
        height: 1,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  painter.paint(canvas, center - Offset(painter.width / 2, painter.height / 2));
  painter.dispose();
}

Future<ui.Image> _draw({bool alphabet = false}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..drawColor(_white, BlendMode.src);
  final text = alphabet ? "0123456789" : passCode;
  if (!alphabet) {
    final paint = Paint()..color = SlidePalette.blue;
    canvas
      ..drawRect(const Rect.fromLTWH(0, 0, 192, 144), paint)
      ..drawCircle(const Offset(93, 56), 41, paint..color = SlidePalette.sun)
      ..drawCircle(const Offset(75, 42), 34, paint..color = SlidePalette.blue)
      ..save()
      ..translate(96, 59)
      ..rotate(-.43)
      ..drawArc(
        const Rect.fromLTWH(-80, -15, 160, 30),
        -.33,
        3.8,
        false,
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..color = SlidePalette.mint,
      )
      ..restore();
    for (final point in const [
      Offset(36, 33),
      Offset(61, 56),
      Offset(147, 24),
      Offset(155, 87),
    ]) {
      canvas
        ..save()
        ..translate(point.dx, point.dy)
        ..rotate(.7854)
        ..drawRect(
          const Rect.fromLTWH(-4, -4, 8, 8),
          paint
            ..style = PaintingStyle.fill
            ..color = _white,
        )
        ..restore();
    }
    _text(canvas, "MOON PASS", const Offset(96, 119), 24);
    for (final x in [0.0, 192.0]) {
      canvas.drawCircle(Offset(x, 144), 10, paint..blendMode = BlendMode.clear);
    }
  }
  for (var i = 0; i < text.length; i++) {
    canvas
      ..save()
      ..clipRect(
        Rect.fromLTWH(
          (alphabet ? 0 : 48) + 24.0 * i,
          alphabet ? 0 : 156,
          24,
          40,
        ),
      );
    _text(
      canvas,
      text[i],
      Offset((alphabet ? 12 : 60) + 24.0 * i, alphabet ? 20 : 176),
      40,
      digit: true,
    );
    canvas.restore();
  }
  final picture = recorder.endRecording();
  final image = await picture.toImage(
    alphabet ? 240 : 192,
    alphabet ? 40 : 210,
  );
  picture.dispose();
  return image;
}

List<int> _cells(ByteData pixels, int width, int left, int top) => [
  for (var y = top; y < top + 40; y += 8)
    for (var x = left; x < left + 24; x += 8)
      ([
                for (var j = y; j < y + 8; j++)
                  for (var i = x; i < x + 8; i++)
                    pixels.getUint8(4 * (width * j + i)),
              ].reduce((a, b) => a + b) /
              64)
          .round(),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppFonts);
  test(
    "Each ticket digit has the same block averages as its printed twin",
    () async {
      final ticket = await _draw();
      final alphabet = await _draw(alphabet: true);
      final raw = (await ticket.toByteData())!;
      final row = (await alphabet.toByteData())!;
      final digits = [for (var i = 0; i < 10; i++) _cells(row, 240, i * 24, 0)];
      for (final (i, digit) in passCode.split("").indexed) {
        expect(
          _cells(raw, 192, 48 + 24 * i, 156),
          digits[int.parse(digit)],
          reason:
              "Digit $i on the pass should match the same printed glyph in the row",
        );
      }
      final bundled = await ui.instantiateImageCodec(
        File("assets/pass.png").readAsBytesSync(),
      );
      final frame = await bundled.getNextFrame();
      final actual = (await frame.image.toByteData())!;
      for (final (i, digit) in passCode.split("").indexed) {
        expect(
          _cells(actual, 192, 48 + 24 * i, 156),
          ticketSamples[i],
          reason: "The pixels on stage must be the averages of the actual PNG",
        );
        expect(
          ticketSamples[i],
          blocks[int.parse(digit)],
          reason: "The independently drawn reference must match digit $i",
        );
      }
      expect(
        digits,
        blocks,
        reason:
            "The reference row should be measured from the bundled typeface",
      );
      final flat = await ui.instantiateImageCodec(
        File("assets/flat.png").readAsBytesSync(),
      );
      final copy = await flat.getNextFrame();
      final bytes = (await copy.image.toByteData())!;
      expect(
        {
          for (var y = 156; y < 196; y++)
            for (var x = 48; x < 144; x++) bytes.getUint32(4 * (y * 192 + x)),
        },
        {0x000000FF},
        reason: "Every original digit pixel should be replaced by opaque black",
      );
      copy.image.dispose();
      flat.dispose();
      frame.image.dispose();
      bundled.dispose();
      ticket.dispose();
      alphabet.dispose();
    },
  );
}
