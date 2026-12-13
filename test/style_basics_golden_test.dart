import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";

/// A starter deck made of templates only, with no styling of its own.
List<Slide> _starter() => [
  const SplashScreenSlide(
    id: "SplashScreenSlide",
    title: "Tiles",
    subtitle: "A starter deck",
  ),
  SectionSlide(id: "SectionSlide", title: "Why tiles", kicker: "Part one"),
  ContentSlide(id: "kinds", title: "Three kinds", body: const _Cards()),
  ContentSlide(
    id: "packets",
    title: "Packets per second",
    body: const _Figure(),
  ),
  ClosingSlide(id: "ClosingSlide", title: "Thank you", subtitle: "Questions?"),
];

/// Three cards in a row, each with a tile mark and a word.
class _Cards extends StatelessWidget {
  const _Cards();

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: tokens.spacing.lg,
      children: [
        for (final word in ["Square", "Circle", "Arch"])
          SlideCard(width: 360, child: SlideHeading(word)),
      ],
    );
  }
}

/// One large figure in the numbers style.
class _Figure extends StatelessWidget {
  const _Figure();

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    return Text(
      "12 480",
      style: tokens.numbers.copyWith(fontSize: 160, color: tokens.accent),
    );
  }
}

void main() {
  setUpAll(loadAppFonts);

  Deck(
    title: "Style basics",
    slides: _starter(),
  ).testGoldens(directory: "goldens/style_basics");

  Deck(
    title: "Style basics sky background",
    background: SlideBackground.sky,
    slides: [
      ContentSlide(
        id: "ContentSlide",
        title: "Three kinds",
        body: const _Cards(),
      ),
      ClosingSlide(
        id: "ClosingSlide",
        title: "Thank you",
        subtitle: "Questions?",
      ),
    ],
  ).testGoldens(directory: "goldens/style_basics/sky_background");

  Deck(
    title: "Style basics without credit",
    credit: false,
    slides: [
      ClosingSlide(
        id: "ClosingSlide",
        title: "Thank you",
        subtitle: "Questions?",
      ),
    ],
  ).testGoldens(directory: "goldens/style_basics/no_credit");

  for (final MapEntry(key: preset, value: colors)
      in SlideColors.presets.entries) {
    if (colors == SlideColors.sky) continue;
    Deck(
      title: "Style basics $preset",
      colors: colors,
      slides: [
        ContentSlide(
          id: "ContentSlide",
          title: "Three kinds",
          body: const _Cards(),
        ),
      ],
    ).testGoldens(directory: "goldens/style_basics/$preset");
  }

  Deck(
    title: "Style basics custom",
    colors: SlideColors.custom(
      from: SlideColors.graphite,
      light: const CustomPalette(
        shapes: [
          Color(0xFF0B5FFF),
          Color(0xFFFFB020),
          Color(0xFF12B886),
          Color(0xFF7C4DFF),
          Color(0xFFFF6B3D),
        ],
        ink: Color(0xFF101828),
      ),
    ),
    slides: [
      const SplashScreenSlide(
        id: "SplashScreenSlide",
        title: "Tiles",
        subtitle: "A starter deck",
      ),
      ContentSlide(
        id: "ContentSlide",
        title: "Packets per second",
        body: const _Figure(),
      ),
    ],
  ).testGoldens(directory: "goldens/style_basics/custom");
}
