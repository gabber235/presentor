import "package:flutter/gestures.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

final _stage = Signal.constant(0, debugLabel: "ink stage");

/// Shows its number and stage, over two stages.
class _Slide extends Slide {
  const _Slide(this.number) : id = "slide_$number";

  @override
  final String id;

  final int number;

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {
      ref.set(_stage, 0);
    });
    yield ref.stage("two", (ref) sync* {
      ref.set(_stage, 1);
    });
  }

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) =>
        Center(child: Text("slide $number stage ${ref.watch(_stage)}")),
  );
}

class _Fullscreen extends ChangeNotifier implements FullscreenController {
  int exits = 0;

  @override
  bool get isFullscreen => true;

  @override
  int get screenCount => 1;

  @override
  bool get onTwoScreens => false;

  @override
  Future<void> enter() async {}

  @override
  Future<bool> exit() async {
    exits++;
    return true;
  }

  @override
  Future<void> swapScreens() async {}

  @override
  void presenterChanged(AppWindow? window) {}
}

extension on WidgetTester {
  /// Shows two slides designed for 1920 by 1080 in a window half that size,
  /// so one window pixel is two canvas units.
  Future<_Fullscreen> pumpDeck() async {
    view
      ..physicalSize = const Size(960, 540)
      ..devicePixelRatio = 1;
    addTearDown(view.reset);
    final fullscreen = _Fullscreen();
    await pumpWidget(
      MaterialApp(
        home: Presentation(
          slides: const [_Slide(1), _Slide(2)],
          designSize: const Size(1920, 1080),
          positionMemory: PositionMemory.none,
          fullscreen: fullscreen,
        ),
      ),
    );
    await pump();
    return fullscreen;
  }

  Future<void> pressKey(LogicalKeyboardKey key) async {
    await sendKeyEvent(key);
    await pump(16.ms);
  }

  Future<void> swipeLeft({
    PointerDeviceKind kind = PointerDeviceKind.touch,
  }) async {
    await flingFrom(
      const Offset(800, 270),
      const Offset(-600, 0),
      3000,
      deviceKind: kind,
    );
    await pump(16.ms);
  }

  /// Whether the dock button labelled [label] shows its tool as on.
  bool toolOn(String label) => widget<DockButton>(
    find.byWidgetPredicate(
      (widget) => widget is DockButton && widget.label == label,
    ),
  ).active!;

  SlideInk get ink => widget<InkLayer>(find.byType(InkLayer)).ink;

  bool shows(String text) => find.text(text).evaluate().isNotEmpty;
}

void main() {
  testWidgets("D draws on the slide in canvas units", (tester) async {
    await tester.pumpDeck();

    await tester.pressKey(LogicalKeyboardKey.keyD);
    await tester.dragFrom(const Offset(100, 100), const Offset(50, 0));
    await tester.pump();

    final strokes = tester.ink.strokesOf(0);
    expect(strokes, hasLength(1), reason: "A drag should draw one line");
    expect(
      strokes.single.first,
      equals(const Offset(200, 200)),
      reason:
          "The line should start under the finger, in canvas units of the "
          "slide, which is shown at half size",
    );
    expect(
      tester.toolOn("Pen"),
      isTrue,
      reason: "The pen button in the dock should show the pen is on",
    );
  });

  testWidgets("a mouse draws only while its button is down", (tester) async {
    await tester.pumpDeck();
    await tester.pressKey(LogicalKeyboardKey.keyD);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(100, 100));
    await mouse.moveTo(const Offset(200, 100));
    await mouse.down(const Offset(200, 100));
    await mouse.moveTo(const Offset(300, 100));
    await mouse.up();
    await mouse.moveTo(const Offset(400, 100));
    await mouse.removePointer();

    expect(
      tester.ink.strokesOf(0).single,
      equals([const Offset(400, 200), const Offset(600, 200)]),
      reason: "Only the movement with the button down should draw",
    );
  });

  testWidgets("swipes do not change the stage while a tool is on", (
    tester,
  ) async {
    await tester.pumpDeck();

    for (final key in [LogicalKeyboardKey.keyD, LogicalKeyboardKey.keyL]) {
      await tester.pressKey(key);
      await tester.swipeLeft();
      expect(
        tester.shows("slide 1 stage 0"),
        isTrue,
        reason: "A swipe with $key on should draw or point, not navigate",
      );
      await tester.pressKey(key);
    }

    await tester.swipeLeft();
    expect(
      tester.shows("slide 1 stage 1"),
      isTrue,
      reason: "Swipes should navigate again once the tool is put away",
    );
  });

  testWidgets("each slide keeps its own drawing until C clears it", (
    tester,
  ) async {
    await tester.pumpDeck();
    await tester.pressKey(LogicalKeyboardKey.keyD);
    await tester.dragFrom(const Offset(100, 100), const Offset(50, 0));

    await tester.pressKey(LogicalKeyboardKey.pageDown);
    await tester.pressKey(LogicalKeyboardKey.pageDown);
    expect(
      tester.ink.strokesOf(1),
      isEmpty,
      reason: "The next slide should start without a drawing",
    );
    await tester.pressKey(LogicalKeyboardKey.keyC);

    await tester.pressKey(LogicalKeyboardKey.pageUp);
    expect(
      tester.ink.strokesOf(0),
      hasLength(1),
      reason: "Clearing slide 2 should keep the drawing on slide 1",
    );

    await tester.pressKey(LogicalKeyboardKey.keyC);
    expect(
      tester.ink.strokesOf(0),
      isEmpty,
      reason: "C should clear the drawing of the current slide",
    );
  });

  testWidgets("after the end the last slide is still the one drawn on", (
    tester,
  ) async {
    await tester.pumpDeck();
    for (var step = 0; step < 4; step++) {
      await tester.pressKey(LogicalKeyboardKey.pageDown);
    }
    await tester.pressKey(LogicalKeyboardKey.keyD);
    await tester.dragFrom(const Offset(100, 100), const Offset(50, 0));
    await tester.pump();
    expect(
      tester.ink.strokesOf(1),
      hasLength(1),
      reason: "The presenter view and the audience both go on showing it",
    );
    expect(
      tester.widget<InkLayer>(find.byType(InkLayer)).slide,
      1,
      reason: "The audience should see what is drawn in the presenter view",
    );
    await tester.pressKey(LogicalKeyboardKey.keyC);
    expect(
      tester.ink.strokesOf(1),
      isEmpty,
      reason: "C should clear what is shown",
    );
  });

  testWidgets("a view of its own offers to clear the slide it is on", (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(960, 540)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final presentor = Presentor(
      signals: Signals(),
      slides: const [_Slide(1), _Slide(2)],
    );
    addTearDown(presentor.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: PresentationData(
          presentor: presentor,
          signals: presentor.signals,
          child: PresentationView(
            presentor: presentor,
            fullscreen: _Fullscreen(),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tapAt(const Offset(100, 520));
    await tester.pump(300.ms);
    presentor.jumpTo(const PresentationPosition(1));
    await tester.pump();
    tester.ink.startStroke(1, const Offset(12, 14));
    await tester.pump();
    expect(
      find.tooltip("Clear drawing (C)"),
      findsOneWidget,
      reason: "The bar should look at the slide shown now",
    );
    await tester.pump(3.seconds);
  });

  testWidgets("Escape puts the tool away before leaving fullscreen", (
    tester,
  ) async {
    final fullscreen = await tester.pumpDeck();
    await tester.pressKey(LogicalKeyboardKey.keyL);

    await tester.pressKey(LogicalKeyboardKey.escape);
    expect(
      tester.toolOn("Laser"),
      isFalse,
      reason: "Escape should put the laser away",
    );
    expect(
      fullscreen.exits,
      equals(0),
      reason: "The first Escape should not also leave fullscreen",
    );

    await tester.pressKey(LogicalKeyboardKey.escape);
    expect(
      fullscreen.exits,
      equals(1),
      reason: "Escape without a tool should leave fullscreen as before",
    );
  });

  testWidgets("the laser draws nothing", (tester) async {
    await tester.pumpDeck();
    await tester.pressKey(LogicalKeyboardKey.keyL);

    await tester.dragFrom(const Offset(100, 100), const Offset(50, 0));

    expect(
      tester.ink.strokesOf(0),
      isEmpty,
      reason: "Pointing with the laser should not leave lines",
    );
  });

  testWidgets("a finger reaches the pen through the dock", (tester) async {
    await tester.pumpDeck();

    await tester.tapAt(const Offset(100, 520));
    await tester.pump(300.ms);
    await tester.tap(find.tooltip("Pen (D)"));
    await tester.pump(300.ms);
    await tester.dragFrom(const Offset(100, 100), const Offset(50, 0));

    expect(
      tester.ink.strokesOf(0),
      hasLength(1),
      reason: "On a smartboard the pen should work without a keyboard",
    );
    expect(
      find.tooltip("Clear drawing (C)"),
      findsOneWidget,
      reason: "The dock should offer to clear once there is a drawing",
    );
    await tester.pump(3.seconds);
  });
}
