import "package:flutter/gestures.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

final _stages = [
  for (var slide = 0; slide < 12; slide++)
    Signal.constant(0, debugLabel: "stage $slide"),
];

/// Shows `"slide 3 stage 1"` and the like over two stages, numbered from 1
/// like the presenter types it.
class _NumberedSlide extends Slide {
  const _NumberedSlide(this.index) : id = "slide_$index";

  @override
  final String id;

  final int index;

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {
      ref.set(_stages[index], 0);
    });
    yield* ref.stage("two", (ref) sync* {
      ref.set(_stages[index], 1);
    });
  }

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) =>
        Text("slide ${index + 1} stage ${ref.watch(_stages[index])}"),
  );
}

final _overview = find.byType(SlideOverview);
final _typedNumber = find.byKey(const ValueKey("slide_number"));

Finder _thumbnail(int number) => find.descendant(
  of: _overview,
  matching: find.textContaining("slide $number stage"),
);

extension on WidgetTester {
  Future<void> pumpDeck({int slides = 12}) async {
    view
      ..physicalSize = const Size(1600, 900)
      ..devicePixelRatio = 1;
    addTearDown(view.reset);
    await pumpWidget(
      MaterialApp(
        home: Presentation(
          slides: [
            for (var index = 0; index < slides; index++) _NumberedSlide(index),
          ],
          designSize: const Size(1920, 1080),
          positionMemory: PositionMemory.none,
        ),
      ),
    );
    await pump();
  }

  Future<void> pressKey(LogicalKeyboardKey key) async {
    await sendKeyEvent(key);
    await pump(16.ms);
    await pump(16.ms);
  }

  Future<void> type(String digits) async {
    for (final digit in digits.split("")) {
      await pressKey(
        LogicalKeyboardKey.findKeyByKeyId(
          LogicalKeyboardKey.digit0.keyId + int.parse(digit),
        )!,
      );
    }
  }

  bool get dockShown =>
      widget<AnimatedOpacity>(
        find.byKey(const ValueKey("presenter_dock")),
      ).opacity ==
      1;

  /// Whether the presentation shows [text] with the overview closed.
  bool shows(String text) =>
      _overview.evaluate().isEmpty && find.text(text).evaluate().isNotEmpty;
}

void main() {
  group("typing a slide number", () {
    testWidgets("then Enter goes to that slide", (tester) async {
      await tester.pumpDeck();

      await tester.type("12");
      expect(
        find.descendant(of: _typedNumber, matching: find.text("12")),
        findsOneWidget,
        reason: "The typed number should be shown in the dock while typing",
      );
      expect(
        tester.dockShown,
        isTrue,
        reason: "The dock should stay up while a number is typed",
      );

      await tester.pressKey(LogicalKeyboardKey.enter);
      expect(
        tester.shows("slide 12 stage 0"),
        isTrue,
        reason: "Enter should go to slide 12 from its first stage",
      );
      expect(
        _typedNumber,
        findsNothing,
        reason: "The number should disappear once it is used",
      );
    });

    testWidgets("goes back to an earlier slide", (tester) async {
      await tester.pumpDeck();
      await tester.type("9");
      await tester.pressKey(LogicalKeyboardKey.enter);

      await tester.type("3");
      await tester.pressKey(LogicalKeyboardKey.numpadEnter);

      expect(
        tester.shows("slide 3 stage 0"),
        isTrue,
        reason: "Typing a smaller number should go back to that slide",
      );
    });

    testWidgets("past the last slide goes to the last slide", (tester) async {
      await tester.pumpDeck();

      await tester.type("99");
      await tester.pressKey(LogicalKeyboardKey.enter);

      expect(
        tester.shows("slide 12 stage 0"),
        isTrue,
        reason: "A number past the end should stop at the last slide",
      );
    });

    testWidgets("Backspace removes the last digit", (tester) async {
      await tester.pumpDeck();

      await tester.type("47");
      await tester.pressKey(LogicalKeyboardKey.backspace);
      await tester.pressKey(LogicalKeyboardKey.enter);

      expect(
        tester.shows("slide 4 stage 0"),
        isTrue,
        reason: "Backspace should leave 4 of the typed 47",
      );
    });

    testWidgets("Escape forgets the number and stays in fullscreen", (
      tester,
    ) async {
      await tester.pumpDeck();

      await tester.type("5");
      await tester.pressKey(LogicalKeyboardKey.escape);
      await tester.pressKey(LogicalKeyboardKey.enter);

      expect(
        _typedNumber,
        findsNothing,
        reason: "Escape should forget the typed number",
      );
      expect(
        tester.shows("slide 1 stage 0"),
        isTrue,
        reason: "Enter after Escape should not go anywhere",
      );
    });

    testWidgets("another key forgets the number and works as usual", (
      tester,
    ) async {
      await tester.pumpDeck();

      await tester.type("5");
      await tester.pressKey(LogicalKeyboardKey.arrowRight);

      expect(
        _typedNumber,
        findsNothing,
        reason: "Navigating should forget the typed number",
      );
      expect(
        tester.shows("slide 1 stage 1"),
        isTrue,
        reason: "The arrow key should still move to the next stage",
      );
    });
  });

  group("the overview", () {
    testWidgets("O shows every slide at its last stage", (tester) async {
      await tester.pumpDeck(slides: 3);

      await tester.pressKey(LogicalKeyboardKey.keyO);
      await tester.pump(16.ms);

      for (var number = 1; number <= 3; number++) {
        expect(
          _thumbnail(number),
          findsOneWidget,
          reason: "The overview should show a thumbnail of slide $number",
        );
        expect(
          find.text("slide $number stage 1"),
          findsOneWidget,
          reason: "Thumbnails should show their slide at its last stage",
        );
      }
      expect(
        tester.takeException(),
        isNull,
        reason:
            "Showing the slide being presented as a thumbnail should not "
            "fail next to the presented copy",
      );
    });

    testWidgets("O again or Escape closes it where the slides were", (
      tester,
    ) async {
      await tester.pumpDeck();
      await tester.pressKey(LogicalKeyboardKey.arrowRight);

      for (final key in [LogicalKeyboardKey.keyO, LogicalKeyboardKey.escape]) {
        await tester.pressKey(LogicalKeyboardKey.keyO);
        await tester.pressKey(key);

        expect(
          tester.shows("slide 1 stage 1"),
          isTrue,
          reason: "$key should close the overview on the same slide and stage",
        );
      }
    });

    testWidgets("arrows and Enter go to the selected slide", (tester) async {
      await tester.pumpDeck();

      await tester.pressKey(LogicalKeyboardKey.keyO);
      await tester.pressKey(LogicalKeyboardKey.arrowRight);
      await tester.pressKey(LogicalKeyboardKey.arrowDown);
      await tester.pressKey(LogicalKeyboardKey.enter);

      expect(
        tester.shows("slide 6 stage 0"),
        isTrue,
        reason:
            "Right then down from slide 1 in four columns should go to "
            "slide 6",
      );
    });

    testWidgets("a tap goes to that slide", (tester) async {
      await tester.pumpDeck();

      await tester.pressKey(LogicalKeyboardKey.keyO);
      await tester.tap(
        find.descendant(of: _overview, matching: find.text("3")),
      );
      await tester.pump(16.ms);

      expect(
        tester.shows("slide 3 stage 0"),
        isTrue,
        reason: "Tapping a thumbnail should go to its slide",
      );
    });

    testWidgets("typed digits select the slide with that number", (
      tester,
    ) async {
      await tester.pumpDeck();

      await tester.pressKey(LogicalKeyboardKey.keyO);
      await tester.type("11");
      await tester.pressKey(LogicalKeyboardKey.enter);

      expect(
        tester.shows("slide 11 stage 0"),
        isTrue,
        reason: "Typing 11 in the overview should select slide 11",
      );
    });

    testWidgets("swipes do not move between stages behind it", (tester) async {
      await tester.pumpDeck();

      await tester.pressKey(LogicalKeyboardKey.keyO);
      await tester.fling(_overview, const Offset(-600, 0), 2000);
      await tester.pump(1.seconds);
      await tester.pressKey(LogicalKeyboardKey.escape);

      expect(
        tester.shows("slide 1 stage 0"),
        isTrue,
        reason: "A swipe on the overview should not advance the slides",
      );
    });
  });

  group("the dock", () {
    testWidgets("hides until the pointer nears the bottom", (tester) async {
      await tester.pumpDeck();
      expect(tester.dockShown, isFalse, reason: "The slide should start clean");

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(800, 450));
      await mouse.moveTo(const Offset(800, 880));
      await tester.pump(300.ms);
      expect(
        tester.dockShown,
        isTrue,
        reason: "Moving the mouse to the bottom edge should show the dock",
      );

      await mouse.moveTo(const Offset(800, 300));
      await tester.pump(3.seconds);
      expect(
        tester.dockShown,
        isFalse,
        reason: "The dock should hide again after a moment",
      );
      await mouse.removePointer();
    });

    testWidgets("a tap at the bottom shows it and its buttons work", (
      tester,
    ) async {
      await tester.pumpDeck();

      await tester.tapAt(const Offset(200, 880));
      await tester.pump(300.ms);
      await tester.tap(find.tooltip("All slides (O)"));
      await tester.pump(300.ms);

      expect(
        _overview,
        findsOneWidget,
        reason: "A finger should reach the overview through the dock",
      );
      await tester.pump(3.seconds);
    });
  });
}
