import "dart:convert";

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";

/// A picture of one pixel.
final _dot = base64Decode(
  "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==",
);

/// Shows [children] on a slide with nothing else on it.
class _Still extends Slide {
  const _Still(this.children);

  @override
  String get id => "_Still";

  final List<Widget> children;

  @override
  bool get hasFooter => false;

  @override
  Widget build(BuildContext context) => Stack(children: children);

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {});
  }
}

/// Shows [children] on a page that slides in over the page before it.
class _TurnIn extends Slide {
  const _TurnIn(this.children);

  @override
  String get id => "_TurnIn";

  final List<Widget> children;

  @override
  bool get hasFooter => false;

  @override
  Widget build(BuildContext context) => Stack(children: children);

  @override
  Turn turn(AnimationRef ref) => const Turn.slide();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {});
  }
}

final _left = Signal.constant(-400.0, debugLabel: "left");

/// Slides a label in from beyond the left edge in its first stage.
class _SlideIn extends Slide {
  const _SlideIn();

  @override
  String get id => "_SlideIn";

  @override
  bool get hasFooter => false;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      ConsumerBuilder(
        builder: (context, ref) => Positioned(
          left: ref.watch(_left),
          top: 100,
          child: const Text("Arrives", style: TextStyle(fontSize: 40)),
        ),
      ),
    ],
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {
      yield _left(100.0, 1.seconds);
    });
  }
}

final _passing = Signal.constant(0.0, debugLabel: "passing");

/// A packet that keeps flying past a label while the stage rests.
class _FlyingPast extends Slide {
  const _FlyingPast();

  @override
  String get id => "_FlyingPast";

  @override
  bool get hasFooter => false;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      const Positioned(
        left: 20,
        top: 100,
        child: Text("Switch", style: TextStyle(fontSize: 40)),
      ),
      ConsumerBuilder(
        builder: (context, ref) => Positioned(
          left: ref.watch(_passing),
          top: 100,
          child: const DecoratedBox(
            decoration: BoxDecoration(color: Color(0xFF1E88E5)),
            child: SizedBox(width: 60, height: 60),
          ),
        ),
      ),
    ],
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {
      // Over the label at every whole second, where the stage is looked at.
      yield fork(
        ref.loop(
          "pass",
          (_) => [_passing(800.0, 1.seconds, from: 30, curve: Curves.linear)],
        ),
      );
    });
  }
}

/// Where the hub of [_Flood] sends its letters from.
const _hub = Place.rect(Rect.fromLTWH(900, 500, 60, 60));

/// The letters a hub floods out, as actors that all start on the hub.
final _floodLetters = [
  for (var index = 0; index < 6; index++)
    BoxActor(
      "flood $index",
      _hub,
      (context) => const Text("A", style: TextStyle(fontSize: 40)),
    ),
];

/// A stage that rests at once while a hub floods its letters out to every
/// side and back, round after round, as a broadcast storm does next to a
/// resting network; beside it two labels cover each other and stand still.
///
/// Each round takes a second, so at every whole second, where the stage is
/// looked at, the letters are all on the hub, on top of each other.
class _Flood extends Slide {
  const _Flood();

  @override
  String get id => "_Flood";

  @override
  bool get hasFooter => false;

  @override
  Widget build(BuildContext context) => const Stack(
    children: [
      Positioned(
        left: 100,
        top: 100,
        child: Text("Still", style: TextStyle(fontSize: 40)),
      ),
      Positioned(
        left: 120,
        top: 110,
        child: Text("Cover", style: TextStyle(fontSize: 40)),
      ),
    ],
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {
      yield [
        for (final letter in _floodLetters)
          letter.fadeIn(duration: Duration.zero),
      ].all();
      yield fork(
        ref.loop(
          "flood",
          (_) => [
            [
              for (final (index, letter) in _floodLetters.indexed)
                [
                  letter.to(
                    _hub.shift(Offset.fromDirection(index * 1.0, 300)),
                    500.ms,
                  ),
                  letter.to(_hub, 500.ms),
                ].sequence(),
            ].all(),
          ],
        ),
      );
    });
  }
}

/// A heading in a row [width] wide, too narrow for its text below about
/// 800 pixels.
Widget _heading(double width) => Positioned(
  left: 100,
  top: 100,
  width: width,
  child: const Inspect(
    name: "heading",
    child: Row(
      children: [Text("Too wide for its row", style: TextStyle(fontSize: 40))],
    ),
  ),
);

final _width = Signal.constant(200.0, debugLabel: "width");

/// A heading whose row widens until its text fits in the first stage, so
/// it overflows only while the stage animates.
class _Widening extends Slide {
  const _Widening();

  @override
  String get id => "_Widening";

  @override
  bool get hasFooter => false;

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) => Stack(children: [_heading(ref.watch(_width))]),
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {
      yield _width(1200.0, 1.seconds);
    });
  }
}

final _drift = Signal.constant(100.0, debugLabel: "drift");

/// A heading too wide for its row that keeps drifting to and fro while
/// the stage rests, so it overflows while it moves.
class _DriftingOverflow extends Slide {
  const _DriftingOverflow();

  @override
  String get id => "_DriftingOverflow";

  @override
  bool get hasFooter => false;

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) => Stack(
      children: [
        Positioned(
          left: ref.watch(_drift),
          top: 100,
          width: 200,
          child: const Inspect(
            name: "heading",
            child: Row(
              children: [
                Text("Too wide for its row", style: TextStyle(fontSize: 40)),
              ],
            ),
          ),
        ),
      ],
    ),
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {
      yield fork(
        ref.loop(
          "drift",
          (_) => [_drift(400.0, 700.ms, from: 100, curve: Curves.linear)],
        ),
      );
    });
  }
}

final _shown = Signal.constant(0.0, debugLabel: "shown");

/// A grey label that fades in over a second, so halfway it is too faint.
class _FadeIn extends Slide {
  const _FadeIn();

  @override
  String get id => "_FadeIn";

  @override
  bool get hasFooter => false;

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) => Stack(
      children: [
        Positioned(
          left: 100,
          top: 100,
          child: Opacity(
            opacity: ref.watch(_shown),
            child: const Text(
              "Appears",
              style: TextStyle(fontSize: 40, color: Color(0xFF555555)),
            ),
          ),
        ),
      ],
    ),
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {
      yield _shown(1.0, 1.seconds, curve: Curves.linear);
    });
  }
}

final _across = Signal.constant(0.0, debugLabel: "across");

/// A box that crosses a label once while the stage animates and rests
/// clear of it.
class _Crossing extends Slide {
  const _Crossing();

  @override
  String get id => "_Crossing";

  @override
  bool get hasFooter => false;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      const Positioned(
        left: 400,
        top: 100,
        child: Text("Switch", style: TextStyle(fontSize: 40)),
      ),
      ConsumerBuilder(
        builder: (context, ref) => Positioned(
          left: ref.watch(_across),
          top: 100,
          child: const DecoratedBox(
            decoration: BoxDecoration(color: Color(0xFF1E88E5)),
            child: SizedBox(width: 60, height: 60),
          ),
        ),
      ),
    ],
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {
      yield _across(1200.0, 1.seconds, curve: Curves.linear);
    });
  }
}

final _queued = Signal.constant(2, debugLabel: "queued");

/// A queue of white numbers on yellow packets that grows by one each stage.
class _GrowingQueue extends Slide {
  const _GrowingQueue();

  @override
  String get id => "_GrowingQueue";

  @override
  bool get hasFooter => false;

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) => Stack(
      children: [
        for (var index = 0; index < ref.watch(_queued); index++)
          Positioned(
            left: 100.0 + index * 120,
            top: 100,
            child: Container(
              width: 100,
              height: 100,
              alignment: Alignment.center,
              color: const Color(0xFFFFD54F),
              child: Text(
                "${index + 1}",
                style: const TextStyle(fontSize: 40, color: Color(0xFFFFFFFF)),
              ),
            ),
          ),
      ],
    ),
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {});
    yield ref.stage("two", (ref) sync* {
      ref.set(_queued, 3);
    });
  }
}

/// Draws two packets 30 apart that are 40 wide, so they overlap.
class _PacketsPainter extends CustomPainter {
  const _PacketsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    for (final (index, left) in [10.0, 40.0].indexed) {
      canvas
        ..inspectAs("packet ${index + 1}")
        ..drawRect(Rect.fromLTWH(left, 10, 40, 40), Paint());
    }
  }

  @override
  bool shouldRepaint(_PacketsPainter oldDelegate) => false;
}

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

/// A card in the theme's surface colour with text in a fixed dark grey,
/// which reads in light and disappears in dark.
class _Card extends StatelessWidget {
  const _Card();

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 600,
    height: 200,
    child: ColoredBox(
      color: Theme.of(context).colorScheme.surface,
      child: const Center(
        child: Text(
          "Dark grey",
          style: TextStyle(fontSize: 40, color: Color(0xFF222222)),
        ),
      ),
    ),
  );
}

const _box = ColoredBox(color: Color(0xFF3366FF));

extension on WidgetTester {
  Future<Take> takeOf(
    Slide slide, {
    Brightness brightness = Brightness.light,
  }) => take(
    Deck(title: "Lint", slides: [slide], designSize: const Size(1920, 1080)),
    0,
    brightness: brightness,
  );

  /// The findings for a slide that shows [children], once it settled.
  Future<List<LintFinding>> lintOf(
    List<Widget> children, {
    Brightness brightness = Brightness.light,
  }) async {
    final take = await takeOf(_Still(children), brightness: brightness);
    return take.frame().lint();
  }
}

extension on List<LintFinding> {
  Iterable<String> get rules => map((finding) => finding.rule);

  /// The findings of [rule].
  List<LintFinding> of(String rule) =>
      where((finding) => finding.rule == rule).toList();
}

void main() {
  testWidgets("reports text that something covers in part", (tester) async {
    final findings = await tester.lintOf([
      const Positioned(
        left: 100,
        top: 100,
        child: Text("Covered label", style: TextStyle(fontSize: 40)),
      ),
      const Positioned(
        left: 200,
        top: 80,
        width: 300,
        height: 100,
        child: _box,
      ),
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
    final take = await tester.takeOf(_Still([_heading(200)]));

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

  testWidgets("reports a row that overflows only while a stage animates", (
    tester,
  ) async {
    final take = await tester.takeOf(const _Widening());

    final atRest = await take.lint();
    final during = await take.lint(during: true);

    expect(atRest.of("overflow"), isEmpty, reason: "It fits once widened");
    final overflow = during.of("overflow").single;
    expect(overflow.moment!.time < 1.seconds, isTrue);
    expect(overflow.message, contains('"heading"'));
  });

  testWidgets("reports a row that overflows while it keeps moving at rest", (
    tester,
  ) async {
    final take = await tester.takeOf(const _DriftingOverflow());

    final atRest = await take.lint();

    expect(
      atRest.of("overflow"),
      isNotEmpty,
      reason: "A box its content overflows is broken whether it moves or not",
    );
  });

  testWidgets("does not report a label that is too faint while it fades in", (
    tester,
  ) async {
    final take = await tester.takeOf(const _FadeIn());
    await take.seek(stage: 0, time: 400.ms);
    expect(
      take.frame().lint().rules,
      contains("contrast"),
      reason: "Halfway the fade the label is too faint to read",
    );

    final during = await take.lint(during: true);

    expect(during, isEmpty, reason: "Fading is what a fade does");
  });

  testWidgets("does not report a box that crosses a label on its way", (
    tester,
  ) async {
    final take = await tester.takeOf(const _Crossing());
    await take.seek(stage: 0, time: 350.ms);
    expect(
      take.frame().lint().rules,
      contains("overlap"),
      reason: "On its way the box covers the label",
    );

    final during = await take.lint(during: true);

    expect(during, isEmpty, reason: "Things pass each other while they move");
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
      const Positioned(
        left: 100,
        top: 80,
        width: 150,
        height: 100,
        child: _box,
      ),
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
        child: _box,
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

  testWidgets("warns about a picture that says nothing", (tester) async {
    Image picture({String? label, bool decorates = false}) => Image(
      image: MemoryImage(_dot),
      width: 100,
      height: 100,
      semanticLabel: label,
      excludeFromSemantics: decorates,
    );
    final take = await tester.takeOf(
      _Still([
        picture(),
        picture(label: "A map of the city"),
        picture(decorates: true),
        Semantics(label: "The team", child: picture()),
        ExcludeSemantics(child: picture()),
      ]),
    );
    final findings = await take.lint();
    expect(
      [
        for (final finding in findings)
          if (finding.rule == "alt") finding.level,
      ],
      [LintLevel.warning],
      reason: "only the first picture leaves out who cannot see it",
    );
  });

  testWidgets("warns about text too small to read", (tester) async {
    final findings = await tester.lintOf([
      const Positioned(
        left: 100,
        top: 100,
        child: Text("Tiny print", style: TextStyle(fontSize: 10)),
      ),
    ]);

    final small = findings.singleWhere((finding) => finding.rule == "small");
    expect(small.level, LintLevel.warning);
  });

  testWidgets("warns once about a family of small texts", (tester) async {
    final findings = await tester.lintOf([
      Positioned(
        left: 100,
        top: 100,
        child: Row(
          spacing: 20,
          children: [
            for (var number = 1; number <= 5; number++)
              Text("$number", style: const TextStyle(fontSize: 14)),
          ],
        ),
      ),
    ]);

    expect(
      findings.of("small").single.message,
      allOf(contains("5 texts"), contains("14 px, below 18 px")),
    );
  });

  testWidgets("does not warn about text that rounds to readable", (
    tester,
  ) async {
    final findings = await tester.lintOf([
      const Positioned(
        left: 100,
        top: 100,
        child: Text("Almost", style: TextStyle(fontSize: 17.6)),
      ),
    ]);

    expect(
      findings.of("small"),
      isEmpty,
      reason: "18 px is not below 18 px, as the message would print it",
    );
  });

  testWidgets("warns when named shapes run into each other", (tester) async {
    final findings = await tester.lintOf([
      const Positioned(
        left: 300,
        top: 300,
        child: CustomPaint(size: Size(200, 100), painter: _PacketsPainter()),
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
        const _Still([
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

  testWidgets("only warns about a shape behind the very edge of text", (
    tester,
  ) async {
    final findings = await tester.lintOf([
      const Positioned(left: 100, top: 100, width: 24, height: 24, child: _box),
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

  testWidgets("reports a family of unreadable numbers once", (tester) async {
    final findings = await tester.lintOf([
      for (var index = 0; index < 4; index++)
        Positioned(
          left: 100.0 + index * 120,
          top: 100,
          child: Container(
            width: 100,
            height: 100,
            alignment: Alignment.center,
            color: const Color(0xFFFFD54F),
            child: Text(
              "${index + 1}",
              style: const TextStyle(fontSize: 40, color: Color(0xFFFFFFFF)),
            ),
          ),
        ),
    ]);

    expect(
      findings.of("contrast").single.message,
      contains('4 texts "*"'),
      reason: "White numbers on four yellow packets are one problem",
    );
  });

  testWidgets("reports text that only the light theme makes readable", (
    tester,
  ) async {
    const card = Positioned(left: 100, top: 100, child: _Card());
    final light = await tester.lintOf([card]);
    final dark = await tester.lintOf([card], brightness: Brightness.dark);

    expect(light.of("contrast"), isEmpty);
    expect(
      dark.of("contrast").single.message,
      allOf(contains('"Dark grey"'), contains("below 3:1")),
      reason: "Dark text on a card that turns dark is unreadable",
    );
  });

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
          child: CustomPaint(painter: _PacketsPainter()),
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
          child: const Inspect(name: "copy", child: _box),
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
          child: ClipRect(child: CustomPaint(painter: _PacketsPainter())),
        ),
      ),
    ]);

    expect(
      findings.of("escape"),
      isEmpty,
      reason: "Nobody sees the part of a packet that the rail cuts away",
    );
  });

  testWidgets("checks each stage once it has animated", (tester) async {
    final take = await tester.takeOf(const _SlideIn());

    final findings = await take.lint();

    expect(
      findings,
      isEmpty,
      reason:
          "Text that is cut off only while it slides in should not be "
          "reported, since the stage rests with it in view",
    );
  });

  testWidgets("checks only the stages asked for", (tester) async {
    final take = await tester.takeOf(const _Widening());

    final later = await take.lint(during: true, stages: const [1, 9]);

    expect(
      later.rules,
      isNot(contains("overflow")),
      reason: "The heading overflows only in the first stage",
    );
  });

  testWidgets("reports a problem once while its family changes", (
    tester,
  ) async {
    final take = await tester.takeOf(const _GrowingQueue());

    final findings = await take.lint();

    expect(
      findings.of("contrast").single.moment?.stage,
      0,
      reason:
          "A queue that gains a packet in the next stage is the same "
          "problem, reported where it is first seen",
    );
  });

  testWidgets("reports every unnamed shape that leaves, not one of them", (
    tester,
  ) async {
    final take = await tester.takeOf(
      const _Still([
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

  testWidgets("does not report what flies past at rest", (tester) async {
    final take = await tester.takeOf(const _FlyingPast());

    final atRest = await take.lint();
    final during = await take.lint(during: true);

    expect(
      atRest.of("overlap"),
      isEmpty,
      reason: "A packet of a loop that crosses a label at rest is motion",
    );
    expect(
      during.of("overlap"),
      isEmpty,
      reason: "Looking while the stage animates too does not make it wrong",
    );
  });

  testWidgets("at rest judges a still overlap, but not a flood that loops "
      "next to it", (tester) async {
    final take = await tester.takeOf(const _Flood());

    final atRest = await take.lint();
    final during = await take.lint(during: true);

    bool ofTheFlood(LintFinding finding) =>
        finding.shapes.any((shape) => shape.label == "A");
    expect(
      atRest.of("overlap").where(ofTheFlood),
      isEmpty,
      reason:
          "Letters that a loop floods out cover each other on the hub only "
          "on their way: that is motion",
    );
    expect(
      atRest.of("overlap").where((finding) => !ofTheFlood(finding)),
      isNotEmpty,
      reason: "Two labels that cover each other and stand still are judged",
    );
    expect(
      during.of("overlap").where(ofTheFlood),
      isEmpty,
      reason: "Looking while the stage animates too does not make it wrong",
    );
  });

  group("during a page turn", () {
    const leaving = _Still([
      Positioned(
        left: 100,
        top: 100,
        child: Text("Leaving", style: TextStyle(fontSize: 40)),
      ),
      Positioned(left: 600, top: 100, width: 300, height: 100, child: _box),
    ]);

    /// The findings of the frame halfway the turn to [coming].
    Future<List<LintFinding>> turnTo(
      WidgetTester tester,
      _TurnIn coming,
    ) async {
      final take = await tester.take(
        Deck(
          title: "Lint",
          slides: [leaving, coming],
          designSize: const Size(1920, 1080),
        ),
        1,
      );
      await take.seek(stage: 0, time: 300.ms);
      return take.frame().lint();
    }

    testWidgets("never judges the page that leaves against the one that "
        "comes", (tester) async {
      final findings = await turnTo(
        tester,
        const _TurnIn([
          Positioned(left: 120, top: 90, width: 300, height: 100, child: _box),
          Positioned(
            left: 620,
            top: 110,
            child: Text("Coming", style: TextStyle(fontSize: 40)),
          ),
        ]),
      );

      expect(
        findings,
        isEmpty,
        reason:
            "Each page is fine on its own; that they cross while the deck "
            "turns is the turn",
      );
    });

    testWidgets("still reports an overlap on the page that comes", (
      tester,
    ) async {
      final findings = await turnTo(
        tester,
        const _TurnIn([
          Positioned(
            left: 1100,
            top: 100,
            child: Text("Covered label", style: TextStyle(fontSize: 40)),
          ),
          Positioned(left: 1200, top: 80, width: 300, height: 100, child: _box),
        ]),
      );

      expect(
        findings.where(
          (finding) =>
              finding.rule == "overlap" &&
              finding.message.contains('"Covered label"'),
        ),
        hasLength(1),
        reason: "A page is still judged on its own while it turns in",
      );
    });
  });

  testWidgets("does not report text cut off while it slides in", (
    tester,
  ) async {
    final take = await tester.takeOf(const _SlideIn());
    await take.seek(stage: 0, time: 500.ms);
    expect(
      take.frame().lint().rules,
      contains("cut"),
      reason: "On its way in the canvas edge cuts the label",
    );

    final findings = await take.lint(during: true);

    expect(
      findings,
      isEmpty,
      reason: "Text that slides in from beyond the edge is cut on purpose",
    );
  });
}
