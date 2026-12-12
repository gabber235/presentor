import "dart:math" as math;

import "package:material_ui/material_ui.dart";

/// The colors of the Presentor slide look in one brightness.
///
/// [buildTheme] turns a palette into a [ThemeData] whose [ColorScheme] and
/// [SlideTheme] tokens use these colors, so slides read them through the
/// theme instead of from here. A deck picks its palettes as a pair, one per
/// brightness, from the presets of [SlideColors].
@immutable
class SlidePalette {
  /// Creates a palette; most decks use [light] or [dark].
  ///
  /// [shapes] needs at least two colors and [accents] at least three, since
  /// the theme maps the second and third to its secondary roles.
  const SlidePalette({
    required this.brightness,
    required this.paper,
    required this.raised,
    required this.ink,
    required this.muted,
    required this.shapes,
    required this.accents,
    this.onSecondaryShape,
  });

  /// Light slides: white cards on a cool off white.
  static const light = SlidePalette(
    brightness: Brightness.light,
    paper: Color(0xFFF6F7FB),
    raised: Color(0xFFFFFFFF),
    ink: Color(0xFF171C33),
    muted: Color(0xFF5D6584),
    shapes: [blue, sun, mint, grape, tangerine],
    accents: [blue, Color(0xFFA35F00), Color(0xFF0A7A58), Color(0xFF7C4DEB)],
    onSecondaryShape: Color(0xFF6B4A00),
  );

  /// Dark slides: raised navy cards on deep navy.
  static const dark = SlidePalette(
    brightness: Brightness.dark,
    paper: Color(0xFF11152B),
    raised: Color(0xFF1B2142),
    ink: Color(0xFFEEF0FB),
    muted: Color(0xFFA2A8C8),
    shapes: [
      blue,
      Color(0xFFFFC94D),
      Color(0xFF34D6A3),
      Color(0xFFA88BFF),
      Color(0xFFFF9A6B),
    ],
    accents: [
      Color(0xFF8197FF),
      Color(0xFFFFC94D),
      Color(0xFF34D6A3),
      Color(0xFFB79CFF),
    ],
    onSecondaryShape: Color(0xFF1A1630),
  );

  /// The palette for [brightness].
  static SlidePalette of(Brightness brightness) => switch (brightness) {
    Brightness.light => light,
    Brightness.dark => dark,
  };

  /// The lead color of the look, also the panel of the title slide.
  static const blue = Color(0xFF3A5BFF);

  /// A warm yellow of the shape colors.
  static const sun = Color(0xFFFFB627);

  /// A green of the shape colors.
  static const mint = Color(0xFF12B886);

  /// A purple of the shape colors.
  static const grape = Color(0xFF8B5CF6);

  /// An orange of the shape colors.
  static const tangerine = Color(0xFFFF7A45);

  /// Whether this palette is for light or dark slides.
  final Brightness brightness;

  /// The background of a slide.
  final Color paper;

  /// The fill of cards, which stay neutral so colored content on them
  /// never sits on another color.
  final Color raised;

  /// Text and lines.
  final Color ink;

  /// Secondary text such as captions.
  final Color muted;

  /// The playful colors of tiles, shape marks and bullets, at least one.
  /// They are made to fill shapes, not to color text.
  final List<Color> shapes;

  /// Colors for text, icons and categories, readable on [paper] and
  /// [raised], at least one. The first one is the accent of the look.
  final List<Color> accents;

  /// Text on a fill of the second shape color, the role Material calls
  /// `onSecondaryContainer`. A deep shade of that color in light palettes
  /// and a shade of [paper] in dark ones when `null`.
  final Color? onSecondaryShape;

  /// Whether this palette is for dark slides.
  bool get isDark => brightness == Brightness.dark;

  /// [color] laid over [paper] at [opacity], as a solid color.
  Color tint(Color color, double opacity) =>
      Color.alphaBlend(color.withValues(alpha: opacity), paper);

  /// The lowest contrast ratio text may have, from WCAG AA for body text.
  static const minTextContrast = 4.5;
}

/// The colors of a deck: a [SlidePalette] for light slides and one for
/// dark slides, so switching the mode keeps the look.
///
/// Pick a preset and pass it to [buildTheme], or to `Deck(colors: ...)`
/// which builds both themes from it:
///
/// ```dart
/// Deck(title: "Oceans", colors: SlideColors.ocean, slides: [...]);
/// ```
///
/// Every preset keeps text readable on its paper and cards, and white text
/// readable on its first shape color, the panel of the title slide.
@immutable
class SlideColors {
  /// Pairs [light] with [dark].
  const SlideColors({required this.light, required this.dark});

  /// Colors of your own, such as a brand's, on top of the preset [from].
  ///
  /// [light] changes the light palette. [dark] changes the dark one; when it
  /// gives no [CustomPalette.shapes], the dark slides take the light shapes,
  /// the first as it is (the panel of the title slide) and the others a
  /// little lighter, as the presets do. Paper, cards, ink and muted text that
  /// neither gives stay those of [from], so pick the preset whose dark look
  /// suits the colors best (`graphite` is the most neutral).
  ///
  /// The accents, the colors of text and icons, follow the first four
  /// shapes, shaded toward the ink until they read on the paper and the
  /// cards (see [readableShade]).
  ///
  /// ```dart
  /// final brand = SlideColors.custom(
  ///   from: SlideColors.graphite,
  ///   light: const CustomPalette(
  ///     shapes: [Color(0xFF0B5FFF), Color(0xFFFFB020), Color(0xFF12B886)],
  ///     ink: Color(0xFF101828),
  ///   ),
  /// );
  /// ```
  factory SlideColors.custom({
    SlideColors from = SlideColors.sky,
    CustomPalette light = const CustomPalette(),
    CustomPalette dark = const CustomPalette(),
  }) {
    final lightShapes = light.shapes;
    final darkShapes =
        dark.shapes ??
        (lightShapes == null
            ? null
            : [
                lightShapes.first,
                for (final shape in lightShapes.skip(1))
                  Color.lerp(shape, const Color(0xFFFFFFFF), 0.2)!,
              ]);
    return SlideColors(
      light: light.applyTo(from.light),
      dark: dark.withShapes(darkShapes).applyTo(from.dark),
    );
  }

  /// The default colors: blue, sun, mint, grape and tangerine shapes on a
  /// cool off white or deep navy. The sky ingredients of
  /// `package:presentor/style.dart` were drawn in these colors.
  static const sky = SlideColors(
    light: SlidePalette.light,
    dark: SlidePalette.dark,
  );

  /// Calm sea colors: teal, coral, sky blue, sand and indigo shapes on a
  /// misty white or deep blue green.
  static const ocean = SlideColors(
    light: SlidePalette(
      brightness: Brightness.light,
      paper: Color(0xFFF2F7F8),
      raised: Color(0xFFFFFFFF),
      ink: Color(0xFF0F2530),
      muted: Color(0xFF4C636D),
      shapes: [
        Color(0xFF0B7480),
        Color(0xFFFF8A5B),
        Color(0xFF3FA7D6),
        Color(0xFFF2C14E),
        Color(0xFF4B5FB8),
      ],
      accents: [
        Color(0xFF0B7480),
        Color(0xFFB04A1C),
        Color(0xFF1C6A9E),
        Color(0xFF5546B0),
      ],
    ),
    dark: SlidePalette(
      brightness: Brightness.dark,
      paper: Color(0xFF0B1A21),
      raised: Color(0xFF132832),
      ink: Color(0xFFE8F3F5),
      muted: Color(0xFF9DB5BD),
      shapes: [
        Color(0xFF0B7480),
        Color(0xFFFFA37F),
        Color(0xFF6CC3EA),
        Color(0xFFF7D070),
        Color(0xFF8C9DF0),
      ],
      accents: [
        Color(0xFF4FC3CE),
        Color(0xFFFFA37F),
        Color(0xFF6CC3EA),
        Color(0xFFB9A8FF),
      ],
    ),
  );

  /// Warm colors: rust, amber, teal, raspberry and olive shapes on a warm
  /// cream or dark cocoa.
  static const ember = SlideColors(
    light: SlidePalette(
      brightness: Brightness.light,
      paper: Color(0xFFFBF6F1),
      raised: Color(0xFFFFFFFF),
      ink: Color(0xFF2A1A14),
      muted: Color(0xFF6B574D),
      shapes: [
        Color(0xFFC2410C),
        Color(0xFFF59E0B),
        Color(0xFF0F766E),
        Color(0xFFBE185D),
        Color(0xFF65A30D),
      ],
      accents: [
        Color(0xFFC2410C),
        Color(0xFF975A00),
        Color(0xFF0F766E),
        Color(0xFFA3175A),
      ],
    ),
    dark: SlidePalette(
      brightness: Brightness.dark,
      paper: Color(0xFF1C1210),
      raised: Color(0xFF2A1C18),
      ink: Color(0xFFF7EDE6),
      muted: Color(0xFFC2ADA2),
      shapes: [
        Color(0xFFC2410C),
        Color(0xFFFBBF24),
        Color(0xFF2DD4BF),
        Color(0xFFF472B6),
        Color(0xFFA3E635),
      ],
      accents: [
        Color(0xFFFB8A5C),
        Color(0xFFFBBF24),
        Color(0xFF2DD4BF),
        Color(0xFFF9A8D4),
      ],
    ),
  );

  /// Quiet colors for a sober talk: slate shapes with one blue on a near
  /// white or charcoal.
  static const graphite = SlideColors(
    light: SlidePalette(
      brightness: Brightness.light,
      paper: Color(0xFFF5F5F4),
      raised: Color(0xFFFFFFFF),
      ink: Color(0xFF1C1C1E),
      muted: Color(0xFF5B5F66),
      shapes: [
        Color(0xFF334155),
        Color(0xFF2563EB),
        Color(0xFF94A3B8),
        Color(0xFF64748B),
        Color(0xFFCBD5E1),
      ],
      accents: [
        Color(0xFF2563EB),
        Color(0xFF475569),
        Color(0xFF0F766E),
        Color(0xFFB45309),
      ],
    ),
    dark: SlidePalette(
      brightness: Brightness.dark,
      paper: Color(0xFF141416),
      raised: Color(0xFF1F2023),
      ink: Color(0xFFEDEDEF),
      muted: Color(0xFFA1A1AA),
      shapes: [
        Color(0xFF334155),
        Color(0xFF60A5FA),
        Color(0xFF94A3B8),
        Color(0xFF64748B),
        Color(0xFFCBD5E1),
      ],
      accents: [
        Color(0xFF7AA7FF),
        Color(0xFFCBD5E1),
        Color(0xFF5EEAD4),
        Color(0xFFFCD34D),
      ],
    ),
  );

  /// Every preset, for pickers and for tests that check them all.
  static const presets = {
    "sky": sky,
    "ocean": ocean,
    "ember": ember,
    "graphite": graphite,
  };

  /// The palette for light slides.
  final SlidePalette light;

  /// The palette for dark slides.
  final SlidePalette dark;

  /// [light] or [dark], by [brightness].
  SlidePalette of(Brightness brightness) => switch (brightness) {
    Brightness.light => light,
    Brightness.dark => dark,
  };
}

/// The colors of one brightness that [SlideColors.custom] changes; those
/// left `null` come from the preset it starts from.
@immutable
class CustomPalette {
  /// Changes the colors given and keeps the rest.
  const CustomPalette({
    this.shapes,
    this.paper,
    this.raised,
    this.ink,
    this.muted,
  });

  /// The colors of tiles, shape marks and bullets, two or more; the first
  /// is the panel of the title slide and carries white text.
  final List<Color>? shapes;

  /// The background of a slide.
  final Color? paper;

  /// The fill of cards.
  final Color? raised;

  /// Text and lines.
  final Color? ink;

  /// Secondary text; when `null` it is shaded from [ink], or from the
  /// preset's, until it reads on the paper and the cards.
  final Color? muted;

  /// This change with [shapes] when it gives none of its own.
  CustomPalette withShapes(List<Color>? shapes) => CustomPalette(
    shapes: this.shapes ?? shapes,
    paper: paper,
    raised: raised,
    ink: ink,
    muted: muted,
  );

  /// [base] with these colors, and the accents and muted text derived to
  /// match them.
  SlidePalette applyTo(SlidePalette base) {
    final paper = this.paper ?? base.paper;
    final raised = this.raised ?? base.raised;
    final ink = this.ink ?? base.ink;
    final surfaces = [paper, raised];
    final shapes = this.shapes ?? base.shapes;
    return SlidePalette(
      brightness: base.brightness,
      paper: paper,
      raised: raised,
      ink: ink,
      muted:
          muted ??
          readableShade(
            this.ink == null ? base.muted : Color.lerp(ink, raised, 0.4)!,
            on: surfaces,
            toward: ink,
          ),
      shapes: shapes,
      accents: [
        for (final accent
            in this.shapes == null
                ? base.accents
                : [
                    for (var index = 0; index < 4; index++)
                      shapes[index % shapes.length],
                  ])
          readableShade(accent, on: surfaces, toward: ink),
      ],
      onSecondaryShape: this.shapes == null ? base.onSecondaryShape : null,
    );
  }
}

/// [color] moved toward [toward] in tenths until text in it reads on each
/// of [on] with at least [SlidePalette.minTextContrast]; [toward] itself
/// when no shade in between does.
Color readableShade(
  Color color, {
  required Iterable<Color> on,
  required Color toward,
}) {
  var shade = color;
  for (var step = 1; step <= 10; step++) {
    if (on.every(
      (surface) =>
          contrastRatio(shade, surface) >= SlidePalette.minTextContrast,
    )) {
      break;
    }
    shade = Color.lerp(color, toward, step / 10)!;
  }
  return shade;
}

/// The WCAG contrast ratio between [a] and [b], from 1 (none) to 21.
double contrastRatio(Color a, Color b) {
  final lighter = math.max(a.computeLuminance(), b.computeLuminance());
  final darker = math.min(a.computeLuminance(), b.computeLuminance());
  return (lighter + 0.05) / (darker + 0.05);
}
