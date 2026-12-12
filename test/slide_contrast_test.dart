import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// Large text, such as headings and labels on step badges, may use the
/// lower WCAG AA ratio for large text.
const _largeText = 3.0;

void main() {
  for (final MapEntry(key: preset, value: colors)
      in SlideColors.presets.entries) {
    for (final brightness in Brightness.values) {
      _checkContrast(preset, colors, brightness);
    }
  }
}

void _checkContrast(String preset, SlideColors colors, Brightness brightness) {
  final palette = colors.of(brightness);
  final theme = buildTheme(brightness, colors: colors);
  final tokens = theme.extension<SlideTheme>()!;
  final name = "$preset ${brightness.name}";

  test("$name text reads on the paper and on cards", () {
    for (final background in [palette.paper, palette.raised]) {
      for (final text in [palette.ink, palette.muted, ...palette.accents]) {
        expect(
          contrastRatio(text, background),
          greaterThanOrEqualTo(SlidePalette.minTextContrast),
          reason: "$text should read on $background",
        );
      }
    }
  });

  test("$name tinted chips and badges keep their text readable", () {
    for (final color in [...palette.shapes, ...palette.accents]) {
      final fill = tokens.tintOf(color);
      expect(
        contrastRatio(tokens.readable(color, on: fill), fill),
        greaterThanOrEqualTo(SlidePalette.minTextContrast),
        reason: "Text in $color should read on its own tint",
      );
      expect(
        contrastRatio(tokens.textOn(color), color),
        greaterThanOrEqualTo(_largeText),
        reason: "A label on solid $color should stand out",
      );
    }
  });

  test("$name title slide panel keeps white text readable", () {
    expect(
      contrastRatio(Colors.white, palette.shapes.first),
      greaterThanOrEqualTo(SlidePalette.minTextContrast),
      reason: "The subtitle and authors are white on the panel",
    );
  });

  test("$name containers are cards, not grey fills", () {
    final scheme = theme.colorScheme;
    expect(
      {
        scheme.surfaceContainerLowest,
        scheme.surfaceContainerLow,
        scheme.surfaceContainer,
        scheme.surfaceContainerHigh,
        scheme.surfaceContainerHighest,
      },
      equals({palette.raised}),
      reason: "Every container role should be the raised card color",
    );
  });
}
