import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor_test/presentor_test.dart";

import "lint_slides.dart";

void main() {
  testWidgets("reports text that runs off the canvas", (tester) async {
    final findings = await tester.lintOf([
      const Positioned(
        right: -60,
        top: 100,
        child: Text("Cut off", style: TextStyle(fontSize: 40)),
      ),
    ]);

    expect(findings.rules, contains("cut"));
  });

  testWidgets("reports text that a stack cuts off", (tester) async {
    final findings = await tester.lintOf([
      const Positioned(
        left: 100,
        top: 100,
        width: 300,
        height: 100,
        child: Stack(
          children: [
            Positioned(
              left: 200,
              top: 20,
              child: Text("Pushed out", style: TextStyle(fontSize: 40)),
            ),
          ],
        ),
      ),
    ]);

    final cut = findings.of("cut").single;
    expect(
      cut.message,
      allOf(contains("Pushed out"), contains("a clip")),
      reason: "A stack clips what overflows it by default",
    );
  });

  testWidgets("reports a row too narrow for its text", (tester) async {
    final take = await tester.takeOf(Still([heading(200)]));

    final overflow = (await take.lint()).of("overflow").single;

    expect(overflow.level, LintLevel.problem);
    final box = overflow.shapes.single.bounds;
    expect(
      (box.left, box.top, box.width),
      (100, 100, 200),
      reason: "The overflow is reported at the box that overflows",
    );
    expect(
      overflow.message,
      allOf(contains("RenderFlex"), contains('"heading"'), contains("right")),
      reason: "The message names where the overflow is",
    );
  });

  testWidgets("reports a box too small for what it does not constrain", (
    tester,
  ) async {
    final findings = await tester.lintOf([
      const Positioned(
        left: 100,
        top: 100,
        width: 100,
        height: 100,
        child: UnconstrainedBox(child: SizedBox(width: 300, height: 50)),
      ),
    ]);

    expect(
      findings.of("overflow").single.message,
      allOf(
        contains("RenderConstraintsTransformBox"),
        contains("100 px on the left and 100 px on the right"),
      ),
    );
  });

  testWidgets("accepts wrapped text whose clip hugs it", (tester) async {
    // In the test font every letter and space is 40 wide, so "abc def" fills
    // 280 of the 300 and the space it wraps at would end at 320.
    final findings = await tester.lintOf([
      const Positioned(
        left: 100,
        top: 100,
        width: 300,
        child: ClipRect(
          child: Text("abc def ghi jkl", style: TextStyle(fontSize: 40)),
        ),
      ),
    ]);

    expect(
      findings.of("cut"),
      isEmpty,
      reason: "The space a line wraps at shows nothing, so no clip cuts it",
    );
  });
}
