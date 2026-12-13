import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

final _stage = Signal.constant(0, debugLabel: "stage");

class _StagedSlide extends Slide {
  const _StagedSlide();

  @override
  String get id => "_StagedSlide";

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {
      ref.set(_stage, 0);
    });
    yield* ref.stage("two", (ref) sync* {
      ref.set(_stage, 1);
    });
    yield* ref.stage("three", (ref) sync* {
      ref.set(_stage, 2);
    });
  }

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) => Text("stage ${ref.watch(_stage)}"),
  );
}

class _FakeFullscreen extends ChangeNotifier implements FullscreenController {
  final calls = <String>[];

  @override
  bool isFullscreen = false;

  @override
  int get screenCount => 1;

  @override
  bool get onTwoScreens => false;

  @override
  Future<void> swapScreens() async => calls.add("swap");

  @override
  Future<void> enter() async {
    calls.add("enter");
    isFullscreen = true;
  }

  @override
  Future<bool> exit() async {
    calls.add("exit");
    final was = isFullscreen;
    isFullscreen = false;
    return was;
  }

  @override
  void presenterChanged(AppWindow? window) {}

  /// Leaves fullscreen the way the window's green button does, past the
  /// presentation's keys.
  void leaveFromOutside() {
    isFullscreen = false;
    notifyListeners();
  }
}

final _blank = find.byKey(const ValueKey("blank_screen"));

extension on WidgetTester {
  Future<_FakeFullscreen> pumpDeck({VoidCallback? onDismiss}) async {
    final fullscreen = _FakeFullscreen();
    await pumpWidget(
      MaterialApp(
        home: Actions(
          actions: {
            DismissIntent: CallbackAction<DismissIntent>(
              onInvoke: (intent) => onDismiss?.call(),
            ),
          },
          child: Presentation(
            slides: const [_StagedSlide()],
            fullscreen: fullscreen,
          ),
        ),
      ),
    );
    await pump();
    return fullscreen;
  }

  Future<void> pressKey(LogicalKeyboardKey key, {bool shift = false}) async {
    if (shift) await sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await sendKeyEvent(key);
    if (shift) await sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await pump(16.ms);
  }

  Color get blankColor => widget<ColoredBox>(_blank).color;
}

void main() {
  testWidgets("B and . black out the screen", (tester) async {
    await tester.pumpDeck();

    for (final key in [LogicalKeyboardKey.keyB, LogicalKeyboardKey.period]) {
      await tester.pressKey(key);
      expect(
        tester.blankColor,
        equals(Colors.black),
        reason: "$key should cover the slides with black",
      );

      await tester.pressKey(LogicalKeyboardKey.keyX);
      expect(
        _blank,
        findsNothing,
        reason: "Any key should bring the slides back",
      );
    }
  });

  testWidgets("W and , white out the screen", (tester) async {
    await tester.pumpDeck();

    for (final key in [LogicalKeyboardKey.keyW, LogicalKeyboardKey.comma]) {
      await tester.pressKey(key);
      expect(
        tester.blankColor,
        equals(Colors.white),
        reason: "$key should cover the slides with white",
      );
      await tester.pressKey(key);
      expect(
        _blank,
        findsNothing,
        reason: "Pressing the same key again should bring the slides back",
      );
    }
  });

  testWidgets("the key that ends a blackout does not navigate", (tester) async {
    await tester.pumpDeck();

    await tester.pressKey(LogicalKeyboardKey.keyB);
    await tester.pressKey(LogicalKeyboardKey.pageDown);

    expect(_blank, findsNothing, reason: "Page Down should end the blackout");
    expect(
      find.text("stage 0"),
      findsOneWidget,
      reason: "The key that ends the blackout should not also advance",
    );
  });

  testWidgets("a tap ends a blackout", (tester) async {
    await tester.pumpDeck();

    await tester.pressKey(LogicalKeyboardKey.keyB);
    await tester.tap(_blank);
    await tester.pump();

    expect(
      _blank,
      findsNothing,
      reason: "Tapping the blank screen should bring the slides back",
    );
  });

  testWidgets("clicker keys drive fullscreen", (tester) async {
    final fullscreen = await tester.pumpDeck();

    await tester.pressKey(LogicalKeyboardKey.keyF);
    await tester.pressKey(LogicalKeyboardKey.f5);
    await tester.pressKey(LogicalKeyboardKey.f5, shift: true);
    await tester.pressKey(LogicalKeyboardKey.escape);

    expect(
      fullscreen.calls,
      equals(["enter", "enter", "enter", "exit"]),
      reason: "F, F5 and Shift F5 enter and Escape leaves fullscreen",
    );
  });

  testWidgets("F leaves fullscreen when fullscreen", (tester) async {
    final fullscreen = await tester.pumpDeck();

    await tester.pressKey(LogicalKeyboardKey.keyF);
    await tester.pressKey(LogicalKeyboardKey.keyF);

    expect(fullscreen.calls, equals(["enter", "exit"]));
  });

  testWidgets("F enters again after fullscreen was left from outside", (
    tester,
  ) async {
    final fullscreen = await tester.pumpDeck();

    await tester.pressKey(LogicalKeyboardKey.keyF);
    fullscreen.leaveFromOutside();
    await tester.pressKey(LogicalKeyboardKey.keyF);

    expect(
      fullscreen.calls,
      equals(["enter", "enter"]),
      reason:
          "After the green button left fullscreen, F should enter it again "
          "rather than leave it a second time",
    );
  });

  testWidgets("X swaps the screens of the slides and presenter", (
    tester,
  ) async {
    final fullscreen = await tester.pumpDeck();

    await tester.pressKey(LogicalKeyboardKey.keyX);

    expect(fullscreen.calls, equals(["swap"]));
  });

  testWidgets("Escape leaves fullscreen before it dismisses", (tester) async {
    var dismissed = 0;
    await tester.pumpDeck(onDismiss: () => dismissed++);

    await tester.pressKey(LogicalKeyboardKey.f5);
    await tester.pressKey(LogicalKeyboardKey.escape);
    expect(
      dismissed,
      equals(0),
      reason: "Escape in fullscreen should only leave fullscreen",
    );

    await tester.pressKey(LogicalKeyboardKey.escape);
    expect(
      dismissed,
      equals(1),
      reason: "Escape in a window should dismiss the presentation",
    );
  });

  testWidgets("navigation and rewinding still work after a blackout", (
    tester,
  ) async {
    await tester.pumpDeck();

    await tester.pressKey(LogicalKeyboardKey.pageDown);
    await tester.pressKey(LogicalKeyboardKey.space);
    await tester.pressKey(LogicalKeyboardKey.keyB);
    await tester.pressKey(LogicalKeyboardKey.keyB);
    await tester.pressKey(LogicalKeyboardKey.pageUp);

    expect(
      find.text("stage 1"),
      findsOneWidget,
      reason: "Page Up after a blackout should go back exactly one stage",
    );
  });
}
