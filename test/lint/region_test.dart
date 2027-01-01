import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";

import "lint_slides.dart";

/// Draws two unnamed rects, one past each side of its box.
class _StraysPainter extends CustomPainter {
  const _StraysPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..drawRect(const Rect.fromLTWH(-30, 10, 20, 20), Paint())
      ..drawRect(Rect.fromLTWH(size.width + 10, 10, 20, 20), Paint());
  }

  @override
  bool shouldRepaint(_StraysPainter oldDelegate) => false;
}

void main() {
  testWidgets("warns when a shape leaves the region it belongs to", (
    tester,
  ) async {
    final findings = await tester.lintOf([
      const Positioned(
        left: 300,
        top: 300,
        width: 60,
        height: 60,
        child: Inspect(
          name: "rail",
          child: CustomPaint(painter: PacketsPainter()),
        ),
      ),
    ]);

    final escape = findings.singleWhere((finding) => finding.rule == "escape");
    expect(escape.message, allOf(contains("packet 2"), contains("rail")));
  });

  testWidgets("judges a shape against its own region, not every region of "
      "its name", (tester) async {
    final findings = await tester.lintOf([
      for (var index = 0; index < 3; index++)
        Positioned(
          left: 300.0 + index * 200,
          top: 300,
          width: 60,
          height: 60,
          child: const Inspect(name: "copy", child: box),
        ),
    ]);

    expect(
      findings.of("escape"),
      isEmpty,
      reason: "Each copy fills its own region, apart from the others",
    );
  });

  testWidgets("a shape its region clips away does not leave the region", (
    tester,
  ) async {
    final findings = await tester.lintOf([
      const Positioned(
        left: 300,
        top: 300,
        width: 60,
        height: 60,
        child: Inspect(
          name: "rail",
          child: ClipRect(child: CustomPaint(painter: PacketsPainter())),
        ),
      ),
    ]);

    expect(
      findings.of("escape"),
      isEmpty,
      reason: "Nobody sees the part of a packet that the rail cuts away",
    );
  });

  testWidgets("reports every unnamed shape that leaves, not one of them", (
    tester,
  ) async {
    final take = await tester.takeOf(
      const Still([
        Positioned(
          left: 300,
          top: 300,
          width: 60,
          height: 60,
          child: Inspect(
            name: "chart",
            child: CustomPaint(painter: _StraysPainter()),
          ),
        ),
      ]),
    );

    final findings = await take.lint();

    expect(
      findings.of("escape"),
      hasLength(2),
      reason:
          "Two shapes a painter draws without a name are two problems in "
          "the same frame",
    );
  });
}
