import "dart:ui" as ui;

import "package:flutter/rendering.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

const _white = Color(0xFFFFFFFF);
const _red = Color(0xFFFF0000);
const _blue = Color(0xFF0000FF);
const _black = Color(0xFF000000);

/// What happened to the view of one actor.
class _Counts {
  int builds = 0;
  int layouts = 0;
  int paints = 0;
  int taps = 0;
}

class _Fill extends CustomPainter {
  const _Fill(this.counts, this.color);

  final _Counts counts;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    counts.paints++;
    canvas.drawRect(Offset.zero & size, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_Fill oldDelegate) => false;
}

/// A box actor filled with one colour that counts what its view does, and
/// may read an extra move from [move].
class _Piece extends BoxActor {
  factory _Piece(
    String name,
    Rect place, {
    Color color = _white,
    Signal<Matrix4>? move,
    Actor? parent,
    int order = 0,
    bool opaque = false,
  }) {
    final counts = _Counts();
    return _Piece._(
      name,
      Place.rect(place),
      (context) => _view(name, color, counts),
      counts,
      move,
      parent: parent,
      order: order,
      opaque: opaque,
    );
  }

  _Piece._(
    super.name,
    super.place,
    super.builder,
    this.counts,
    this.move, {
    super.parent,
    super.order,
    super.opaque,
  });

  final _Counts counts;
  final Signal<Matrix4>? move;

  static Widget _view(String name, Color color, _Counts counts) {
    counts.builds++;
    return LayoutBuilder(
      builder: (context, constraints) {
        counts.layouts++;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => counts.taps++,
          child: CustomPaint(
            key: ValueKey(name),
            painter: _Fill(counts, color),
            child: const SizedBox.expand(),
          ),
        );
      },
    );
  }

  @override
  Matrix4? transform(DerivedSignals signals) => switch (move) {
    final move? => signals.read(move),
    null => null,
  };
}

extension on Signals {
  /// Puts [actors] on stage in this order, fully there.
  void stage(List<Actor> actors) {
    set(Cast.onStage, Cast(actors));
    for (final actor in actors) {
      set(actor.presence, 1.0);
    }
  }
}

extension on WidgetTester {
  /// Shows [world] over black, filling the 800 by 600 test view, with only
  /// the actors a test staged: the page a deck brings on stage is taken
  /// off, so the black shows wherever no actor draws.
  Future<void> pumpWorld(Signals signals, [Widget world = const World()]) {
    final shown = presentationHarness(
      signals,
      RepaintBoundary(
        child: ColoredBox(color: _black, child: world),
      ),
    );
    final cast = signals.read(Cast.onStage);
    signals.set(
      Cast.onStage,
      Cast([
        for (final actor in cast.actors)
          if (actor is! SlidePage) actor,
      ]),
    );
    return pumpWidget(shown);
  }

  Rect rectOf(String name) => getRect(find.byKey(ValueKey(name)));

  /// The colour drawn at [point] of the view.
  Future<Color> colorAt(Offset point) async {
    final boundary = renderObject<RenderRepaintBoundary>(
      find.byType(RepaintBoundary).first,
    );
    final pixel = await runAsync(() async {
      final image = await boundary.toImage();
      try {
        final data = await image.toByteData(
          format: ui.ImageByteFormat.rawStraightRgba,
        );
        final at = (point.dy.toInt() * image.width + point.dx.toInt()) * 4;
        return Color.fromARGB(
          data!.getUint8(at + 3),
          data.getUint8(at),
          data.getUint8(at + 1),
          data.getUint8(at + 2),
        );
      } finally {
        image.dispose();
      }
    });
    return pixel!;
  }
}

extension on CommonFinders {
  Finder get world => byElementPredicate(
    (element) =>
        element is RenderObjectElement && element.renderObject is RenderWorld,
    description: "the render object of a World",
  );
}

void main() {
  testWidgets("text in an actor starts from the theme's body style", (
    tester,
  ) async {
    TextStyle? inActor;
    TextStyle? ofTheme;
    final note = BoxActor(
      "note",
      const Place.rect(Rect.fromLTWH(0, 0, 200, 100)),
      (context) {
        inActor = DefaultTextStyle.of(context).style;
        ofTheme = Theme.of(context).textTheme.bodyMedium;
        return const Text("note");
      },
    );
    final signals = Signals()..stage([note]);

    await tester.pumpWorld(signals);

    expect(ofTheme, isNotNull);
    expect(
      inActor,
      ofTheme,
      reason: "An actor is not on a page, which would give its text a style",
    );
  });

  testWidgets("shows the actors on stage and rebuilds when the cast changes", (
    tester,
  ) async {
    final a = _Piece("a", const Rect.fromLTWH(100, 50, 200, 100));
    final b = _Piece("b", const Rect.fromLTWH(400, 300, 50, 50));
    final signals = Signals()..stage([a]);
    await tester.pumpWorld(signals);

    expect(tester.rectOf("a"), const Rect.fromLTWH(100, 50, 200, 100));
    expect(find.byKey(const ValueKey("b")), findsNothing);

    signals.stage([a, b]);
    await tester.pump();

    expect(tester.rectOf("b"), const Rect.fromLTWH(400, 300, 50, 50));

    signals.set(Cast.onStage, Cast([b]));
    await tester.pump();

    expect(find.byKey(const ValueKey("a")), findsNothing);
  });

  testWidgets(
    "a change of presence, box, move or camera rebuilds nothing and repaints",
    (tester) async {
      final camera = Signal.constant(
        const Rect.fromLTWH(0, 0, 800, 600),
        debugLabel: "camera",
      );
      final move = Signal.constant(Matrix4.identity(), debugLabel: "move");
      final a = _Piece("a", const Rect.fromLTWH(0, 0, 100, 100));
      final b = _Piece("b", const Rect.fromLTWH(200, 0, 100, 100), move: move);
      final signals = Signals()..stage([a, b]);
      await tester.pumpWorld(signals, World(camera: camera));
      final world = tester.renderObject<RenderWorld>(find.world);
      final contentPaints = a.counts.paints + b.counts.paints;

      Future<void> expectPaintOnly(String what, VoidCallback change) async {
        expect(world.debugNeedsPaint, isFalse);
        change();
        expect(
          world.debugNeedsPaint,
          isTrue,
          reason: "A change of $what should repaint the world",
        );
        expect(
          world.debugNeedsLayout,
          isFalse,
          reason: "A change of $what should not lay anything out",
        );
        await tester.pump();
        expect(
          a.counts.builds + b.counts.builds,
          2,
          reason: "A change of $what should not rebuild a widget",
        );
        expect(
          a.counts.layouts + b.counts.layouts,
          2,
          reason: "A change of $what should not lay out an actor",
        );
        expect(
          a.counts.paints + b.counts.paints,
          contentPaints,
          reason: "A change of $what should not redraw what an actor shows",
        );
      }

      await expectPaintOnly("presence", () => signals.set(a.presence, 0.5));
      await expectPaintOnly(
        "where a box stands",
        () => signals.set(
          a.place,
          const Place.rect(Rect.fromLTWH(50, 300, 100, 100)),
        ),
      );
      expect(tester.rectOf("a"), const Rect.fromLTWH(50, 300, 100, 100));
      await expectPaintOnly(
        "a move",
        () => signals.set(move, Matrix4.diagonal3Values(2, 2, 1)),
      );
      expect(tester.rectOf("b"), const Rect.fromLTWH(150, -50, 200, 200));
      await expectPaintOnly(
        "the camera",
        () => signals.set(camera, const Rect.fromLTWH(0, 0, 400, 300)),
      );
      expect(tester.rectOf("a"), const Rect.fromLTWH(100, 600, 200, 200));
    },
  );

  testWidgets("a change of the size of a box lays out only that actor", (
    tester,
  ) async {
    final a = _Piece("a", const Rect.fromLTWH(0, 0, 100, 100));
    final b = _Piece("b", const Rect.fromLTWH(200, 0, 100, 100));
    final signals = Signals()..stage([a, b]);
    await tester.pumpWorld(signals);
    final world = tester.renderObject<RenderWorld>(find.world);

    signals.set(a.place, const Place.rect(Rect.fromLTWH(0, 0, 150, 80)));

    expect(world.debugNeedsLayout, isTrue);
    await tester.pump();
    expect(tester.rectOf("a"), const Rect.fromLTWH(0, 0, 150, 80));
    expect(a.counts.layouts, 2);
    expect(
      b.counts.layouts,
      1,
      reason: "An actor whose size stayed should not be laid out again",
    );
    expect(
      a.counts.builds + b.counts.builds,
      2,
      reason: "A new size should not rebuild a widget",
    );
  });

  testWidgets("the world listens to exactly the signals that place an actor", (
    tester,
  ) async {
    final a = _Piece("a", const Rect.fromLTWH(0, 0, 100, 100));
    final signals = Signals();
    final before = signals.subscriptionCount;
    await tester.pumpWorld(signals);
    final withoutActor = signals.subscriptionCount;

    signals
      ..set(Cast.onStage, signals.read(Cast.onStage).entered(a))
      ..set(a.presence, 1.0);
    await tester.pump();

    expect(
      signals.subscriptionCount - withoutActor,
      5,
      reason:
          "The opacity, transform, arrival and wash of the actor's "
          "transition, and its place",
    );

    await tester.pumpWidget(const SizedBox());
    expect(
      signals.subscriptionCount,
      before,
      reason: "A world that is gone should listen to nothing",
    );
  });

  testWidgets("a washed actor over another hides the one behind it", (
    tester,
  ) async {
    final behind = _Piece("behind", const Rect.fromLTWH(0, 0, 200, 200));
    final front = _Piece(
      "front",
      const Rect.fromLTWH(0, 0, 100, 100),
      color: _blue,
      order: 1,
    );
    final signals = Signals()..stage([behind, front]);
    await tester.pumpWorld(signals);
    signals.set(front.transition.wash, dimmedWash);
    await tester.pump();
    final page = Theme.of(
      tester.element(find.byKey(const ValueKey("front"))),
    ).colorScheme.surface;
    final washed = Color.alphaBlend(page.withValues(alpha: dimmedWash), _blue);
    final shown = await tester.colorAt(const Offset(50, 50));

    expect(
      [shown.r, shown.g, shown.b].map((c) => (c * 255).round()),
      [washed.r, washed.g, washed.b].map(
        (c) => inInclusiveRange((c * 255).round() - 1, (c * 255).round() + 1),
      ),
      reason:
          "The front actor should be drawn whole under the colour of the "
          "page, so nothing of the white actor behind it shows",
    );
    expect(
      await tester.colorAt(const Offset(150, 150)),
      _white,
      reason: "The wash should cover the washed actor's box only",
    );
  });

  testWidgets("a child stands in its parent's box and fades with it", (
    tester,
  ) async {
    final parent = _Piece("parent", const Rect.fromLTWH(100, 100, 300, 300));
    final child = _Piece(
      "child",
      const Rect.fromLTWH(50, 50, 100, 100),
      parent: parent,
    );
    final signals = Signals()..stage([child, parent]);
    await tester.pumpWorld(signals);

    expect(tester.rectOf("child"), const Rect.fromLTWH(150, 150, 100, 100));

    signals.set(parent.presence, 0.5);
    await tester.pump();

    final overParent = await tester.colorAt(const Offset(120, 120));
    final overChild = await tester.colorAt(const Offset(200, 200));
    expect(overParent.r, closeTo(0.5, 0.02));
    expect(
      overChild.r,
      closeTo(0.5, 0.02),
      reason:
          "Parent and child should fade as one picture, so the child does "
          "not show through twice where it overlaps its parent",
    );
  });

  testWidgets("a child whose parent is not on stage is not shown", (
    tester,
  ) async {
    final parent = _Piece("parent", const Rect.fromLTWH(100, 100, 300, 300));
    final child = _Piece(
      "child",
      const Rect.fromLTWH(50, 50, 100, 100),
      parent: parent,
    );
    final signals = Signals()..stage([child]);
    await tester.pumpWorld(signals);

    expect(find.byKey(const ValueKey("child")), findsNothing);
  });

  testWidgets("an actor without a box fills its parent", (tester) async {
    final page = _FillActor("page");
    final card = _Piece("card", const Rect.fromLTWH(100, 100, 300, 200));
    final inner = _FillActor("inner", parent: card);
    final signals = Signals()..stage([page, card, inner]);
    await tester.pumpWorld(signals);

    expect(tester.rectOf("page"), const Rect.fromLTWH(0, 0, 800, 600));
    expect(tester.rectOf("inner"), const Rect.fromLTWH(100, 100, 300, 200));
  });

  testWidgets("siblings draw by order, ties in the order they entered", (
    tester,
  ) async {
    const overlap = Offset(150, 150);
    final top = _Piece(
      "top",
      const Rect.fromLTWH(100, 100, 100, 100),
      order: 1,
    );
    final below = _Piece(
      "below",
      const Rect.fromLTWH(100, 100, 100, 100),
      color: _red,
    );
    final late = _Piece(
      "late",
      const Rect.fromLTWH(100, 100, 100, 100),
      color: _blue,
    );
    final signals = Signals()..stage([top, below]);
    await tester.pumpWorld(signals);

    expect(
      await tester.colorAt(overlap),
      _white,
      reason: "A higher order should draw over a lower one that entered later",
    );

    signals.stage([below, late]);
    await tester.pump();
    expect(
      await tester.colorAt(overlap),
      _blue,
      reason: "With the same order, the actor that entered last draws on top",
    );

    signals.stage([late, below]);
    await tester.pump();
    expect(await tester.colorAt(overlap), _red);
  });

  testWidgets("a box of exactly the height of its view does not cut the "
      "view, whatever fraction its top is at", (tester) async {
    // A portrait with a name under it that is 198.8 high in all, as in the
    // lesson that reported a cut name at the tops 428.07 and 440.6.
    const height = 198.8;
    final portrait = BoxActor(
      "portrait",
      const Place.rect(Rect.fromLTWH(466, 428.07, 140, height)),
      (context) => const Align(
        alignment: Alignment.topCenter,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(width: 140, height: 140),
            SizedBox(height: 8),
            SizedBox(key: ValueKey("name"), width: 78, height: 50.8),
          ],
        ),
      ),
      clip: Clip.hardEdge,
    );
    final signals = Signals()..stage([portrait]);
    await tester.pumpWorld(signals);

    for (final top in [428.07, 440.6, for (var i = 1; i < 100; i++) i / 100]) {
      final box = Rect.fromLTWH(466, top, 140, height);
      signals.set(portrait.place, Place.rect(box));
      await tester.pump();

      // A column that does not fit its box reports an overflow, which
      // fails the test.
      expect(tester.takeException(), isNull, reason: "at top $top");
      expect(
        tester.getSize(find.byKey(const ValueKey("name"))),
        const Size(78, 50.8),
        reason: "at top $top",
      );
      expect(
        tester.rectOf("name").bottom,
        moreOrLessEquals(box.bottom, epsilon: 1e-9),
        reason: "The name should end where the box ends, at top $top",
      );
    }
  });

  testWidgets("an actor on stage that is gone is laid out and not painted", (
    tester,
  ) async {
    final a = _Piece("a", const Rect.fromLTWH(0, 0, 100, 100));
    final signals = Signals()..set(Cast.onStage, Cast([a]));
    await tester.pumpWorld(signals);

    expect(
      tester.getSize(find.byKey(const ValueKey("a"))),
      const Size(100, 100),
    );
    expect(a.counts.layouts, 1);
    expect(a.counts.paints, 0);

    signals.set(a.presence, 1.0);
    await tester.pump();
    expect(a.counts.paints, 1);
  });

  testWidgets("an actor covered by an opaque later sibling is not painted", (
    tester,
  ) async {
    final move = Signal.constant(Matrix4.identity(), debugLabel: "move");
    final a = _Piece("a", const Rect.fromLTWH(50, 50, 100, 100));
    final child = _Piece(
      "child",
      const Rect.fromLTWH(20, 20, 50, 50),
      parent: a,
    );
    final cover = _Piece(
      "cover",
      const Rect.fromLTWH(0, 0, 400, 400),
      opaque: true,
      move: move,
    );
    final signals = Signals()..stage([a, child, cover]);
    await tester.pumpWorld(signals);

    expect(a.counts.paints, 0);
    expect(child.counts.paints, 0);
    expect(cover.counts.paints, 1);

    signals.set(cover.presence, 0.5);
    await tester.pump();
    expect(
      a.counts.paints,
      1,
      reason: "A cover that is fading shows what is behind it",
    );

    final other = _Piece("other", const Rect.fromLTWH(50, 50, 100, 100));
    final sticksOut = _Piece(
      "sticks out",
      const Rect.fromLTWH(380, 0, 100, 100),
      parent: other,
    );
    final moved = _Piece("moved", const Rect.fromLTWH(50, 50, 100, 100));
    signals
      ..set(cover.presence, 1.0)
      ..set(move, Matrix4.diagonal3Values(0.5, 0.5, 1))
      ..stage([moved, cover]);
    await tester.pump();
    expect(
      moved.counts.paints,
      1,
      reason: "A cover with a move does not count as covering",
    );

    signals
      ..set(move, Matrix4.identity())
      ..stage([other, sticksOut, cover]);
    await tester.pump();
    expect(
      other.counts.paints,
      1,
      reason: "An actor with a child outside the cover is still drawn",
    );
  });

  testWidgets("an actor outside the camera is not painted", (tester) async {
    final camera = Signal.constant(
      const Rect.fromLTWH(1000, 1000, 800, 600),
      debugLabel: "camera",
    );
    final a = _Piece("a", const Rect.fromLTWH(0, 0, 100, 100));
    final seen = _Piece("seen", const Rect.fromLTWH(1700, 1500, 200, 200));
    final signals = Signals()..stage([a, seen]);
    await tester.pumpWorld(signals, World(camera: camera));

    expect(a.counts.paints, 0);
    expect(
      seen.counts.paints,
      1,
      reason: "An actor partly inside the camera is drawn",
    );

    signals.set(camera, const Rect.fromLTWH(0, 0, 800, 600));
    await tester.pump();
    expect(a.counts.paints, 1);
  });

  testWidgets("the camera maps world coordinates to the widget", (
    tester,
  ) async {
    final camera = Signal.constant(
      const Rect.fromLTWH(100, 100, 400, 300),
      debugLabel: "camera",
    );
    final a = _Piece("a", const Rect.fromLTWH(200, 150, 100, 100));
    final signals = Signals()..stage([a]);
    await tester.pumpWorld(signals, World(camera: camera));

    expect(tester.rectOf("a"), const Rect.fromLTWH(200, 100, 200, 200));
    expect(await tester.colorAt(const Offset(210, 110)), _white);
    expect(await tester.colorAt(const Offset(390, 290)), _white);
    expect(await tester.colorAt(const Offset(190, 110)), _black);
    expect(await tester.colorAt(const Offset(410, 290)), _black);
  });

  testWidgets("an actor's view can be a world with its own camera", (
    tester,
  ) async {
    final innerCamera = Signal.constant(
      const Rect.fromLTWH(0, 0, 200, 100),
      debugLabel: "inner camera",
    );
    final star = _Piece("star", const Rect.fromLTWH(50, 25, 50, 25));
    final unlisted = _Piece("unlisted", const Rect.fromLTWH(0, 0, 10, 10));
    final window = BoxActor(
      "window",
      const Place.rect(Rect.fromLTWH(100, 100, 400, 200)),
      (context) => World(camera: innerCamera, actors: [star]),
    );
    final signals = Signals()
      ..stage([window, unlisted])
      ..set(star.presence, 1.0);
    await tester.pumpWorld(signals);

    expect(
      tester.rectOf("star"),
      const Rect.fromLTWH(200, 150, 100, 50),
      reason: "The inner camera doubles what the window shows",
    );
    expect(
      find.byKey(const ValueKey("unlisted")),
      findsOneWidget,
      reason:
          "A world given its actors shows those, so the cast roots stay "
          "in the outer world only",
    );
    expect(await tester.colorAt(const Offset(250, 175)), _white);

    signals.set(innerCamera, const Rect.fromLTWH(50, 25, 50, 25));
    await tester.pump();
    expect(tester.rectOf("star"), const Rect.fromLTWH(100, 100, 400, 200));
  });

  testWidgets("a world that names an actor stands it in that world, also "
      "when its place names a parent outside it", (tester) async {
    final innerCamera = Signal.constant(
      const Rect.fromLTWH(0, 0, 200, 100),
      debugLabel: "inner camera",
    );
    final card = _Piece("card", const Rect.fromLTWH(0, 0, 10, 10));
    final star = _Piece("star", const Rect.fromLTWH(50, 25, 50, 25));
    final window = BoxActor(
      "window",
      const Place.rect(Rect.fromLTWH(100, 100, 400, 200)),
      (context) => World(camera: innerCamera, actors: [star]),
    );
    final signals = Signals()
      ..stage([window, card])
      ..set(star.presence, 1.0)
      ..set(
        star.place,
        const Place.rect(Rect.fromLTWH(50, 25, 50, 25)).inside(card),
      );
    await tester.pumpWorld(signals);

    expect(tester.takeException(), isNull);
    expect(
      tester.rectOf("star"),
      const Rect.fromLTWH(200, 150, 100, 50),
      reason: "The world that names the star is where it stands",
    );
  });

  testWidgets("a tap reaches the actor under it through camera and move", (
    tester,
  ) async {
    final camera = Signal.constant(
      const Rect.fromLTWH(0, 0, 400, 300),
      debugLabel: "camera",
    );
    final move = Signal.constant(
      Matrix4.diagonal3Values(0.5, 0.5, 1),
      debugLabel: "move",
    );
    final floor = _Piece("floor", const Rect.fromLTWH(0, 0, 400, 300));
    final small = _Piece(
      "small",
      const Rect.fromLTWH(100, 100, 100, 100),
      move: move,
    );
    final gone = _Piece("gone", const Rect.fromLTWH(300, 200, 100, 100));
    final signals = Signals()
      ..stage([floor, small, gone])
      ..set(gone.presence, 0.0);
    await tester.pumpWorld(signals, World(camera: camera));

    // The box is at (200, 200) to (400, 400) on screen; halved about its
    // centre it is at (250, 250) to (350, 350).
    await tester.tapAt(const Offset(300, 300));
    expect(small.counts.taps, 1);
    expect(floor.counts.taps, 0);

    await tester.tapAt(const Offset(220, 220));
    expect(
      small.counts.taps,
      1,
      reason: "A tap outside the moved box should not reach it",
    );
    expect(floor.counts.taps, 1);

    await tester.tapAt(const Offset(700, 500));
    expect(
      gone.counts.taps,
      0,
      reason: "An actor that is not drawn should not take a tap",
    );
    expect(floor.counts.taps, 2);
  });

  testWidgets("a world inside an actor has to name its actors", (tester) async {
    final inner = BoxActor(
      "inner",
      const Place.rect(Rect.fromLTWH(0, 0, 100, 100)),
      (context) => const World(),
    );
    final signals = Signals()..stage([inner]);

    await tester.pumpWorld(signals);

    expect(
      tester.takeException(),
      isFlutterError,
      reason: "A world that draws the cast it stands in would never end",
    );
  });
}

/// An actor with no box of its own.
class _FillActor extends Actor {
  _FillActor(super.name, {Actor? parent}) : _fill = Place.fill.inside(parent);

  final Place _fill;

  @override
  Place box(DerivedSignals signals) => _fill;

  @override
  Widget build(BuildContext context) => SizedBox.expand(key: ValueKey(name));
}
