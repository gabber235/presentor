import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";

/// Shows [child] on a slide with nothing else on it.
final _board = BoxActor(
  "board",
  const Place.rect(Rect.fromLTWH(0, 0, 800, 450)),
  (context) => ActorEdges(
    edges: [ActorEdge(_a, _b)],
    paintEdge: (canvas, from, to) => canvas
      ..inspectAs("link")
      ..drawLine(
        from,
        to,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4,
      ),
  ),
);
BoxActor _dot(String name, Offset corner) => BoxActor(
  name,
  Place.at(corner),
  (context) => const SizedBox(width: 20, height: 20),
  parent: _board,
);
final _a = _dot("a", const Offset(90, 90));
final _b = _dot("b", const Offset(290, 90));

/// A slide with a line between two dots of a board.
class _Linked extends Slide {
  const _Linked();

  @override
  String get id => "_Linked";

  @override
  bool get hasFooter => false;

  @override
  Widget build(BuildContext context) => const SizedBox.expand();

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {
      yield* ref.all([
        for (final actor in [_board, _a, _b])
          actor.fadeIn(duration: Duration.zero),
      ]);
    });
  }
}

class _Still extends Slide {
  const _Still(this.child);

  @override
  String get id => "_Still";

  final Widget child;

  @override
  bool get hasFooter => false;

  @override
  Widget build(BuildContext context) => Stack(children: [child]);

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {});
  }
}

/// Draws a filled circle named "packet 1" at (200, 200) after moving the
/// canvas 10 to the right, and an unnamed stroked line.
class _PacketPainter extends CustomPainter {
  const _PacketPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..translate(10, 0)
      ..inspectAs("packet 1")
      ..drawCircle(const Offset(200, 200), 20, Paint())
      ..restore()
      ..drawLine(
        Offset.zero,
        const Offset(50, 0),
        Paint()..style = PaintingStyle.stroke,
      );
  }

  @override
  bool shouldRepaint(_PacketPainter oldDelegate) => false;
}

/// Paints [text] with a [TextPainter] at (100, 100), right aligned in 400
/// pixels.
class _TextPainter extends CustomPainter {
  const _TextPainter(this.text);

  final String text;

  @override
  void paint(Canvas canvas, Size size) {
    TextPainter(
        text: TextSpan(text: text, style: const TextStyle(fontSize: 20)),
        textAlign: TextAlign.right,
        textDirection: TextDirection.ltr,
      )
      ..layout(minWidth: 400, maxWidth: 400)
      ..paint(canvas, const Offset(100, 100));
  }

  @override
  bool shouldRepaint(_TextPainter oldDelegate) => false;
}

/// Fills a 200 by 40 rect from the top left of a canvas it is given less
/// room than.
class _WidePainter extends CustomPainter {
  const _WidePainter();

  @override
  void paint(Canvas canvas, Size size) =>
      canvas.drawRect(const Rect.fromLTWH(0, 0, 200, 40), Paint());

  @override
  bool shouldRepaint(_WidePainter oldDelegate) => false;
}

extension on Frame {
  /// The shapes [painter] drew.
  Iterable<Shape> from(String painter) =>
      shapes.where((shape) => shape.source == painter);
}

extension on WidgetTester {
  /// The frame of a slide that shows only [child], on an 800 by 450 canvas.
  Future<Frame> frameOf(Widget child) async {
    final take = await this.take(
      Deck(
        title: "Frames",
        slides: [_Still(child)],
        designSize: const Size(800, 450),
      ),
      0,
    );
    return take.frame();
  }
}

void main() {
  testWidgets("finds text where it is drawn on the canvas", (tester) async {
    final frame = await tester.frameOf(
      const Positioned(
        left: 100,
        top: 50,
        child: Text("Hello", style: TextStyle(fontSize: 20)),
      ),
    );

    final hello = frame.shapes.singleWhere((shape) => shape.label == "Hello");
    expect(hello.kind, ShapeKind.text);
    expect(
      hello.bounds.left,
      closeTo(100, 1),
      reason: "Text bounds should be in canvas pixels",
    );
    expect(
      hello.bounds.top,
      inInclusiveRange(50, 60),
      reason: "Text bounds should hug the glyphs inside their line",
    );
    expect(hello.fontSize, 20, reason: "Text should report its font size");
  });

  testWidgets("sees the lines between actors, which paint without a "
      "painter", (tester) async {
    final take = await tester.take(
      const Deck(
        title: "Frames",
        slides: [_Linked()],
        designSize: Size(800, 450),
      ),
      0,
    );
    final frame = take.frame();

    final link = frame.shapes.singleWhere((shape) => shape.label == "link");
    final scale = frame.canvas.width / 800;
    expect(link.bounds.center.dx, closeTo(200 * scale, 1));
    expect(link.bounds.center.dy, closeTo(100 * scale, 1));
  });

  testWidgets("leaves out what is invisible", (tester) async {
    final frame = await tester.frameOf(
      const Opacity(opacity: 0, child: Text("Hidden")),
    );

    expect(
      frame.shapes.where((shape) => shape.label == "Hidden"),
      isEmpty,
      reason: "Fully transparent content is not on screen",
    );
  });

  testWidgets("finds what custom painters draw, with their names", (
    tester,
  ) async {
    final frame = await tester.frameOf(
      const Positioned(
        left: 0,
        top: 0,
        child: CustomPaint(size: Size(400, 400), painter: _PacketPainter()),
      ),
    );

    final packet = frame.shapes.singleWhere(
      (shape) => shape.label == "packet 1",
    );
    expect(packet.kind, ShapeKind.circle);
    expect(packet.solid, isTrue, reason: "A filled circle covers its area");
    expect(
      packet.bounds,
      rectMoreOrLessEquals(
        Rect.fromCircle(center: const Offset(210, 200), radius: 20),
        epsilon: 0.5,
      ),
      reason: "Painted shapes should follow the canvas transform",
    );
    expect(packet.source, "_PacketPainter");

    final line = frame.shapes.singleWhere(
      (shape) => shape.kind == ShapeKind.line,
    );
    expect(line.solid, isFalse, reason: "A line does not cover an area");
    expect(line.label, isNull, reason: "A name applies to one drawing only");
  });

  testWidgets("knows which named regions a shape is in", (tester) async {
    final frame = await tester.frameOf(
      const Positioned(
        left: 300,
        top: 100,
        child: Inspect(
          name: "queue",
          child: SizedBox(width: 200, height: 60, child: Text("packet")),
        ),
      ),
    );

    final queue = frame.named("queue").single;
    expect(queue.kind, ShapeKind.region);
    expect(
      queue.bounds,
      rectMoreOrLessEquals(const Rect.fromLTWH(300, 100, 200, 60)),
    );
    final packet = frame.shapes.singleWhere((shape) => shape.label == "packet");
    expect(packet.within, ["queue"]);
  });

  testWidgets("sees the fill of a shape decoration, as chips draw it", (
    tester,
  ) async {
    final frame = await tester.frameOf(
      const Positioned(
        left: 40,
        top: 40,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: Color(0xFFFFE0B2),
            shape: StadiumBorder(),
          ),
          child: SizedBox(width: 120, height: 32),
        ),
      ),
    );

    final pill = frame.shapes.singleWhere(
      (shape) => shape.kind == ShapeKind.box,
    );
    expect(
      (pill.bounds, pill.color, pill.solid),
      (const Rect.fromLTWH(40, 40, 120, 32), const Color(0xFFFFE0B2), true),
      reason: "Text on a chip is judged against the chip's own fill",
    );
  });

  testWidgets("cuts shapes to the clips around them", (tester) async {
    final frame = await tester.frameOf(
      const Positioned(
        left: 0,
        top: 0,
        width: 100,
        height: 100,
        child: ClipRect(
          child: OverflowBox(
            alignment: Alignment.topLeft,
            maxWidth: 300,
            child: ColoredBox(
              color: Color(0xFF00AA00),
              child: SizedBox(width: 300, height: 100),
            ),
          ),
        ),
      ),
    );

    final box = frame.shapes.singleWhere(
      (shape) => shape.kind == ShapeKind.box,
    );
    expect(
      box.bounds,
      rectMoreOrLessEquals(const Rect.fromLTWH(0, 0, 100, 100)),
      reason: "Only the part inside the clip is on screen",
    );
  });

  testWidgets("sees a stand-in for live content as the picture it stands for", (
    tester,
  ) async {
    final frame = await tester.frameOf(
      const Positioned(
        left: 100,
        top: 50,
        width: 200,
        height: 200,
        child: LiveOnly(label: "Rive cat", child: SizedBox()),
      ),
    );

    final cat = frame.shapes.single;
    expect(
      (cat.kind, cat.label, cat.bounds),
      (ShapeKind.image, "Rive cat", const Rect.fromLTWH(100, 50, 200, 200)),
      reason:
          "Live, the animation fills the box; the placeholder's outline "
          "and text are never seen",
    );
  });

  testWidgets("sees only the pages a wipe shows, each cut to its part", (
    tester,
  ) async {
    final frame = await tester.frameOf(
      Positioned.fill(
        child: SignaledWipe(
          signal: Signal.constant(0.5, debugLabel: "page"),
          children: [
            for (var page = 0; page < 3; page++)
              ColoredBox(
                color: const Color(0xFF00AA00),
                child: Center(child: Text("page $page")),
              ),
          ],
        ),
      ),
    );

    expect(
      [for (final shape in frame.shapes) ?shape.label],
      ["page 0", "page 1"],
      reason:
          "Halfway from the first page to the second, the third is not "
          "painted",
    );
    expect(
      [
        for (final shape in frame.shapes)
          if (shape.kind == ShapeKind.box) shape.bounds,
      ],
      [
        const Rect.fromLTRB(400, 0, 800, 450),
        const Rect.fromLTRB(0, 0, 400, 450),
      ],
      reason: "Each page shows only the part of the view the wipe gives it",
    );
  });

  testWidgets("cuts a painter only where its parent clips", (tester) async {
    final frame = await tester.frameOf(
      const Positioned(
        left: 0,
        top: 0,
        width: 100,
        height: 100,
        child: Stack(
          children: [
            CustomPaint(size: Size(100, 100), painter: _WidePainter()),
          ],
        ),
      ),
    );

    expect(
      frame.from("_WidePainter").single.bounds.width,
      closeTo(200, 0.5),
      reason:
          "A stack clips only once a child overflows it, so a painter "
          "drawing past its own size shows",
    );
  });

  testWidgets("bounds a quarter circle by the quarter it fills", (
    tester,
  ) async {
    final frame = await tester.frameOf(
      const Positioned(
        left: 100,
        top: 100,
        child: Tile(
          shape: TileShape.quarter,
          turns: 3,
          color: Color(0xFFFF8800),
          size: 40,
        ),
      ),
    );

    expect(
      frame.shapes.singleWhere((shape) => shape.kind == ShapeKind.arc).bounds,
      rectMoreOrLessEquals(const Rect.fromLTWH(100, 100, 40, 40)),
    );
  });

  testWidgets("finds painted text on its line", (tester) async {
    final frame = await tester.frameOf(
      const Positioned(
        left: 0,
        top: 0,
        child: CustomPaint(size: Size(600, 300), painter: _TextPainter("Hi")),
      ),
    );

    final text = frame.from("_TextPainter").single;
    expect(
      text.bounds.left,
      closeTo(460, 1),
      reason: "Right aligned text starts where its line does",
    );
    expect(text.bounds.right, closeTo(500, 1));
  });

  testWidgets("leaves out an empty painted text", (tester) async {
    final frame = await tester.frameOf(
      const Positioned(
        left: 0,
        top: 0,
        child: CustomPaint(size: Size(600, 300), painter: _TextPainter("")),
      ),
    );

    expect(frame.from("_TextPainter"), isEmpty);
  });

  testWidgets("knows the colours things are painted in", (tester) async {
    final frame = await tester.frameOf(
      const Positioned(
        left: 100,
        top: 100,
        child: ColoredBox(
          color: Color(0xFF00AA00),
          child: Text("Ink", style: TextStyle(color: Color(0xFFFF0000))),
        ),
      ),
    );

    final text = frame.shapes.singleWhere((shape) => shape.label == "Ink");
    final box = frame.shapes.singleWhere(
      (shape) => shape.kind == ShapeKind.box,
    );
    expect(
      (text.color, box.color),
      (const Color(0xFFFF0000), const Color(0xFF00AA00)),
    );
    expect(
      frame.background,
      isNotNull,
      reason: "The slide's background is left out of the shapes, not lost",
    );
  });

  testWidgets("a see through layer over the whole slide tints its background", (
    tester,
  ) async {
    final plain = await tester.frameOf(const SizedBox());
    final dimmed = await tester.frameOf(
      const Positioned.fill(child: ColoredBox(color: Color(0x80000000))),
    );

    expect(
      dimmed.background,
      Color.alphaBlend(const Color(0x80000000), plain.background!),
      reason: "Text over a dimmed slide is read against the dimmed colour",
    );
    expect(
      dimmed.shapes.where((shape) => shape.kind == ShapeKind.box),
      isEmpty,
    );
  });
}
