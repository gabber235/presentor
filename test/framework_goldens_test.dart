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
  StepsSlide(
    id: "StepsSlide",
    title: "Build a planet",
    steps: ["Pick a radius", "Lay the tiles", "Let it turn"],
  ),
  MilestonesSlide(
    id: "MilestonesSlide",
    title: "How the planet grew",
    milestones: [
      ("2019", "The first tile"),
      ("2022", "A whole coast"),
      ("2026", "Every sea"),
    ],
  ),
  ChartSlide.bars(
    id: "ChartSlideBars",
    title: "Tiles per planet",
    values: {"Sea": 620, "Land": 310, "Ice": 94},
    highlight: "Sea",
  ),
  ChartSlide.lines(
    id: "ChartSlideLines",
    title: "Planets made per year",
    labels: ["2023", "2024", "2025", "2026"],
    series: {
      "Sea": [2, 5, 9, 14],
      "Land": [1, 2, 6, 8],
    },
  ),
  BigNumberSlide(
    id: "BigNumberSlide",
    number: "1,024",
    caption: "tiles in one planet",
  ),
  PhotoSlide(
    id: "PhotoSlide",
    title: "The icon",
    image: MemoryImage(File("assets/brand/icon-1024.png").readAsBytesSync()),
  ),
  BeforeAfterSlide(
    id: "BeforeAfterSlide",
    title: "Drawing a coast",
    before: "Forty minutes by hand",
    after: "Four seconds with tiles",
  ),
];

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
  Iterable<Script> script(AnimationRef ref) sync* {}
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
