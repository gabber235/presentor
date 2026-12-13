import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

class _MemoryForTest extends ThemeModeMemory {
  _MemoryForTest([this.saved]);

  ThemeMode? saved;

  @override
  ThemeMode? read() => saved;

  @override
  void write(ThemeMode mode) => saved = mode;
}

class _Slide extends Slide {
  const _Slide();

  @override
  String get id => "_Slide";

  @override
  Widget build(BuildContext context) =>
      Text("slide", style: context.slide.body);

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {});
  }
}

extension on WidgetTester {
  /// The brightness the slide is drawn in.
  Brightness get slideBrightness =>
      Theme.of(element(find.text("slide"))).brightness;
}

void main() {
  test("the mode cycles from light to dark to system", () {
    expect(
      [ThemeMode.light.next, ThemeMode.dark.next, ThemeMode.system.next],
      equals([ThemeMode.dark, ThemeMode.system, ThemeMode.light]),
      reason: "One key should reach every mode",
    );
  });

  test("the setting starts from memory and remembers changes", () {
    final memory = _MemoryForTest(ThemeMode.dark);
    final setting = ThemeModeSetting(memory: memory)..cycle();
    addTearDown(setting.dispose);

    expect(
      (setting.value, memory.saved),
      equals((ThemeMode.system, ThemeMode.system)),
      reason: "The picked mode should be kept for the next run",
    );
  });

  test("the setting follows the system when nothing is remembered", () {
    final setting = ThemeModeSetting(memory: ThemeModeMemory.none);
    addTearDown(setting.dispose);

    expect(setting.value, equals(ThemeMode.system));
  });

  testWidgets("M switches a deck between light, dark and system", (
    tester,
  ) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final memory = _MemoryForTest(ThemeMode.light);
    await tester.pumpWidget(
      DeckApp(
        deck: const Deck(title: "Talk", slides: [_Slide()]),
        themeMemory: memory,
      ),
    );
    await tester.pump();

    final seen = [tester.slideBrightness];
    for (var press = 0; press < 3; press++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
      // The theme starts animating in the next frame and is done within a
      // second.
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      seen.add(tester.slideBrightness);
    }

    expect(
      seen,
      equals([
        Brightness.light,
        Brightness.dark,
        Brightness.dark, // system, which is dark here
        Brightness.light,
      ]),
      reason: "Each press should move to the next mode",
    );
    expect(
      memory.saved,
      equals(ThemeMode.light),
      reason: "The last pick should be remembered",
    );
  });

  testWidgets("the dock offers the mode only when the app has a setting", (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Presentation(slides: [_Slide()])),
    );

    expect(
      find.tooltip("Light slides, switch to dark (M)"),
      findsNothing,
      reason: "Without a ThemeModeScope there is nothing to switch",
    );

    await tester.pumpWidget(
      DeckApp(
        deck: const Deck(title: "Talk", slides: [_Slide()]),
        themeMemory: _MemoryForTest(ThemeMode.light),
      ),
    );
    await tester.pump();

    expect(
      find.tooltip("Light slides, switch to dark (M)"),
      findsOneWidget,
      reason: "The dock should show and name the current mode",
    );
  });

  testWidgets("a slide can be drawn in either brightness", (tester) async {
    const deck = Deck(title: "Talk", slides: [_Slide()]);
    for (final brightness in Brightness.values) {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) =>
                deck.buildSlide(context, 0, brightness: brightness),
          ),
        ),
      );
      await tester.pump();

      expect(
        tester.slideBrightness,
        equals(brightness),
        reason: "Handouts and goldens pick the brightness they draw",
      );
    }
  });
}
