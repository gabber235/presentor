import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";

import "lint_slides.dart";

/// Draws what [draw] says on the whole slide.
class _Drawn extends CustomPainter {
  const _Drawn(this.draw);

  final void Function(Canvas canvas) draw;

  @override
  void paint(Canvas canvas, Size size) => draw(canvas);

  @override
  bool shouldRepaint(_Drawn oldDelegate) => false;
}

Widget _drawn(void Function(Canvas canvas) draw) =>
    Positioned.fill(child: CustomPaint(painter: _Drawn(draw)));

Widget _words(String words, {double left = 400, double top = 400}) =>
    Positioned(
      left: left,
      top: top,
      child: Text(words, style: const TextStyle(fontSize: 60, height: 1)),
    );

final _ink = Paint()..color = const Color(0xFF3366FF);

/// A light whose circle is [center] with a radius of 200 and that fades out to
/// its edge.
Paint _glow(Offset center) => Paint()
  ..shader = const RadialGradient(
    colors: [Color(0xFFFFCC66), Color(0x00FFCC66)],
  ).createShader(Rect.fromCircle(center: center, radius: 200));

void main() {
  const words = "Words to read";

  for (final (name, children, level) in <(String, List<Widget>, LintLevel?)>[
    (
      "the free corner of a circle in front",
      [
        _words(words),
        _drawn(
          (canvas) => canvas.drawCircle(const Offset(310, 310), 120, _ink),
        ),
      ],
      null,
    ),
    (
      "a circle in front",
      [
        _words(words),
        _drawn((canvas) => canvas.drawCircle(const Offset(420, 420), 60, _ink)),
      ],
      LintLevel.problem,
    ),
    (
      "the free corner of a turned square in front",
      [
        _words(words),
        _drawn(
          (canvas) => canvas
            ..translate(320, 320)
            ..rotate(0.785)
            ..drawRect(Rect.fromCircle(center: Offset.zero, radius: 80), _ink),
        ),
      ],
      null,
    ),
    (
      "a turned square in front",
      [
        _words(words),
        _drawn(
          (canvas) => canvas
            ..translate(440, 430)
            ..rotate(0.785)
            ..drawRect(Rect.fromCircle(center: Offset.zero, radius: 40), _ink),
        ),
      ],
      LintLevel.problem,
    ),
    (
      "a tip in front",
      [
        _words(words),
        _drawn(
          (canvas) =>
              canvas.drawRect(const Rect.fromLTWH(440, 380, 6, 40), _ink),
        ),
      ],
      null,
    ),
    (
      "a glow behind",
      [
        _drawn(
          (canvas) => canvas.drawCircle(
            const Offset(380, 420),
            200,
            _glow(const Offset(380, 420)),
          ),
        ),
        _words(words),
      ],
      null,
    ),
    (
      "a glow in front",
      [
        _words(words),
        _drawn(
          (canvas) => canvas.drawCircle(
            const Offset(380, 420),
            200,
            _glow(const Offset(380, 420)),
          ),
        ),
      ],
      LintLevel.problem,
    ),
    (
      "one colour behind a part of it",
      [
        _drawn(
          (canvas) => canvas.drawCircle(const Offset(430, 430), 120, _ink),
        ),
        _words(words),
      ],
      LintLevel.problem,
    ),
    (
      "a petal beside a turned title",
      [
        _drawn((canvas) => canvas.drawCircle(const Offset(470, 560), 40, _ink)),
        Positioned(
          left: 400,
          top: 400,
          child: Transform.rotate(
            angle: -0.4,
            child: const Text(
              "A long turned title",
              style: TextStyle(fontSize: 60, height: 1),
            ),
          ),
        ),
      ],
      null,
    ),
    (
      "a surface of two fills",
      [
        _drawn(
          (canvas) => canvas
            ..drawRect(const Rect.fromLTWH(0, 300, 560, 300), _ink)
            ..drawRect(
              const Rect.fromLTWH(560, 300, 900, 300),
              Paint()..color = const Color(0xFFFF8800),
            ),
        ),
        _words(words),
      ],
      null,
    ),
    (
      "a surface whose first fill is as dark as the words",
      [
        _drawn(
          (canvas) => canvas
            ..drawRect(
              const Rect.fromLTWH(0, 300, 540, 300),
              Paint()..color = const Color(0xFF222222),
            )
            ..drawRect(const Rect.fromLTWH(540, 300, 900, 300), _ink),
        ),
        _words(words),
      ],
      LintLevel.problem,
    ),
    (
      "a tip behind the free room below letters",
      [
        _drawn((canvas) => canvas.drawCircle(const Offset(600, 540), 84, _ink)),
        _words("Bloom"),
      ],
      null,
    ),
    (
      "a tip behind letters that reach there",
      [
        _drawn((canvas) => canvas.drawCircle(const Offset(600, 540), 84, _ink)),
        _words("gypsy"),
      ],
      LintLevel.warning,
    ),
    ("a tight next line", [_words(words), _words("More", top: 452)], null),
    (
      "a line over it",
      [_words(words), _words("More", top: 425)],
      LintLevel.problem,
    ),
    (
      "a letter over its last one",
      [_words("M"), _words("W", left: 440)],
      LintLevel.problem,
    ),
  ]) {
    testWidgets("$name is ${level?.name ?? "fine"}", (tester) async {
      final found = (await tester.lintOf(children)).of("overlap");

      expect(found.map((finding) => finding.level).toSet(), {
        ?level,
      }, reason: "$name of the words: $found");
    });
  }

  testWidgets("a widget in the line of a text covers nothing of it", (
    tester,
  ) async {
    final findings = await tester.lintOf([
      const Positioned(
        left: 200,
        top: 200,
        child: Text.rich(
          TextSpan(
            style: TextStyle(fontSize: 40),
            children: [
              TextSpan(text: "turn("),
              WidgetSpan(child: Text("4", style: TextStyle(fontSize: 60))),
              TextSpan(text: ");"),
            ],
          ),
        ),
      ),
    ]);

    expect(
      findings.of("overlap"),
      isEmpty,
      reason: "The number is a piece of the line it stands in",
    );
  });

  testWidgets("many things over one text are one problem of a take", (
    tester,
  ) async {
    final take = await tester.takeOf(
      Still([
        _words(words),
        _drawn((canvas) {
          for (var index = 0; index < 5; index++) {
            canvas.drawRect(Rect.fromLTWH(410 + index * 50, 390, 40, 80), _ink);
          }
        }),
      ]),
    );

    expect(
      (await take.lint()).of("overlap").single.message,
      endsWith("in front of it, and by 4 more"),
      reason: "The text is hard to read once, whatever covers it",
    );
  });

  testWidgets("a part that is no border lets what is in it out", (
    tester,
  ) async {
    for (final isBorder in [true, false]) {
      final findings = await tester.lintOf([
        Positioned(
          left: 300,
          top: 300,
          width: 60,
          height: 60,
          child: Inspect(
            name: "moon",
            isBorder: isBorder,
            child: const CustomPaint(painter: PacketsPainter()),
          ),
        ),
      ]);

      expect(
        findings.of("escape"),
        isBorder ? isNotEmpty : isEmpty,
        reason: "The second packet leaves the part, a border: $isBorder",
      );
    }
  });
}
