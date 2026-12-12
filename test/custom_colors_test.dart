import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

const _shapes = [
  Color(0xFF0B5FFF),
  Color(0xFFFFB020),
  Color(0xFF12B886),
  Color(0xFF7C4DFF),
  Color(0xFFFF6B3D),
];

void main() {
  group("SlideColors.custom", () {
    test("changes only what it is given", () {
      final colors = SlideColors.custom(
        from: SlideColors.ocean,
        light: const CustomPalette(ink: Color(0xFF101828)),
      );
      expect(
        colors.light.ink,
        const Color(0xFF101828),
        reason: "the given ink is used",
      );
      expect(
        colors.light.paper,
        SlideColors.ocean.light.paper,
        reason: "the paper stays the preset's",
      );
      expect(
        colors.light.shapes,
        SlideColors.ocean.light.shapes,
        reason: "without shapes the preset's stay",
      );
      expect(
        colors.dark.ink,
        SlideColors.ocean.dark.ink,
        reason: "a light ink says nothing about dark slides",
      );
    });

    test("derives dark shapes from light ones", () {
      final colors = SlideColors.custom(
        light: const CustomPalette(shapes: _shapes),
      );
      expect(
        colors.dark.shapes.first,
        _shapes.first,
        reason: "the title panel keeps its colour, as in the presets",
      );
      for (final (index, shape) in colors.dark.shapes.indexed.skip(1)) {
        expect(
          shape.computeLuminance(),
          greaterThan(_shapes[index].computeLuminance()),
          reason: "shape ${index + 1} is lighter on dark slides",
        );
      }
      expect(
        SlideColors.custom(
          light: const CustomPalette(shapes: _shapes),
          dark: const CustomPalette(shapes: [Colors.red, Colors.green]),
        ).dark.shapes,
        [Colors.red, Colors.green],
        reason: "dark shapes that are given win",
      );
    });

    test("makes accents of the shapes that read on paper and cards", () {
      final colors = SlideColors.custom(
        light: const CustomPalette(
          shapes: [Color(0xFFFFE066), Color(0xFF0B5FFF)],
        ),
      );
      for (final palette in [colors.light, colors.dark]) {
        expect(
          palette.accents,
          hasLength(4),
          reason: "the theme reads up to four accents",
        );
        for (final accent in palette.accents) {
          for (final surface in [palette.paper, palette.raised]) {
            expect(
              contrastRatio(accent, surface),
              greaterThanOrEqualTo(SlidePalette.minTextContrast),
              reason: "accent $accent reads on $surface",
            );
          }
        }
      }
      expect(
        colors.light.accents[1],
        const Color(0xFF0B5FFF),
        reason: "a shape that already reads is used as it is",
      );
    });

    test("shades muted text from a new ink", () {
      final colors = SlideColors.custom(
        light: const CustomPalette(ink: Color(0xFF3B0A45)),
      );
      final muted = colors.light.muted;
      expect(
        contrastRatio(muted, colors.light.raised),
        greaterThanOrEqualTo(SlidePalette.minTextContrast),
        reason: "muted text still reads",
      );
      expect(
        muted.r,
        greaterThan(muted.g),
        reason: "muted text takes the hue of the ink",
      );
    });
  });

  test("readableShade moves toward the ink only as far as needed", () {
    const white = Color(0xFFFFFFFF);
    const ink = Color(0xFF000000);
    expect(
      readableShade(const Color(0xFF0B5FFF), on: [white], toward: ink),
      const Color(0xFF0B5FFF),
      reason: "a colour that reads is kept",
    );
    final shade = readableShade(
      const Color(0xFFFFE066),
      on: [white],
      toward: ink,
    );
    expect(
      contrastRatio(shade, white),
      greaterThanOrEqualTo(SlidePalette.minTextContrast),
      reason: "a pale yellow is darkened until it reads",
    );
  });
}
