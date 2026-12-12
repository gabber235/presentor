import "dart:ui" show lerpDouble;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// Design tokens for slide content: text roles, accents, cards and spacing.
///
/// Material's [ThemeData] styles app widgets such as buttons and dialogs.
/// [SlideTheme] names what slides need instead, so a title is
/// `context.slide.title` rather than an ad hoc font size.
///
/// All sizes are logical pixels. When a [Presentation] has a `designSize`
/// they are canvas units, so tokens scale together with the canvas.
///
/// Read the tokens with [SlideTheme.of] or `context.slide`. Without a
/// [SlideTheme] in [ThemeData.extensions] the tokens are derived from the
/// ambient theme with [SlideTheme.fallback]. To customize a deck, register a
/// modified copy:
///
/// ```dart
/// final theme = buildTheme(Brightness.dark);
/// final slides = SlideTheme.fallback(theme);
/// theme.copyWith(
///   extensions: [slides.copyWith(title: slides.title.copyWith(fontSize: 64))],
/// );
/// ```
@immutable
class SlideTheme extends ThemeExtension<SlideTheme> {
  /// Creates slide tokens; most decks start from [SlideTheme.fallback] and change a copy.
  const SlideTheme({
    required this.display,
    required this.title,
    required this.subtitle,
    required this.heading,
    required this.body,
    required this.small,
    required this.label,
    required this.caption,
    required this.code,
    required this.numbers,
    required this.accent,
    required this.accents,
    required this.shapes,
    required this.muted,
    required this.card,
    required this.cardPadding,
    required this.spacing,
  });

  /// Derives tokens from [theme], for a theme that does not register its
  /// own. [buildTheme] registers the tokens of the Presentor look.
  factory SlideTheme.fallback(ThemeData theme) {
    final scheme = theme.colorScheme;
    final text = theme.typography
        .geometryThemeFor(ScriptCategory.englishLike)
        .merge(theme.textTheme);

    return SlideTheme(
      display: TextStyle(
        fontSize: 54,
        fontWeight: FontWeight.w700,
        height: 1.2,
        color: scheme.onSurface,
      ),
      title: text.displayLarge ?? const TextStyle(fontSize: 57),
      subtitle: TextStyle(
        fontSize: 28,
        fontWeight: FontWeight.w500,
        color: scheme.onSurfaceVariant,
      ),
      heading: (text.headlineSmall ?? const TextStyle(fontSize: 24)).copyWith(
        fontVariations: const [boldWeight],
      ),
      body: TextStyle(
        fontSize: 28,
        fontWeight: FontWeight.w500,
        color: scheme.onSurfaceVariant,
      ),
      small: TextStyle(
        fontSize: 22,
        height: 1.35,
        color: scheme.onSurfaceVariant,
      ),
      label: TextStyle(
        fontSize: 20,
        letterSpacing: 0.3,
        fontWeight: FontWeight.w700,
        color: scheme.onSurface,
      ),
      caption: TextStyle(
        fontSize: 24,
        fontFamily: lilexFamily,
        fontVariations: const [normalWeight],
        color: scheme.onSurfaceVariant,
      ),
      code: TextStyle(
        fontSize: 24,
        height: 1.5,
        fontFamily: jetBrainsMonoFamily,
        fontVariations: const [normalWeight],
        color: scheme.onSurface,
      ),
      numbers: TextStyle(
        fontSize: 48,
        height: 1.1,
        fontFamily: jetBrainsMonoFamily,
        fontWeight: FontWeight.w600,
        fontVariations: const [FontVariation("wght", 600)],
        fontFeatures: const [FontFeature.tabularFigures()],
        color: scheme.onSurface,
      ),
      accent: scheme.primary,
      accents: [
        scheme.primary,
        scheme.secondary,
        scheme.tertiary,
        scheme.error,
      ],
      shapes: [scheme.primary, scheme.secondary, scheme.tertiary],
      muted: scheme.onSurfaceVariant,
      card: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.35),
        ),
        boxShadow: [
          BoxShadow(
            color: scheme.surfaceContainerHighest.withValues(alpha: 0.14),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      cardPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      spacing: const SlideSpacing(),
    );
  }

  /// The tokens of the nearest [Theme].
  factory SlideTheme.of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<SlideTheme>() ??
        (_fallbacks[theme] ??= SlideTheme.fallback(theme));
  }

  /// The [SlideTheme.fallback] of every theme without tokens of its own,
  /// made once per theme, since every slide asks for it on every build.
  static final _fallbacks = Expando<SlideTheme>("slide theme fallback");

  /// A short statement that fills the slide on its own.
  final TextStyle display;

  /// The main title of a slide.
  final TextStyle title;

  /// A line that explains or follows the [title].
  final TextStyle subtitle;

  /// The title of a card, column or panel inside a slide.
  final TextStyle heading;

  /// Running text such as bullet points.
  final TextStyle body;

  /// Smaller running text for dense slides, such as the text of a card.
  final TextStyle small;

  /// Short emphasized text such as chips, tags and pills.
  final TextStyle label;

  /// Quiet supporting text such as authors, sources and footnotes.
  final TextStyle caption;

  /// Monospaced code and data.
  final TextStyle code;

  /// Figures that stand on their own, such as a count, a score or an
  /// address: the code face, semibold and tightly set, with every digit
  /// the same width so changing numbers do not shift. Size it with
  /// `copyWith(fontSize: ...)` where a figure needs to be larger or smaller.
  final TextStyle numbers;

  /// The color that draws attention, used by default for icons and markers.
  final Color accent;

  /// Distinct accent colors for content that has categories, in order.
  final List<Color> accents;

  /// The playful colors that fill tiles, shape marks and bullets, in
  /// order. They are made for shapes, not for text.
  final List<Color> shapes;

  /// The color of secondary content such as bullet markers.
  final Color muted;

  /// The decoration of a card that groups content.
  final BoxDecoration card;

  /// The padding inside a [card].
  final EdgeInsets cardPadding;

  /// The spacing scale.
  final SlideSpacing spacing;

  @override
  SlideTheme copyWith({
    TextStyle? display,
    TextStyle? title,
    TextStyle? subtitle,
    TextStyle? heading,
    TextStyle? body,
    TextStyle? small,
    TextStyle? label,
    TextStyle? caption,
    TextStyle? code,
    TextStyle? numbers,
    Color? accent,
    List<Color>? accents,
    List<Color>? shapes,
    Color? muted,
    BoxDecoration? card,
    EdgeInsets? cardPadding,
    SlideSpacing? spacing,
  }) {
    return SlideTheme(
      display: display ?? this.display,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      heading: heading ?? this.heading,
      body: body ?? this.body,
      small: small ?? this.small,
      label: label ?? this.label,
      caption: caption ?? this.caption,
      code: code ?? this.code,
      numbers: numbers ?? this.numbers,
      accent: accent ?? this.accent,
      accents: accents ?? this.accents,
      shapes: shapes ?? this.shapes,
      muted: muted ?? this.muted,
      card: card ?? this.card,
      cardPadding: cardPadding ?? this.cardPadding,
      spacing: spacing ?? this.spacing,
    );
  }

  @override
  SlideTheme lerp(SlideTheme? other, double t) {
    if (other == null) return this;
    List<Color> lerpColors(List<Color> a, List<Color> b) => a.length == b.length
        ? [for (var i = 0; i < a.length; i++) Color.lerp(a[i], b[i], t)!]
        : (t < 0.5 ? a : b);
    return SlideTheme(
      display: TextStyle.lerp(display, other.display, t)!,
      title: TextStyle.lerp(title, other.title, t)!,
      subtitle: TextStyle.lerp(subtitle, other.subtitle, t)!,
      heading: TextStyle.lerp(heading, other.heading, t)!,
      body: TextStyle.lerp(body, other.body, t)!,
      small: TextStyle.lerp(small, other.small, t)!,
      label: TextStyle.lerp(label, other.label, t)!,
      caption: TextStyle.lerp(caption, other.caption, t)!,
      code: TextStyle.lerp(code, other.code, t)!,
      numbers: TextStyle.lerp(numbers, other.numbers, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accents: lerpColors(accents, other.accents),
      shapes: lerpColors(shapes, other.shapes),
      muted: Color.lerp(muted, other.muted, t)!,
      card: BoxDecoration.lerp(card, other.card, t)!,
      cardPadding: EdgeInsets.lerp(cardPadding, other.cardPadding, t)!,
      spacing: SlideSpacing.lerp(spacing, other.spacing, t),
    );
  }
}

/// The spacing scale of a [SlideTheme], in logical pixels.
@immutable
class SlideSpacing {
  /// Creates a spacing scale; the defaults suit a 1920 by 1080 canvas.
  const SlideSpacing({
    this.page = const EdgeInsets.symmetric(horizontal: 56, vertical: 30),
    this.xs = 8,
    this.sm = 12,
    this.md = 16,
    this.lg = 24,
    this.xl = 40,
  });

  /// Blends between [a] and [b], see [ThemeExtension.lerp].
  factory SlideSpacing.lerp(SlideSpacing a, SlideSpacing b, double t) {
    return SlideSpacing(
      page: EdgeInsets.lerp(a.page, b.page, t)!,
      xs: lerpDouble(a.xs, b.xs, t)!,
      sm: lerpDouble(a.sm, b.sm, t)!,
      md: lerpDouble(a.md, b.md, t)!,
      lg: lerpDouble(a.lg, b.lg, t)!,
      xl: lerpDouble(a.xl, b.xl, t)!,
    );
  }

  /// The space between the slide edge and its content.
  final EdgeInsets page;

  /// The gap between tightly related items, such as an icon and its label.
  final double xs;

  /// The gap between items in a list.
  final double sm;

  /// The gap between small groups.
  final double md;

  /// The gap between blocks of content.
  final double lg;

  /// The gap between a slide title and its content.
  final double xl;

  @override
  bool operator ==(Object other) =>
      other is SlideSpacing &&
      other.page == page &&
      other.xs == xs &&
      other.sm == sm &&
      other.md == md &&
      other.lg == lg &&
      other.xl == xl;

  @override
  int get hashCode => Object.hash(page, xs, sm, md, lg, xl);
}

/// Colors that stay readable, so text never fades into what is behind it.
extension SlideContrast on SlideTheme {
  /// The color of text, as used by the [title].
  Color get ink => title.color ?? const Color(0xFF000000);

  /// The fill of a card, the surface most containers sit on.
  Color get surface => card.color ?? const Color(0xFFFFFFFF);

  /// White or the dark ink of the light look, whichever reads better on
  /// [fill], for text and icons on a solid colored shape. The choice does
  /// not depend on the brightness, since a shape has the same color in both.
  Color textOn(Color fill) {
    const white = Color(0xFFFFFFFF);
    final dark = SlidePalette.light.ink;
    return contrastRatio(white, fill) >= contrastRatio(dark, fill)
        ? white
        : dark;
  }

  /// [color] moved toward [ink] until text in it reads on [on] with
  /// at least [SlidePalette.minTextContrast].
  Color readable(Color color, {required Color on}) {
    var shade = color;
    for (var step = 1; step <= 10; step++) {
      if (contrastRatio(shade, on) >= SlidePalette.minTextContrast) break;
      shade = Color.lerp(color, ink, step / 10)!;
    }
    return shade;
  }

  /// Shape color [index], counting round when the theme has fewer, so any
  /// index is safe.
  Color shape(int index) => shapes[index % shapes.length];

  /// A soft fill of [color] on a card, for chips and highlighted items.
  Color tintOf(Color color) =>
      Color.alphaBlend(color.withValues(alpha: 0.14), surface);
}

/// Shorthand access to the [SlideTheme] tokens.
extension SlideThemeContext on BuildContext {
  /// The [SlideTheme] of the nearest [Theme], for example
  /// `Text("Title", style: context.slide.title)`.
  SlideTheme get slide => SlideTheme.of(this);
}
