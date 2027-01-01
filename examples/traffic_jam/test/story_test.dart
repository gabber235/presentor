import "package:flutter/rendering.dart";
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
    List<Slide>? slides,
  }) async {
    view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(view.reset);
    await pumpWidget(
      MaterialApp(
        theme: trafficJamDeck.effectiveTheme,
        home: Presentation(
          slides: slides ?? trafficJamDeck.slides,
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
  testWidgets("Replay outlines leave the phone times clear", (tester) async {
    final show = await tester.open(slide: 4, size: const Size(390, 844));
    show.jumpTo(const PresentationPosition(4, 2));
    await tester.settle();
    for (final time in [3.5, 4.5, 5.3]) {
      final top = tester.getTopLeft(
        find.byKey(ValueKey("Replay $time seconds")),
      );
      final label = tester.getTopLeft(find.text("$time s"));
      expect(
        label.dy - top.dy,
        greaterThan(6),
        reason: "The focus border needs clear space above $time s",
      );
    }
  });

  testWidgets("Four large cars fit each replay strip on a phone", (
    tester,
  ) async {
    const size = Size(390, 844);
    final show = await tester.open(slide: 4, size: size);
    show.jumpTo(const PresentationPosition(4, 2));
    await tester.settle();
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byType(RepaintBoundary).first,
    );
    final pixels = await tester.runAsync(() async {
      final image = await boundary.toImage();
      final data = await image.toByteData();
      image.dispose();
      return data!.buffer.asUint8List();
    });
    for (final time in [3.5, 4.5, 5.3]) {
      final row = tester
          .getCenter(find.byKey(ValueKey("Replay $time seconds")))
          .dy
          .round();
      var cars = 0;
      var onCar = false;
      for (var x = 30; x < size.width; x++) {
        var ink = 0;
        for (var y = row - 20; y <= row + 20; y++) {
          final i = (y * size.width.toInt() + x) * 4;
          if (pixels![i + 1] < 210 && pixels[i + 2] < 150) ink++;
        }
        if (ink >= 34 && !onCar) cars++;
        if (ink >= 34) onCar = true;
        if (ink == 0) onCar = false;
      }
      expect(
        cars,
        4,
        reason:
            "At $time seconds, four distinct car bodies should each be at least 34 px tall",
      );
      expect(
        onCar,
        isFalse,
        reason: "The leading car should fit within the screen",
      );
    }
  });

  testWidgets("Brake again follows the model after slides move", (
    tester,
  ) async {
    final reordered = trafficJamDeck.slides.toList()..removeAt(0);
    final show = await tester.open(slide: 6, slides: reordered);
    await tester.tap(find.byKey(const ValueKey("Rewind to two seconds")));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey("Brake again")));
    await tester.settle();
    expect(
      show.currentSlide?.id,
      "model",
      reason: "The car picker belongs to the model wherever the talk puts it",
    );
    expect(
      show.position.value.stage,
      1,
      reason: "The audience should be ready to choose a car",
    );
  });

  testWidgets("the deck lays out the road within reach on a phone", (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(DeckApp(deck: trafficJamDeck));
    await tester.settle();
    final show =
        tester
            .widget<PresentationData>(find.byType(PresentationData).first)
            .presentor
          ..jumpTo(const PresentationPosition(3, 1));
    await tester.settle();
    await tester.tapAt(const Offset(195, 378));
    await tester.settle();
    expect(
      show.position.value,
      const PresentationPosition(3, 2),
      reason: "Tapping the top car on the phone road should brake it",
    );
  });

  testWidgets("choose the top car with a tap, without dragging", (
    tester,
  ) async {
    final show = await tester.open(slide: 3, size: const Size(390, 844));
    await tester.stepWith(LogicalKeyboardKey.pageDown);
    await tester.tapAt(const Offset(195, 378));
    await tester.settle();
    expect(
      show.position.value,
      const PresentationPosition(3, 2),
      reason: "a quick tap should commit the nearest driver",
    );
    final dot = tester.getCenter(
      find.byKey(const ValueKey("Replay the brake")),
    );
    expect(
      dot.dx,
      greaterThan(195),
      reason: "the chosen car should have travelled clockwise from the top",
    );
    expect(
      dot.dy,
      lessThan(500),
      reason: "the selected roof should still be in the first quadrant",
    );
  });

  testWidgets("only a gesture on the road takes over navigation", (
    tester,
  ) async {
    final show = await tester.open(slide: 3, size: const Size(390, 844));
    await tester.stepWith(LogicalKeyboardKey.pageDown);
    await tester.tapAt(const Offset(195, 160));
    await tester.settle();
    expect(
      show.position.value,
      const PresentationPosition(3, 1),
      reason: "a tap on the heading should not select a driver",
    );
    await tester.flingFrom(const Offset(85, 160), const Offset(270, 0), 1200);
    await tester.settle();
    expect(
      show.position.value,
      const PresentationPosition(3, 0),
      reason: "a swipe above the ring should still go back",
    );
  });
  testWidgets(
    "a focused playhead steps in seconds and leaves Page keys alone",
    (tester) async {
      final show = await tester.open(slide: 7);
      final slider = find.descendant(
        of: find.byKey(const ValueKey("Seek")),
        matching: find.byType(GestureDetector),
      );
      Focus.of(tester.element(slider)).requestFocus();
      await tester.pump();
      await tester.stepWith(LogicalKeyboardKey.arrowLeft);
      expect(
        find.text("29 s"),
        findsOneWidget,
        reason: "the focused range takes the arrow keys",
      );
      await tester.stepWith(LogicalKeyboardKey.pageDown);
      expect(
        show.currentSlideIndex,
        8,
        reason: "Page Down still navigates while focused",
      );
    },
  );

  for (final (size, reduced) in [
    (const Size(1280, 720), false),
    (const Size(1024, 768), false),
    (const Size(390, 844), true),
  ]) {
    testWidgets("every click there and back at $size", (tester) async {
      final show = await tester.open(size: size, reduced: reduced);
      const stops = [1, 2, 3, 3, 3, 2, 3, 1, 2, 2];
      final path = [
        for (final (slide, count) in stops.indexed)
          for (var stage = 0; stage < count; stage++)
            PresentationPosition(slide, stage),
      ];
      for (final position in path.skip(1)) {
        await tester.stepWith(LogicalKeyboardKey.pageDown);
        expect(
          show.position.value,
          position,
          reason: "Next must reach $position without input",
        );
        expect(
          tester.takeException(),
          isNull,
          reason: "the stage must fit at $size",
        );
      }
      expect(
        find.text("A wave."),
        findsOneWidget,
        reason: "the post should reveal the answer even without a tap",
      );
      for (final position in path.reversed.skip(1)) {
        await tester.stepWith(LogicalKeyboardKey.pageUp);
        expect(
          show.position.value,
          position,
          reason: "Back must return to $position",
        );
      }
      expect(
        find.textContaining("Where’s"),
        findsOneWidget,
        reason: "review should restore the opening question",
      );
    });
  }
  testWidgets("the controller, post and circular arrow respond", (
    tester,
  ) async {
    final show = await tester.open(slide: 8);
    await tester.tap(
      find.byKey(const ValueKey("Engage automatic speed control")),
    );
    await tester.settle();
    expect(
      show.position.value,
      const PresentationPosition(8, 1),
      reason: "the white vehicle should engage its controller",
    );
    await tester.stepWith(LogicalKeyboardKey.pageDown);
    await tester.tap(find.byKey(const ValueKey("What went past you?")));
    await tester.settle();
    expect(
      find.text("A wave."),
      findsOneWidget,
      reason: "the fixed post should reveal the answer",
    );
    await tester.tap(find.byKey(const ValueKey("Start over")));
    await tester.settle();
    expect(
      show.position.value,
      PresentationPosition.start,
      reason: "the arrow should take us back to the queue",
    );
  });

  testWidgets("parking a running plot preserves its playhead on Back", (
    tester,
  ) async {
    final show = await tester.open(slide: 7);
    final plot = tester.getRect(find.byKey(const ValueKey("Seek"))).deflate(24);
    await tester.tapAt(plot.center);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey("Resume this history")));
    await tester.pump();
    await tester.pump(2.seconds);
    expect(
      find.text("17 s"),
      findsOneWidget,
      reason: "play resumes from the chosen time",
    );
    await tester.stepWith(LogicalKeyboardKey.pageDown);
    expect(
      show.currentSlideIndex,
      8,
      reason: "the controller is a separate experiment",
    );
    await tester.stepWith(LogicalKeyboardKey.pageUp);
    expect(
      find.text("17 s"),
      findsOneWidget,
      reason: "leaving the plot should park it",
    );
  });

  testWidgets("seek, erase the tap, then try another car", (tester) async {
    final show = await tester.open(slide: 7, size: const Size(390, 844));
    final plot = tester.getRect(find.byKey(const ValueKey("Seek"))).deflate(24);
    await tester.dragFrom(
      plot.bottomRight.translate(0, 8),
      Offset(-.4 * plot.width, 0),
    );
    await tester.pump();
    expect(
      find.text("18 s"),
      findsOneWidget,
      reason: "the plot and the handle should seek together",
    );
    await tester.tap(find.byKey(const ValueKey("Rewind to two seconds")));
    await tester.pump();
    expect(
      find.text("2 s"),
      findsOneWidget,
      reason: "rewind goes to the last frame before braking",
    );
    await tester.tap(find.byKey(const ValueKey("Let it run")));
    await tester.settle();
    expect(
      find.text("30 s"),
      findsOneWidget,
      reason: "the even run should finish without more input",
    );
    expect(
      find.bySemanticsLabel(RegExp("evenly spaced")),
      findsOneWidget,
      reason: "the plot should no longer announce a queue in the even run",
    );
    expect(
      show.currentSlideIndex,
      7,
      reason: "playing the model should never advance the deck",
    );
    await tester.tap(find.byKey(const ValueKey("Rewind to two seconds")));
    await tester.pump();
    expect(
      find.byKey(const ValueKey("Brake again")),
      findsOneWidget,
      reason: "the audience can try another brake after the even run",
    );
  });
  testWidgets("a fresh pick replaces a parked future after navigating back", (
    tester,
  ) async {
    final show = await tester.open(slide: 7, size: const Size(390, 844));
    final plot = tester.getRect(find.byKey(const ValueKey("Seek"))).deflate(24);
    await tester.tapAt(plot.center);
    await tester.pump();
    show.jumpTo(const PresentationPosition(3, 1));
    await tester.settle();
    await tester.tapAt(const Offset(195, 378));
    await tester.settle();
    show.jumpTo(const PresentationPosition(7, 0));
    await tester.settle();
    expect(
      find.text("30 s"),
      findsOneWidget,
      reason: "choosing a new driver should open the full new history",
    );
  });
  testWidgets("a replacement starts at the car picker", (tester) async {
    final show = await tester.open(slide: 7);
    await tester.tap(find.byKey(const ValueKey("Rewind to two seconds")));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey("Brake again")));
    await tester.settle();
    expect(
      show.position.value,
      const PresentationPosition(3, 1),
      reason: "the new run should start without the previous selection",
    );
  });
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
