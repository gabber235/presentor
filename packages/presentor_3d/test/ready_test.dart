import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/presentor_3d.dart";
import "package:presentor_3d/src/render/space_view.dart";
import "package:presentor_test/presentor_test.dart" hide Shape;

class _Nearer extends Slide {
  static final _room = Space("room", loads: _reads);

  static Future<void>? _reading;
  static Future<void> _reads() => _reading ??= Future.delayed(1.ms);

  static final _box = Solid(
    "box",
    const Spot(960, 540),
    (read) => const Shape.box(
      500,
      500,
      60,
      surface: Surface(Color(0xff2f6fb0)),
    ),
    space: _room,
    page: (context) => const Center(child: Text("A page")),
  );

  @override
  String get id => "nearer";

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("far", (ref) => [_room.fadeIn(), _box.fadeIn()]);
    yield ref.stage(
      "near",
      (ref) => [_room.look(const Shot.at(960, 540, height: 300), 1.seconds)],
    );
  }
}

void main() {
  final deck = Deck(title: "Talk", slides: [_Nearer()]);
  final key = GlobalKey();

  Future<RenderObject> show(WidgetTester tester, int stage) async {
    tester.view
      ..physicalSize = deck.canvasSize * .5
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: deck.still(
          0,
          stage: stage,
          brightness: Brightness.light,
          fit: true,
        ),
      ),
    );
    await tester.pump(5.seconds);
    return key.currentContext!.findRenderObject()!;
  }

  testWidgets("the page of the next still does not wait for all light", (
    tester,
  ) async {
    final settling = Stopwatch()..start();
    await tester.waitUntilReady(await show(tester, 1));
    settling.stop();
    final space = RenderSpace.of(await show(tester, 0))!;
    expect(
      space.scene!.isReady,
      isFalse,
      reason: "Seen from further away the page is drawn anew",
    );
    final waiting = Stopwatch()..start();
    while (!space.scene!.isReady && waiting.elapsed < settling.elapsed * 2) {
      await tester.runAsync(() => Future<void>.delayed(1.ms));
      await tester.pump();
    }
    expect(
      waiting.elapsed,
      lessThan(settling.elapsed * .5),
      reason:
          "Light that settles should not queue up before a page: "
          "it took ${settling.elapsed} to settle",
    );
  });

  testWidgets("the next test in a file gets the engine too", (tester) async {
    await tester.waitUntilReady(await show(tester, 0), limit: 30.seconds);
  });
}
