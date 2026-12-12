import "package:material_ui/material_ui.dart";
import "package:presentor/src/style/sky_background.dart";

/// What every page of a deck is painted with behind its slide, in place of
/// the plain paper of the theme.
///
/// Give it to a deck, which adds it to both its themes:
///
/// ```dart
/// Deck(title: "Oceans", background: SlideBackground.sky, slides: [...]);
/// ```
///
/// Without one a page is the theme's surface colour, the paper.
@immutable
class SlideBackground extends ThemeExtension<SlideBackground> {
  /// A background that [builder] draws, filling the page.
  const SlideBackground(this.builder);

  /// The sky of `package:presentor/style.dart`: a gradient from a tint of
  /// the first shape colour at the top (a deep shade when dark) to the
  /// paper at the bottom.
  static const sky = SlideBackground(_sky);

  /// Draws the background; it is given all the room of the page.
  final WidgetBuilder builder;

  /// The background of the theme around [context], or `null` for paper.
  static SlideBackground? maybeOf(BuildContext context) =>
      Theme.of(context).extension<SlideBackground>();

  /// [theme] with this background, replacing one it has.
  ThemeData applyTo(ThemeData theme) => theme.copyWith(
    extensions: [
      ...theme.extensions.values.where((it) => it is! SlideBackground),
      this,
    ],
  );

  @override
  SlideBackground copyWith({WidgetBuilder? builder}) =>
      SlideBackground(builder ?? this.builder);

  @override
  SlideBackground lerp(SlideBackground? other, double t) =>
      t < 0.5 || other == null ? this : other;
}

Widget _sky(BuildContext context) => const SkyBackground();
