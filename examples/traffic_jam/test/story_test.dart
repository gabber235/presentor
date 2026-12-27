import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:traffic_jam/traffic_jam.dart";

extension on WidgetTester {
  Future<Presentor> open({
    Size size = const Size(1280, 720),
    int slide = 0,
    bool reduced = false,
  }) async {
    view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(view.reset);
    await pumpWidget(
      MaterialApp(
        theme: trafficJamDeck.effectiveTheme,
        home: Presentation(
          slides: trafficJamDeck.slides,
          initialSlide: slide,
          positionMemory: PositionMemory.none,
          reducesMotion: reduced,
        ),
      ),
    );
    await settle();
    return widget<PresentationData>(
      find.byType(PresentationData).first,
    ).presentor;
  }

  Future<void> settle() async {
    await pump(16.ms);
    await pump(35.seconds);
    await pump();
  }

  Future<void> stepWith(LogicalKeyboardKey key) async {
    await sendKeyEvent(key);
    await settle();
  }
}

void main() {
  testWidgets("select either direction and pull out both traces", (
    tester,
  ) async {
    final show = await tester.open(slide: 5);
    await tester.tap(find.byKey(const ValueKey("Follow the white dot")));
    await tester.settle();
    expect(
      find.text("Jam"),
      findsOneWidget,
      reason: "following the car should reveal the opposite direction",
    );
    await tester.tap(
      find.byKey(const ValueKey("Follow the jam")),
      warnIfMissed: false,
    );
    await tester.pump(500.ms);
    await tester.stepWith(LogicalKeyboardKey.pageDown);
    for (final name in ["Trace the white dot", "Trace all 22 cars"]) {
      await tester.tap(find.byKey(ValueKey(name)));
      await tester.settle();
      expect(
        find.text("30 s"),
        findsOneWidget,
        reason: "$name should reach the end of the run",
      );
    }
    expect(
      show.position.value,
      const PresentationPosition(6, 2),
      reason: "the full history should hold",
    );
  });

  testWidgets("earlier rows stay in place when replaying the handoff", (
    tester,
  ) async {
    final show = await tester.open(slide: 4);
    await tester.stepWith(LogicalKeyboardKey.pageDown);
    await tester.stepWith(LogicalKeyboardKey.pageDown);
    for (final time in [3.5, 4.5, 5.3]) {
      await tester.tap(find.byKey(ValueKey("Replay $time seconds")));
      await tester.pump(300.ms);
      expect(
        find.text("$time s"),
        findsOneWidget,
        reason: "each replay belongs to its own snapshot",
      );
    }
    expect(
      show.position.value,
      const PresentationPosition(4, 2),
      reason: "replaying should not remove later rows",
    );
  });

  testWidgets("hold a small arc, slide to a neighbour and release to brake", (
    tester,
  ) async {
    final show = await tester.open(slide: 3, size: const Size(390, 844));
    await tester.stepWith(LogicalKeyboardKey.pageDown);
    final hand = await tester.startGesture(const Offset(195, 378));
    await tester.pump(300.ms);
    await hand.moveBy(const Offset(55, 0));
    await tester.pump(150.ms);
    await hand.up();
    await tester.settle();
    expect(
      show.position.value,
      const PresentationPosition(3, 2),
      reason: "release chooses a car without swiping to another slide",
    );
    await tester.tap(find.byKey(const ValueKey("Replay the brake")));
    await tester.settle();
    expect(
      show.position.value,
      const PresentationPosition(3, 2),
      reason: "a replay should stay with the same car",
    );
  });

  testWidgets("the road can be measured again without leaving the stage", (
    tester,
  ) async {
    final show = await tester.open(slide: 1);
    await tester.stepWith(LogicalKeyboardKey.pageDown);
    await tester.tap(
      find.byKey(const ValueKey("Retrace the 230 metre circuit")),
    );
    await tester.pump(500.ms);
    await tester.tap(
      find.byKey(const ValueKey("Retrace the 230 metre circuit")),
    );
    await tester.settle();
    expect(
      show.position.value,
      const PresentationPosition(1, 1),
      reason: "a second lap should take over the first",
    );
    expect(
      find.text("230 m"),
      findsOneWidget,
      reason: "the circumference should stay visible",
    );
  });

  testWidgets("six windscreens answer on an upright phone", (tester) async {
    final show = await tester.open(size: const Size(390, 844));
    for (var i = 1; i <= 6; i++) {
      await tester.tap(find.byKey(ValueKey("Ride with car $i")));
      await tester.pump(16.ms);
    }
    await tester.settle();
    expect(
      show.position.value,
      PresentationPosition.start,
      reason: "the chosen seat rides with the queue without advancing",
    );
    expect(
      find.textContaining("Where’s"),
      findsOneWidget,
      reason: "the question should stay on screen during the ride",
    );
  });
}
