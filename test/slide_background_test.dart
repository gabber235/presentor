import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/style.dart";

void main() {
  test("a deck without a background keeps the plain themes", () {
    final deck = Deck(title: "Plain", slides: const []);
    expect(
      deck.effectiveTheme.extension<SlideBackground>(),
      isNull,
      reason: "decks without a background must keep painting paper",
    );
  });

  test("a deck adds its background to both themes, given or built", () {
    final given = buildTheme(Brightness.light);
    final deck = Deck(
      title: "Sky",
      theme: given,
      background: SlideBackground.sky,
      slides: const [],
    );
    for (final brightness in Brightness.values) {
      expect(
        deck.themeFor(brightness).extension<SlideBackground>(),
        SlideBackground.sky,
        reason: "the $brightness theme should carry the background",
      );
    }
    expect(
      deck.effectiveTheme.extension<SlideTheme>(),
      given.extension<SlideTheme>(),
      reason: "adding the background keeps the other extensions",
    );
  });

  testWidgets("a page paints the background behind the slide", (tester) async {
    final deck = Deck(
      title: "Sky",
      background: SlideBackground.sky,
      slides: [
        ContentSlide(
          id: "ContentSlide",
          title: "Sky",
          body: const Text("Body"),
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: deck.effectiveTheme,
        home: Builder(builder: (context) => deck.buildSlide(context, 0)),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byType(SkyBackground),
      findsOneWidget,
      reason: "the sky should be drawn under the page",
    );
  });
}
