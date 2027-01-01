import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";

import "lint_slides.dart";

/// A packet tile with its mark in the top left corner and its number in
/// the bottom right, whose line reaches up past the mark's corner while its
/// glyphs keep clear of it.
class _Packet extends StatelessWidget {
  const _Packet();

  @override
  Widget build(BuildContext context) => const SizedBox.square(
    dimension: 84,
    child: ColoredBox(
      color: Color(0xFF3366FF),
      child: Stack(
        children: [
          Positioned(
            left: 10,
            top: 10,
            child: Tile(
              shape: TileShape.diamond,
              color: Color(0x8CFFFFFF),
              size: 35,
            ),
          ),
          Positioned(
            right: 8,
            bottom: 4,
            child: Text(
              "10",
              style: TextStyle(
                fontSize: 24,
                height: 1.6,
                color: Color(0xFFFFFFFF),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// A card with a question and a quarter circle mark over its top right
/// corner, as a corner reminder of a question.
class _QuestionCard extends StatelessWidget {
  const _QuestionCard();

  @override
  Widget build(BuildContext context) => const Stack(
    clipBehavior: Clip.none,
    children: [
      ColoredBox(
        color: Color(0xFFEEEEEE),
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 16, 36, 16),
          child: Text(
            "How is bandwidth handed out?",
            style: TextStyle(fontSize: 22),
          ),
        ),
      ),
      Positioned(
        right: -14,
        top: -14,
        width: 40,
        height: 40,
        child: Tile(
          shape: TileShape.quarter,
          turns: 3,
          color: Color(0xFFFF8800),
          size: 40,
        ),
      ),
    ],
  );
}

void main() {
  testWidgets("reports text that something covers in part", (tester) async {
    final findings = await tester.lintOf([
      const Positioned(
        left: 100,
        top: 100,
        child: Text("Covered label", style: TextStyle(fontSize: 40)),
      ),
      const Positioned(left: 200, top: 80, width: 300, height: 100, child: box),
    ]);

    final overlap = findings.singleWhere(
      (finding) => finding.rule == "overlap",
    );
    expect(overlap.level, LintLevel.problem);
    expect(
      overlap.message,
      contains('"Covered label"'),
      reason: "A finding should name the text it is about",
    );
  });

  testWidgets("accepts text inside the box behind it", (tester) async {
    final findings = await tester.lintOf([
      const Positioned(
        left: 100,
        top: 100,
        width: 600,
        height: 200,
        child: ColoredBox(
          color: Color(0xFFEEEEEE),
          child: Center(
            child: Text("On a card", style: TextStyle(fontSize: 40)),
          ),
        ),
      ),
    ]);

    expect(findings, isEmpty, reason: "A card holding its text is no overlap");
  });

  testWidgets("accepts a number on its own packet", (tester) async {
    final findings = await tester.lintOf([
      const Positioned(left: 600, top: 600, child: _Packet()),
    ]);

    expect(
      findings.of("overlap"),
      isEmpty,
      reason:
          "The packet holds its number, and the mark in its corner only "
          "reaches the number's line, not its glyphs",
    );
  });

  testWidgets("accepts a quarter circle mark beside text", (tester) async {
    final findings = await tester.lintOf([
      const Positioned(left: 1500, top: 230, child: _QuestionCard()),
    ]);

    expect(
      findings.of("overlap"),
      isEmpty,
      reason: "A quarter circle covers only a quarter of its oval",
    );
  });

  testWidgets("reports text that straddles the edge of a shape behind it", (
    tester,
  ) async {
    final findings = await tester.lintOf([
      const Positioned(left: 100, top: 80, width: 150, height: 100, child: box),
      const Positioned(
        left: 200,
        top: 100,
        child: Text("Half on", style: TextStyle(fontSize: 40)),
      ),
    ]);

    expect(
      findings.of("overlap").single.message,
      contains("behind it"),
      reason: "A box behind text that only reaches under its edge cuts it",
    );
  });

  testWidgets("accepts text whose card hides the edge of a card below it", (
    tester,
  ) async {
    final findings = await tester.lintOf([
      // An older card, and a newer one stacked on it that reaches higher.
      const Positioned(
        left: 100,
        top: 120,
        width: 400,
        height: 300,
        child: box,
      ),
      const Positioned(
        left: 200,
        top: 60,
        width: 400,
        height: 300,
        child: ColoredBox(color: Color(0xFFFFFFFF)),
      ),
      const Positioned(
        left: 220,
        top: 100,
        child: Text("Caption on top", style: TextStyle(fontSize: 40)),
      ),
    ]);

    expect(
      findings.of("overlap"),
      isEmpty,
      reason:
          "The card the caption is written on hides the older card's "
          "edge, so nothing reaches under the caption",
    );
  });

  testWidgets("only warns about a shape behind the very edge of text", (
    tester,
  ) async {
    final findings = await tester.lintOf([
      const Positioned(left: 100, top: 100, width: 24, height: 24, child: box),
      const Positioned(
        left: 120,
        top: 96,
        child: Text("Next to a dot", style: TextStyle(fontSize: 40)),
      ),
    ]);

    expect(
      findings.of("overlap").single.level,
      LintLevel.warning,
      reason:
          "A dot reaching under the first letter crowds the label but "
          "leaves it readable",
    );
  });
}
