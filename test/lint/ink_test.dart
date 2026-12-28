import "dart:math";
import "dart:ui" as ui;

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";

import "lint_slides.dart";

const _dark = Color(0xFF14213D);
const _light = Color(0xFFFFF3D6);

/// Draws what [draw] draws, over the whole slide.
class _Drawn extends CustomPainter {
  const _Drawn(this.draw);

  final void Function(Canvas canvas, Size size) draw;

  @override
  void paint(Canvas canvas, Size size) => draw(canvas, size);

  @override
  bool shouldRepaint(_Drawn oldDelegate) => false;
}

Widget _drawn(void Function(Canvas canvas, Size size) draw) =>
    Positioned.fill(child: CustomPaint(painter: _Drawn(draw)));

Widget _words(
  String words, {
  required double left,
  required double top,
  double size = 100,
  Color color = _dark,
}) => Positioned(
  left: left,
  top: top,
  child: Text(
    words,
    style: TextStyle(
      fontFamily: ibmPlexSansFamily,
      fontSize: size,
      height: 1,
      color: color,
    ),
  ),
);

/// A round light that fades to nothing at its rim.
void _glow(Canvas canvas, Offset center, double radius) => canvas.drawCircle(
  center,
  radius,
  Paint()
    ..shader = ui.Gradient.radial(center, radius, const [
      Color(0xCCFFAF48),
      Color(0x00FFAF48),
    ]),
);

/// Stripes from the top of the slide to its bottom, in [colors] by turns.
void _stripes(Canvas canvas, Size size, List<Color> colors) {
  for (var index = 0; index * 90 < size.width; index++) {
    canvas.drawRect(
      Rect.fromLTWH(index * 90, 0, 90, size.height),
      Paint()..color = colors[index % colors.length],
    );
  }
}

/// A leaf that stands from [foot] to [tip], narrow at both, so its box holds
/// far more than the leaf.
void _leaf(Canvas canvas, Offset foot, Offset tip) {
  final middle = Offset.lerp(foot, tip, 0.5)!;
  final side = Offset(-(tip - foot).dy, (tip - foot).dx) * 0.12;
  canvas.drawPath(
    Path()
      ..moveTo(foot.dx, foot.dy)
      ..quadraticBezierTo(
        middle.dx + side.dx,
        middle.dy + side.dy,
        tip.dx,
        tip.dy,
      )
      ..quadraticBezierTo(
        middle.dx - side.dx,
        middle.dy - side.dy,
        foot.dx,
        foot.dy,
      ),
    Paint()..color = const Color(0xFF167471),
  );
}

void main() {
  setUpAll(loadAppFonts);

  /// The overlaps the check of a talk reports on a slide with [children].
  Future<List<LintFinding>> overlapsOf(
    WidgetTester tester,
    List<Widget> children,
  ) async {
    final take = await tester.takeOf(Still(children));
    return (await take.lint()).of("overlap");
  }

  group("accepts", () {
    testWidgets("lines of a title set close, whose letters never touch", (
      tester,
    ) async {
      final findings = await overlapsOf(tester, [
        _words("Moon", left: 200, top: 200, size: 200),
        _words("Thief", left: 200, top: 345, size: 200),
      ]);

      expect(
        findings,
        isEmpty,
        reason: "The boxes of the lines meet, their letters do not",
      );
    });

    testWidgets("letters of a word that each stand on their own", (
      tester,
    ) async {
      const word = "Presentor";
      final style = _words(word, left: 0, top: 0) as Positioned;
      final text = TextPainter(
        text: TextSpan(text: word, style: (style.child as Text).style),
        textDirection: TextDirection.ltr,
      )..layout();
      addTearDown(text.dispose);
      final findings = await overlapsOf(tester, [
        for (var index = 0; index < word.length; index++)
          _words(
            word[index],
            left:
                200 +
                text
                    .getOffsetForCaret(TextPosition(offset: index), Rect.zero)
                    .dx -
                index * 1.5,
            top: 200,
          ),
      ]);

      expect(
        findings,
        isEmpty,
        reason: "Letters set tight share an edge of their boxes, not ink",
      );
    });

    testWidgets("a widget inside a line of text", (tester) async {
      final findings = await overlapsOf(tester, [
        const Positioned(
          left: 200,
          top: 200,
          child: Text.rich(
            TextSpan(
              text: "spin(",
              children: [
                WidgetSpan(child: Text("4", style: TextStyle(fontSize: 60))),
                TextSpan(text: ");"),
              ],
            ),
            style: TextStyle(fontSize: 60),
          ),
        ),
      ]);

      expect(
        findings,
        isEmpty,
        reason: "The line leaves the room its widget stands in empty",
      );
    });

    testWidgets("a shape whose box reaches the text while it does not", (
      tester,
    ) async {
      final findings = await overlapsOf(tester, [
        _words("Everyone", left: 200, top: 200),
        _drawn((canvas, size) {
          _leaf(canvas, const Offset(500, 420), const Offset(720, 220));
        }),
      ]);

      expect(
        findings,
        isEmpty,
        reason: "The leaf leans past the end of the word",
      );
    });

    testWidgets("text that reaches into a glow, which fades to nothing", (
      tester,
    ) async {
      final findings = await overlapsOf(tester, [
        _drawn((canvas, size) => _glow(canvas, const Offset(300, 250), 250)),
        _words("With the fox", left: 420, top: 200),
      ]);

      expect(findings, isEmpty, reason: "A glow has no edge to cross");
    });

    testWidgets("a glow of a decoration", (tester) async {
      final findings = await overlapsOf(tester, [
        const Positioned(
          left: 50,
          top: 0,
          width: 500,
          height: 500,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                colors: [Color(0xCCFFAF48), Color(0x00FFAF48)],
              ),
            ),
          ),
        ),
        _words("With the fox", left: 420, top: 200),
      ]);

      expect(findings, isEmpty, reason: "A glow has no edge to cross");
    });

    testWidgets("words across the stripes of a curtain", (tester) async {
      final findings = await overlapsOf(tester, [
        _drawn(
          (canvas, size) => _stripes(canvas, size, const [
            Color(0xFFB4353F),
            Color(0xFF671C36),
          ]),
        ),
        _words("Pull the cord.", left: 600, top: 200, color: _light),
      ]);

      expect(
        findings,
        isEmpty,
        reason: "The words read well on every stripe they are written on",
      );
    });
  });

  group("still reports", () {
    testWidgets("a shape in front of a single letter", (tester) async {
      final findings = await overlapsOf(tester, [
        _words("Everyone tells the truth", left: 200, top: 200),
        _drawn(
          (canvas, size) => canvas.drawCircle(
            const Offset(430, 255),
            24,
            Paint()..color = const Color(0xFFB4353F),
          ),
        ),
      ]);

      expect(
        findings.single.level,
        LintLevel.problem,
        reason: "One hidden letter is enough to stumble over",
      );
    });

    testWidgets("a dot on a letter of a slide drawn small in another", (
      tester,
    ) async {
      final findings = await overlapsOf(tester, [
        Positioned(
          left: 200,
          top: 200,
          width: 480,
          height: 270,
          child: FittedBox(
            child: SizedBox(
              width: 1920,
              height: 1080,
              child: Stack(
                children: [
                  _words("Night", left: 200, top: 200),
                  _drawn(
                    (canvas, size) => canvas.drawRect(
                      const Rect.fromLTWH(215, 235, 24, 24),
                      Paint()..color = const Color(0xFFB4353F),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ]);

      expect(
        findings,
        hasLength(1),
        reason: "What hides a letter is measured by the letters as drawn",
      );
    });

    testWidgets("two lines that run into each other", (tester) async {
      final findings = await overlapsOf(tester, [
        _words("Moon", left: 200, top: 200, size: 200),
        _words("Thief", left: 200, top: 290, size: 200),
      ]);

      expect(
        findings.single.message,
        contains("in front of it"),
        reason: "The second line stands on the letters of the first",
      );
    });

    testWidgets("a leaf that grows over a word", (tester) async {
      final findings = await overlapsOf(tester, [
        _words("Everyone", left: 200, top: 200),
        _drawn((canvas, size) {
          _leaf(canvas, const Offset(300, 420), const Offset(420, 180));
        }),
      ]);

      expect(findings, hasLength(1), reason: "The leaf hides letters");
    });

    testWidgets("words painted under a shape of the same painter", (
      tester,
    ) async {
      final findings = await overlapsOf(tester, [
        _drawn((canvas, size) {
          TextPainter(
              text: const TextSpan(
                text: "Night",
                style: TextStyle(fontSize: 90, color: _dark),
              ),
              textDirection: TextDirection.ltr,
            )
            ..layout()
            ..paint(canvas, const Offset(200, 200))
            ..dispose();
          canvas.drawCircle(
            const Offset(520, 250),
            200,
            Paint()..color = const Color(0xFF167471),
          );
        }),
      ]);

      expect(
        findings.single.message,
        contains("circle"),
        reason: "The planet hides half of the word",
      );
    });

    testWidgets("text half on a ball that is shaded to its rim", (
      tester,
    ) async {
      final findings = await overlapsOf(tester, [
        _drawn(
          (canvas, size) => canvas.drawCircle(
            const Offset(300, 250),
            250,
            Paint()
              ..shader = ui.Gradient.radial(const Offset(300, 250), 250, const [
                Color(0xFFFFAF48),
                Color(0xFFB4353F),
              ]),
          ),
        ),
        _words("With the fox", left: 420, top: 200),
      ]);

      expect(
        findings.single.message,
        contains("behind it"),
        reason: "A shaded ball ends in an edge, unlike a glow",
      );
    });

    testWidgets("a heading that runs into a panel along the side", (
      tester,
    ) async {
      final findings = await overlapsOf(tester, [
        const Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          width: 400,
          child: ColoredBox(color: Color(0xFFFFD9A0)),
        ),
        _words("Side by side", left: 300, top: 200),
      ]);

      expect(
        findings,
        hasLength(1),
        reason: "One edge is a panel the heading runs into, not a pattern",
      );
    });

    testWidgets("words across stripes they cannot be read on", (tester) async {
      final findings = await overlapsOf(tester, [
        _drawn((canvas, size) => _stripes(canvas, size, const [_dark, _light])),
        _words("Pull the cord.", left: 600, top: 200, color: _light),
      ]);

      expect(
        findings,
        isNotEmpty,
        reason: "Half of the letters vanish on stripes of their own colour",
      );
    });

    testWidgets("text beside a turned box that covers its end", (tester) async {
      final findings = await overlapsOf(tester, [
        _words("Everyone", left: 200, top: 200),
        Positioned(
          left: 520,
          top: 150,
          width: 200,
          height: 200,
          child: Transform.rotate(angle: pi / 4, child: box),
        ),
      ]);

      expect(findings, hasLength(1), reason: "The corner lies over a letter");
    });
  });
}
