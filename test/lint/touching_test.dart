import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";

import "lint_slides.dart";

/// Draws two packets 40 wide that keep [gap] pixels apart.
class _GapPainter extends CustomPainter {
  const _GapPainter(this.gap);

  final double gap;

  @override
  void paint(Canvas canvas, Size size) {
    for (final (index, left) in [10.0, 50 + gap].indexed) {
      canvas
        ..inspectAs("packet ${index + 1}")
        ..drawRect(Rect.fromLTWH(left, 10, 40, 40), Paint());
    }
  }

  @override
  bool shouldRepaint(_GapPainter oldDelegate) => false;
}

/// Draws two named slanted lines from [a] and [b], which share no point
/// unless they cross, though their bounding boxes overlap.
class _CablesPainter extends CustomPainter {
  const _CablesPainter(this.a, this.b);

  final (Offset, Offset) a;
  final (Offset, Offset) b;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..strokeWidth = 3;
    for (final (index, (from, to)) in [a, b].indexed) {
      canvas
        ..inspectAs("cable ${index + 1}")
        ..drawLine(from, to, paint);
    }
  }

  @override
  bool shouldRepaint(_CablesPainter oldDelegate) => false;
}

/// Draws named stroked [lines] through their points, as a chart draws its
/// curves, a named dot 8 wide on every point of [dots], and a named box at
/// [box] when given.
class _ChartPainter extends CustomPainter {
  const _ChartPainter({required this.lines, this.dots = const [], this.box});

  final List<List<Offset>> lines;
  final List<Offset> dots;
  final Rect? box;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke;
    for (final (index, points) in lines.indexed) {
      final path = Path()..moveTo(points.first.dx, points.first.dy);
      for (final point in points.skip(1)) {
        path.lineTo(point.dx, point.dy);
      }
      canvas
        ..inspectAs("curve $index")
        ..drawPath(path, stroke);
    }
    for (final (index, dot) in dots.indexed) {
      canvas
        ..inspectAs("dot $index")
        ..drawCircle(dot, 8, Paint());
    }
    if (box case final box?) {
      canvas
        ..inspectAs("legend")
        ..drawRect(box, Paint());
    }
  }

  @override
  bool shouldRepaint(_ChartPainter oldDelegate) => false;
}

/// Draws two data series of one [Plot] that cross, as a rising and a
/// falling line.
class _CrossingSeriesPainter extends CustomPainter {
  const _CrossingSeriesPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final plot = Plot(Offset.zero & size, const EdgeInsets.all(8));
    plot
      ..drawSeries(
        canvas,
        plot.trace(0, 1, (across) => across),
        const Color(0xFF1E88E5),
        name: "rising",
      )
      ..drawSeries(
        canvas,
        plot.trace(0, 1, (across) => 1 - across),
        const Color(0xFFFF7043),
        name: "falling",
      );
  }

  @override
  bool shouldRepaint(_CrossingSeriesPainter oldDelegate) => false;
}

/// Draws a level series of a [Plot] in dashes 10 long and 10 apart, across
/// 100 from 20,20.
class _DashedSeriesPainter extends CustomPainter {
  const _DashedSeriesPainter();

  @override
  void paint(Canvas canvas, Size size) {
    Plot(Offset.zero & size, const EdgeInsets.all(20)).drawSeries(
      canvas,
      Path()
        ..moveTo(20, 20)
        ..lineTo(120, 20),
      const Color(0xFF1E88E5),
      name: "sent",
      dashed: (dash: 10, gap: 10),
    );
  }

  @override
  bool shouldRepaint(_DashedSeriesPainter oldDelegate) => false;
}

void main() {
  testWidgets("warns when named shapes run into each other", (tester) async {
    final findings = await tester.lintOf([
      const Positioned(
        left: 300,
        top: 300,
        child: CustomPaint(size: Size(200, 100), painter: PacketsPainter()),
      ),
    ]);

    final touching = findings.singleWhere((finding) => finding.rule == "touch");
    expect(touching.message, allOf(contains("packet 1"), contains("packet 2")));
  });

  for (final gap in [0.0, 1.0]) {
    testWidgets("warns about named shapes $gap px apart", (tester) async {
      final findings = await tester.lintOf([
        Positioned(
          left: 300,
          top: 300,
          child: CustomPaint(
            size: const Size(200, 100),
            painter: _GapPainter(gap),
          ),
        ),
      ]);

      expect(findings.of("touch"), hasLength(1));
    });
  }

  testWidgets("accepts named shapes with a comfortable gap", (tester) async {
    final findings = await tester.lintOf([
      const Positioned(
        left: 300,
        top: 300,
        child: CustomPaint(size: Size(200, 100), painter: _GapPainter(8)),
      ),
    ]);

    expect(findings.of("touch"), isEmpty);
  });

  testWidgets("judges lines by where they run, not by their bounding boxes", (
    tester,
  ) async {
    Future<List<LintFinding>> touches(
      (Offset, Offset) a,
      (Offset, Offset) b,
    ) async => (await tester.lintOf([
      Positioned(
        left: 300,
        top: 300,
        child: CustomPaint(
          size: const Size(200, 200),
          painter: _CablesPainter(a, b),
        ),
      ),
    ])).of("touch").toList();

    // Two cables leaving a switch 20 px apart, fanning out.
    expect(
      await touches(
        (const Offset(20, 20), const Offset(100, 180)),
        (const Offset(40, 20), const Offset(180, 140)),
      ),
      isEmpty,
      reason: "Cables that fan out from points 20 px apart never meet",
    );
    expect(
      await touches(
        (const Offset(20, 20), const Offset(180, 180)),
        (const Offset(180, 20), const Offset(20, 180)),
      ),
      hasLength(1),
      reason: "Cables that cross run into each other",
    );
  });

  group("a chart", () {
    Future<List<LintFinding>> touches(
      WidgetTester tester,
      _ChartPainter chart,
    ) async => (await tester.lintOf([
      Positioned(
        left: 300,
        top: 300,
        child: CustomPaint(size: const Size(400, 300), painter: chart),
      ),
    ])).of("touch").toList();

    testWidgets("judges curves by where they run, not by their bounding "
        "boxes", (tester) async {
      // A rising curve below one that falls and rises, 40 px apart where
      // they come closest, whose boxes share a band across the plot.
      final findings = await touches(
        tester,
        const _ChartPainter(
          lines: [
            [Offset(20, 260), Offset(200, 160), Offset(380, 100)],
            [Offset(20, 20), Offset(200, 120), Offset(380, 60)],
          ],
        ),
      );

      expect(findings, isEmpty, reason: "The two curves never meet");
      expect(
        await touches(
          tester,
          const _ChartPainter(
            lines: [
              [Offset(20, 260), Offset(200, 160), Offset(380, 20)],
              [Offset(20, 20), Offset(200, 120), Offset(380, 260)],
            ],
          ),
        ),
        hasLength(1),
        reason: "Curves that cross run into each other",
      );
    });

    testWidgets("lets two data series of one chart cross", (tester) async {
      final findings = await tester.lintOf([
        const Positioned(
          left: 300,
          top: 300,
          child: CustomPaint(
            size: Size(400, 300),
            painter: _CrossingSeriesPainter(),
          ),
        ),
      ]);

      expect(
        findings.of("touch"),
        isEmpty,
        reason: "Two series of one chart crossing is the data the chart shows",
      );
    });

    testWidgets("sees a dashed series as one shape of its chart, along its "
        "dashes", (tester) async {
      final take = await tester.takeOf(
        const Still([
          Positioned(
            left: 300,
            top: 300,
            child: CustomPaint(
              size: Size(140, 40),
              painter: _DashedSeriesPainter(),
            ),
          ),
        ]),
      );

      final series = take.frame().shapes.singleWhere(
        (shape) => shape.label == "sent",
      );

      expect(series.chart, const Rect.fromLTWH(300, 300, 140, 40));
      expect(series.line, isNotEmpty);
      for (final piece in series.line!) {
        final middle = (piece.from.dx + piece.to.dx) / 2 - 320;
        expect(
          middle % 20,
          lessThan(10),
          reason: "Every piece lies on a dash, none across a gap",
        );
      }
    });

    testWidgets("does not warn about lines that meet at their end dot", (
      tester,
    ) async {
      final findings = await touches(
        tester,
        const _ChartPainter(
          lines: [
            [Offset(20, 260), Offset(200, 160)],
            [Offset(200, 160), Offset(380, 20)],
          ],
          dots: [Offset(200, 160)],
        ),
      );

      expect(
        findings,
        isEmpty,
        reason: "Lines that end on their dot are joined by it, as designed",
      );
    });

    testWidgets("still warns about a line that runs into another shape", (
      tester,
    ) async {
      final findings = await touches(
        tester,
        const _ChartPainter(
          lines: [
            [Offset(20, 160), Offset(380, 160)],
          ],
          dots: [Offset(200, 160)],
          box: Rect.fromLTWH(100, 150, 40, 40),
        ),
      );

      expect(
        findings.map((finding) => finding.message),
        unorderedEquals([
          allOf(contains('"curve 0"'), contains('"legend"')),
          allOf(contains('"curve 0"'), contains('"dot 0"')),
        ]),
        reason:
            "A line through a box, or through a dot it does not end on, "
            "runs into it",
      );
    });
  });
}
