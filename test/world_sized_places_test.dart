import "dart:ui" as ui;

import "package:flutter/rendering.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

const _red = Color(0xFFFF0000);
const _blue = Color(0xFF0000FF);
const _black = Color(0xFF000000);

final _board = Slot("board");

/// How wide the chip is, which a signal changes without moving it.
final _chipWidth = Signal<double>(() => 40, debugLabel: "chip width");

/// A board that fills its slot and draws nothing itself.
final _parent = BoxActor("parent", _board, (context) => const SizedBox());

/// A red chip in the bottom right corner of the board, as wide as
/// [_chipWidth] says.
final _chip = BoxActor(
  "chip",
  const Place.align(Alignment.bottomRight),
  (context) => ConsumerBuilder(
    builder: (context, ref) => SizedBox(
      key: const ValueKey("chip"),
      width: ref.watch(_chipWidth),
      height: 40,
      child: const ColoredBox(color: _red),
    ),
  ),
  parent: _parent,
);

/// A blue tag that stands under the chip, 10 pixels away.
final _tag = BoxActor(
  "tag",
  Place.beside(_chip, side: Alignment.bottomCenter),
  (context) => const SizedBox(
    key: ValueKey("tag"),
    width: 20,
    height: 20,
    child: ColoredBox(color: _blue),
  ),
  parent: _parent,
);

/// A page that keeps the board's room, 400 by 300 at (100, 100), and draws
/// it in its own paint order.
class _Page extends Actor {
  _Page() : super("page", order: SlidePage.ground);

  @override
  String? get partName => null;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 100, top: 100),
    child: Align(
      alignment: Alignment.topLeft,
      child: SizedBox(
        width: 400,
        height: 300,
        child: SlotBox(_board, depth: SlotDepth.inPage),
      ),
    ),
  );
}

extension on WidgetTester {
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

void main() {
  Future<Signals> show(WidgetTester tester, List<Actor> actors) async {
    final signals = Signals();
    final shown = presentationHarness(
      signals,
      const RepaintBoundary(
        child: ColoredBox(color: _black, child: World()),
      ),
    );
    // Only these actors: not the page the harness's presentor turned to.
    signals.set(Cast.onStage, Cast(actors));
    for (final actor in actors) {
      signals.set(actor.presence, 1.0);
    }
    await tester.pumpWidget(shown);
    return signals;
  }

  testWidgets("a view that sizes itself stands where its place says in the "
      "size it wants", (tester) async {
    await show(tester, [_Page(), _parent, _chip]);

    expect(
      tester.getRect(find.byKey(const ValueKey("chip"))),
      const Rect.fromLTWH(460, 360, 40, 40),
    );
  });

  testWidgets("a place of a kind the world does not know is laid out by its "
      "own rule", (tester) async {
    final diagonal = BoxActor(
      "diagonal",
      const _Diagonal(0.25),
      (context) =>
          const SizedBox(key: ValueKey("diagonal"), width: 40, height: 20),
      parent: _parent,
    );
    await show(tester, [_Page(), _parent, diagonal]);

    expect(
      tester.getRect(find.byKey(const ValueKey("diagonal"))),
      const Rect.fromLTWH(100 + 90, 100 + 70, 40, 20),
      reason: "A quarter along the free room of 360 by 280",
    );
  });

  testWidgets("a view that grows is drawn again where it stands now, also "
      "when a page draws it", (tester) async {
    final signals = await show(tester, [_Page(), _parent, _chip]);
    expect(await tester.colorAt(const Offset(430, 380)), isNot(_red));

    signals.set(_chipWidth, 100.0);
    await tester.pump();

    expect(
      tester.getRect(find.byKey(const ValueKey("chip"))),
      const Rect.fromLTWH(400, 360, 100, 40),
    );
    expect(
      await tester.colorAt(const Offset(430, 380)),
      _red,
      reason: "The box in the page paints the chip at its new size",
    );
  });

  testWidgets("an actor beside another follows it in the same frame", (
    tester,
  ) async {
    final signals = await show(tester, [_Page(), _parent, _chip, _tag]);
    final before = tester.getRect(find.byKey(const ValueKey("tag")));
    expect(before, const Rect.fromLTWH(470, 410, 20, 20));

    signals.set(
      _chip.place,
      const Place.align(Alignment.topLeft).inside(_parent),
    );
    await tester.pump();

    expect(
      tester.getRect(find.byKey(const ValueKey("tag"))),
      const Rect.fromLTWH(110, 150, 20, 20),
    );
  });

  test("entering with an entrance puts an actor on stage and lets it "
      "arrive", () {
    final harness = AnimationHarness((ref) sync* {
      yield* ref(_chip.enter(Entrance.pop));
    })..run(100.ms);

    expect(harness.read(Cast.onStage).contains(_chip), isTrue);
    expect(
      harness.read(_chip.transition.arrival).progress,
      inExclusiveRange(0, 1),
    );

    harness.run(1.seconds);
    expect(harness.read(_chip.presence), 1);
    expect(harness.read(_chip.transition.arrival).progress, 1);
  });
}

/// A place [t] of the way along the diagonal of the room the view leaves
/// free in its parent: a kind of place that only this test knows.
final class _Diagonal extends LaidOutPlace {
  const _Diagonal(this.t);

  final double t;

  @override
  Offset cornerIn(Size parent, Size own) =>
      Offset(parent.width - own.width, parent.height - own.height) * t;

  @override
  bool operator ==(Object other) => other is _Diagonal && other.t == t;

  @override
  int get hashCode => t.hashCode;
}
