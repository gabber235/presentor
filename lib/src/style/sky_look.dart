import "package:flutter/foundation.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// The colours of a sky world: the sky's gradient, the five accents tiles
/// and shapes are painted in, and the ink for lines and outlines.
///
/// [SkyLook.of] takes them from the slide theme, so a deck that changes
/// its theme or switches to dark mode changes its sky with it.
@immutable
class SkyLook {
  /// A look with exactly these colours.
  const SkyLook({
    required this.skyTop,
    required this.skyBottom,
    required this.shapes,
    required this.ink,
    required this.dark,
  });

  /// The look of the slide theme around [context]: a sky that fades from a
  /// tint of the first accent (or a deep shade in dark mode) at the top to
  /// the page's surface at the bottom.
  ///
  /// [tint] is how far the light sky's top leans to the first accent, and
  /// [depth] how far the dark sky's top leans to black.
  factory SkyLook.of(
    BuildContext context, {
    double tint = 0.14,
    double depth = 0.45,
  }) {
    final slide = context.slide;
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final paper = theme.colorScheme.surface;
    return SkyLook(
      skyTop: dark
          ? Color.lerp(paper, Colors.black, depth)!
          : Color.lerp(paper, slide.shape(0), tint)!,
      skyBottom: paper,
      shapes: [for (var i = 0; i < 5; i++) slide.shape(i)],
      ink: slide.ink,
      dark: dark,
    );
  }

  /// The colour at the top of the sky.
  final Color skyTop;

  /// The colour at the bottom of the sky, where it meets the page.
  final Color skyBottom;

  /// The five accents, in the order of the slide theme's shapes; with the
  /// default theme they are blue, sun, mint, grape and tangerine.
  final List<Color> shapes;

  /// The colour of lines, outlines and text drawn on the sky.
  final Color ink;

  /// Whether the look is for a dark page.
  final bool dark;

  /// The sea of a tile planet: the first accent.
  Color get ocean => shapes[0];

  /// The land of a tile planet: the third accent.
  Color get land => shapes[2];

  /// A beam or link that carries something: the second accent.
  Color get beam => shapes[1];

  /// An [ocean] tile lit by a wave of [height], from 0 to 1.
  Color wave(double height) =>
      Color.lerp(ocean, Colors.white, 0.12 + 0.16 * height)!;

  @override
  bool operator ==(Object other) =>
      other is SkyLook &&
      other.skyTop == skyTop &&
      other.skyBottom == skyBottom &&
      listEquals(other.shapes, shapes) &&
      other.ink == ink &&
      other.dark == dark;

  @override
  int get hashCode =>
      Object.hash(skyTop, skyBottom, Object.hashAll(shapes), ink, dark);
}
