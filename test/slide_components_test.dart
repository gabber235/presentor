import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

extension on WidgetTester {
  Future<BuildContext> pumpComponent(Widget child) async {
    await pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(
          body: SizedBox(
            width: 800,
            child: Align(alignment: Alignment.topLeft, child: child),
          ),
        ),
      ),
    );
    return element(find.byWidget(child));
  }

  BoxDecoration decorationOf(Finder container) {
    return widget<Container>(container).decoration! as BoxDecoration;
  }
}

void main() {
  testWidgets("bullet uses the body token and a shape mark", (tester) async {
    final context = await tester.pumpComponent(const Bullet("Point"));
    final body = context.slide.body;
    final text = tester.widget<Text>(find.text("Point"));
    final mark = tester.widget<TileMark>(find.byType(TileMark));

    expect(
      text.style,
      equals(body),
      reason: "Bullet text should default to SlideTheme.body",
    );
    expect(
      (mark.seed, mark.size),
      equals(("Point", body.fontSize! * 0.42)),
      reason: "The shape should be picked from the text and follow its size",
    );
  });

  testWidgets("dot bullet is muted and centered on the first line", (
    tester,
  ) async {
    final context = await tester.pumpComponent(
      Bullet("woord " * 60, leading: const BulletMarker.dot()),
    );
    final body = context.slide.body;
    final dot = find.descendant(
      of: find.byType(Bullet),
      matching: find.byType(Container),
    );
    final dotBox = find.descendant(
      of: dot,
      matching: find.byType(DecoratedBox),
    );
    final firstLine =
        tester.getTopLeft(find.byType(Text)).dy +
        body.fontSize! * body.height! / 2;

    expect(
      tester.decorationOf(dot).color,
      equals(context.slide.muted),
      reason: "The dot should default to the muted token",
    );
    expect(
      tester.getSize(dotBox),
      equals(const Size(10, 10)),
      reason: "The default dot is 10 units wide",
    );
    expect(
      tester.getCenter(dotBox).dy,
      moreOrLessEquals(firstLine, epsilon: 0.5),
      reason: "The dot should sit in the middle of the first line",
    );
  });

  testWidgets("bullet can lead with an icon", (tester) async {
    await tester.pumpComponent(
      const Bullet(
        "Done",
        leading: BulletMarker.icon(Icons.check_circle, size: 20),
        color: Colors.green,
      ),
    );
    final icon = tester.widget<Icon>(find.byIcon(Icons.check_circle));

    expect(
      (icon.size, icon.color),
      equals((20.0, Colors.green)),
      reason: "An icon marker should use its size and the bullet color",
    );
  });

  testWidgets("long bullet text wraps instead of overflowing", (tester) async {
    await tester.pumpComponent(Bullet("woord " * 60));

    expect(
      tester.takeException(),
      isNull,
      reason: "The text should wrap within the available width",
    );
    expect(
      tester.getSize(find.byType(Bullet)).width,
      equals(800),
      reason: "A bullet should take the width it is given",
    );
  });

  testWidgets("card uses the card tokens", (tester) async {
    final context = await tester.pumpComponent(
      const SlideCard(width: 300, height: 200, child: Text("Card")),
    );
    final container = find.descendant(
      of: find.byType(SlideCard),
      matching: find.byType(Container),
    );

    expect(
      tester.decorationOf(container),
      equals(context.slide.card),
      reason: "SlideCard should be decorated with SlideTheme.card",
    );
    expect(
      tester.getTopLeft(find.text("Card")) -
          tester.getTopLeft(find.byType(SlideCard)),
      equals(
        context.slide.cardPadding
            .add(context.slide.card.border?.dimensions ?? EdgeInsets.zero)
            .resolve(TextDirection.ltr)
            .topLeft,
      ),
      reason: "Card content should be inset by the padding and the border",
    );
    expect(
      tester.getSize(find.byType(SlideCard)),
      equals(const Size(300, 200)),
      reason: "An explicit card size should be respected",
    );
  });

  testWidgets("icon badge draws a circle twice the icon size", (tester) async {
    final context = await tester.pumpComponent(
      const IconBadge(Icons.wifi, size: 30),
    );
    final circle = find.descendant(
      of: find.byType(IconBadge),
      matching: find.byType(Container),
    );

    expect(
      tester.getSize(circle),
      equals(const Size(60, 60)),
      reason: "The circle should be twice the icon size",
    );
    expect(
      tester.decorationOf(circle).color,
      equals(context.slide.tintOf(context.slide.accent)),
      reason: "Without an accent the badge is a tint of the theme accent",
    );
  });

  testWidgets("a chip writes in a readable shade of its color", (tester) async {
    final context = await tester.pumpComponent(
      const SlideChip("10 min", color: SlidePalette.sun),
    );
    final tokens = context.slide;
    final text = tester.widget<Text>(find.text("10 min"));
    final fill = tokens.tintOf(SlidePalette.sun);

    expect(
      text.style!.color,
      equals(tokens.readable(SlidePalette.sun, on: fill)),
      reason: "Chip text should be a shade of its color that reads on it",
    );
  });

  testWidgets("a step badge labels its color with white or ink", (
    tester,
  ) async {
    await tester.pumpComponent(
      const Row(
        children: [
          StepBadge("1", color: SlidePalette.blue),
          StepBadge("2", color: SlidePalette.sun),
        ],
      ),
    );
    final colors = [
      tester.widget<Text>(find.text("1")).style!.color,
      tester.widget<Text>(find.text("2")).style!.color,
    ];

    expect(
      colors,
      equals([Colors.white, SlidePalette.light.ink]),
      reason: "Dark fills take white text and light fills take ink",
    );
  });
}
