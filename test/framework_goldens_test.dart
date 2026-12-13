import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/style.dart";
import "package:presentor_test/presentor_test.dart";

/// The templates the style basics goldens leave out, each with a little
/// content of its own.
List<Slide> _templates() => [
  BigTextSlide(id: "BigTextSlide", text: "Tiles make the planet"),
  BulletPointSlide(
    id: "BulletPointSlide",
    title: "Why tiles",
    bullets: ["Square edges line up", "Gaps show the sea", "Easy to animate"],
  ),
  CodeSlide(
    id: "CodeSlide",
    title: "One tile",
    language: CodeLanguage.dart,
    code: "final tile = Tile(\n  size: 34,\n  gap: 6,\n);",
  ),
  ComparisonSlide(
    id: "ComparisonSlide",
    title: "Square or circle",
    left: "Square",
    right: "Circle",
    rows: [("Packs tightly", "Yes", "No"), ("Turns smoothly", "No", "Yes")],
  ),
  ImageSlide(
    id: "ImageSlide",
    title: "The icon",
    caption: "Presentor",
    image: MemoryImage(File("assets/brand/icon-1024.png").readAsBytesSync()),
  ),
  PromptSlide(
    id: "PromptSlide",
    prompt: "Build a planet",
    items: ["Pick a radius", "Lay the tiles", "Let it turn"],
    marks: PromptItems.steps,
  ),
  CardGridSlide(
    id: "CardGridSlide",
    title: "Four kinds",
    items: ["Square", "Circle", "Arch", "Wave"],
  ),
  QuoteSlide(
    id: "QuoteSlide",
    quote: "Every planet starts with one tile.",
    attribution: "The tile guide",
  ),
  TwoColumnSlide(
    id: "TwoColumnSlide",
    title: "Sea and land",
    left: const _Word("Sea"),
    right: const _Word("Land"),
  ),
];

/// One word as a slide heading inside a card.
class _Word extends StatelessWidget {
  const _Word(this.word);

  final String word;

  @override
  Widget build(BuildContext context) =>
      SlideCard(width: 480, child: SlideHeading(word));
}

/// A tile planet rising from the lower right under a field of tile stars,
/// on the sky background, at a fixed moment.
class IngredientsSlide extends Slide {
  @override
  String get id => "IngredientsSlide";

  @override
  bool get hasFooter => false;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      const SkyBackground(),
      CustomPaint(painter: _IngredientsPainter(SkyLook.of(context))),
    ],
  );

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {}
}

/// Paints [IngredientsSlide]'s planet and stars in the colours of [look].
class _IngredientsPainter extends CustomPainter {
  const _IngredientsPainter(this.look);

  final SkyLook look;

  static const _planet = TilePlanet(center: Offset(1500, 1250), radius: 560);

  static final _stars = TileStars.scatter(
    center: _planet.center,
    area: const Rect.fromLTWH(0, 0, 1920, 1080),
    avoid: (point) => (point - _planet.center).distance < _planet.radius + 60,
  );

  @override
  void paint(Canvas canvas, Size size) {
    _stars.draw(canvas, look, time: 12);
    _planet.draw(canvas, look, time: 12, visible: Offset.zero & size);
  }

  @override
  bool shouldRepaint(_IngredientsPainter oldDelegate) =>
      oldDelegate.look != look;
}

void main() {
  setUpAll(loadAppFonts);

  Deck(
    title: "Templates",
    slides: _templates(),
  ).testGoldens(directory: "goldens/templates");

  Deck(
    title: "Style ingredients",
    slides: [IngredientsSlide()],
  ).testGoldens(directory: "goldens/style_ingredients");
}
