import "package:flutter/foundation.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// Font families bundled with presentor.
///
/// Fonts declared by a package are only reachable through the
/// `packages/<package>/` prefix, so always use these constants instead of the
/// bare family names.
const jetBrainsMonoFamily = "packages/presentor/JetBrainsMono";

/// The bundled IBM Plex Sans, the main typeface of the slide look.
const ibmPlexSansFamily = "packages/presentor/IBMPlexSans";

/// The bundled Lilex, a monospaced typeface for code.
const lilexFamily = "packages/presentor/Lilex";

/// The bundled Atkinson Hyperlegible Mono, a monospaced typeface that is easy to read.
const atkinsonMonoFamily = "packages/presentor/AtkinsonHyperlegibleMono";

/// The thinnest weight of a variable font.
const thinWeight = FontVariation("wght", 100);

/// The regular weight of a variable font.
const normalWeight = FontVariation("wght", 400);

/// The bold weight of a variable font.
const boldWeight = FontVariation("wght", 700);

/// The extra bold weight of a variable font.
const extraBoldWeight = FontVariation("wght", 800);

final _lastSeeded = <Brightness, (Color, ColorScheme)>{};

/// The colours that go with [seed]. They take long to work out and a slide asks
/// for its theme whenever it is built, so the last ones stay.
ColorScheme _seeded(Color seed, Brightness brightness) {
  if (_lastSeeded[brightness] case (final last, final scheme)?
      when last == seed) {
    return scheme;
  }
  final scheme = ColorScheme.fromSeed(seedColor: seed, brightness: brightness);
  _lastSeeded[brightness] = (seed, scheme);
  return scheme;
}

/// The theme of the Presentor slide look in [brightness]: IBM Plex Sans
/// for text, Atkinson Hyperlegible Mono for code and numbers, the palette
/// of [colors] for that brightness and the matching [SlideTheme] tokens.
///
/// Sizes are canvas units of a 1920 by 1080 slide.
ThemeData buildTheme(
  Brightness brightness, {
  SlideColors colors = SlideColors.sky,
}) {
  final palette = colors.of(brightness);
  final isLight = !palette.isDark;
  final lead = palette.accents.first;
  final baseTheme = ThemeData(
    brightness: brightness,
    colorScheme: _seeded(palette.shapes.first, brightness).copyWith(
      surface: palette.paper,
      onSurface: palette.ink,
      onSurfaceVariant: palette.muted,
      outline: palette.tint(palette.ink, 0.2),
      outlineVariant: palette.tint(palette.ink, 0.14),
      // Containers are raised cards, never grey fills: a grey box on the
      // paper reads as dirt, not as structure.
      surfaceContainerLowest: palette.raised,
      surfaceContainerLow: palette.raised,
      surfaceContainer: palette.raised,
      surfaceContainerHigh: palette.raised,
      surfaceContainerHighest: palette.raised,
      primary: lead,
      onPrimary: isLight ? Colors.white : const Color(0xFF0E1226),
      primaryContainer: Color.alphaBlend(
        lead.withValues(alpha: isLight ? 0.14 : 0.28),
        palette.raised,
      ),
      onPrimaryContainer: isLight
          ? Color.lerp(lead, Colors.black, 0.45)
          : Colors.white,
      secondary: palette.accents[1],
      secondaryContainer: isLight
          ? Color.alphaBlend(
              palette.shapes[1].withValues(alpha: 0.3),
              palette.raised,
            )
          : palette.shapes[1],
      onSecondaryContainer:
          palette.onSecondaryShape ??
          (isLight
              ? Color.lerp(palette.shapes[1], Colors.black, 0.6)!
              : Color.lerp(palette.paper, Colors.black, 0.2)!),
      tertiary: palette.accents[2],
    ),
  );

  final textTheme = baseTheme.textTheme.apply(
    fontFamily: ibmPlexSansFamily,
    bodyColor: palette.ink,
    displayColor: palette.ink,
  );

  final inputDecorationTheme = InputDecorationTheme(
    contentPadding: const EdgeInsets.symmetric(horizontal: 12),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide.none,
    ),
    fillColor: isLight
        ? Colors.black.withValues(alpha: 0.05)
        : Colors.black.withValues(alpha: 0.2),
    filled: true,
    hoverColor: Colors.black.withValues(alpha: 0.1),
    errorStyle: const TextStyle(color: Colors.redAccent, fontSize: 12),
    hintStyle: TextStyle(
      color: isLight ? const Color(0x99000000) : const Color(0x99FFFFFF),
      fontSize: 16,
      fontVariations: const [normalWeight],
    ),
    prefixIconColor: isLight
        ? const Color(0x99000000)
        : const Color(0x99FFFFFF),
    errorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: Colors.redAccent.shade200, width: 2),
    ),
    focusedErrorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: const BorderSide(color: Colors.red, width: 2),
    ),
  );

  return baseTheme.copyWith(
    textTheme: textTheme,
    iconTheme: IconThemeData(color: palette.ink),
    dividerTheme: DividerThemeData(
      color: palette.ink.withValues(alpha: palette.isDark ? 0.14 : 0.1),
      thickness: 2,
      space: 2,
    ),
    extensions: [_slideTheme(palette)],
    dialogTheme: DialogThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    inputDecorationTheme: inputDecorationTheme,
    cardTheme: CardThemeData(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: baseTheme.colorScheme.outlineVariant.withValues(alpha: 0.4),
          width: 1.2,
        ),
      ),
      color: baseTheme.colorScheme.surfaceContainerHigh,
      shadowColor: baseTheme.colorScheme.surfaceContainerHighest.withValues(
        alpha: 0.14,
      ),
    ),
    tooltipTheme: TooltipThemeData(
      preferBelow: false,
      triggerMode: TooltipTriggerMode.longPress,
      verticalOffset: 32,
      waitDuration: 100.ms,
      decoration: BoxDecoration(
        color: baseTheme.colorScheme.surface,
        boxShadow: [
          BoxShadow(
            color: baseTheme.colorScheme.onSurface.withValues(alpha: 0.1),
            blurRadius: 4,
            offset: Offset(0, 2),
          ),
        ],
        borderRadius: BorderRadius.circular(8),
      ),
      textStyle: TextStyle(
        color: baseTheme.colorScheme.onSurface.withValues(alpha: 0.5),
        fontWeight: isLight ? FontWeight.w400 : FontWeight.w200,
      ),
    ),
    hoverColor: Colors.black.withValues(alpha: 0.1),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      strokeCap: StrokeCap.round,
    ),
    listTileTheme: ListTileThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        foregroundColor: baseTheme.colorScheme.onPrimary,
        disabledForegroundColor: baseTheme.colorScheme.onSurface.withValues(
          alpha: 0.38,
        ),
        iconSize: 18,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: baseTheme.colorScheme.primary,
        disabledForegroundColor: baseTheme.colorScheme.onSurface.withValues(
          alpha: 0.38,
        ),
        iconSize: 18,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: baseTheme.colorScheme.primary,
        disabledForegroundColor: baseTheme.colorScheme.onSurface.withValues(
          alpha: 0.38,
        ),
        iconSize: 18,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        padding: EdgeInsets.zero,
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      disabledElevation: 0,
    ),
    menuButtonTheme: MenuButtonThemeData(
      style: MenuItemButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        iconSize: 16,
        textStyle: textTheme.bodySmall?.copyWith(fontSize: 12),
      ),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        elevation: WidgetStatePropertyAll(1),
        visualDensity: VisualDensity.defaultDensityForPlatform(
          defaultTargetPlatform,
        ),
      ),
    ),
    dropdownMenuTheme: DropdownMenuThemeData(
      inputDecorationTheme: inputDecorationTheme,
      menuStyle: MenuStyle(
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        ),
        padding: WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        ),
        elevation: WidgetStatePropertyAll(1),
        minimumSize: WidgetStatePropertyAll<Size>(Size(112, 0.0)),
        maximumSize: WidgetStatePropertyAll<Size>(Size.infinite),
        visualDensity: VisualDensity.standard,
      ),
    ),
  );
}

/// A [TextStyle] of the slide look in [family], with its weight set both as
/// a [FontWeight] and on the variable font's weight axis.
TextStyle _slideText(
  SlidePalette palette,
  double size,
  int weight, {
  double height = 1.25,
  Color? color,
  String family = ibmPlexSansFamily,
}) {
  return TextStyle(
    fontFamily: family,
    fontSize: size,
    height: height,
    fontWeight: FontWeight.values[(weight ~/ 100) - 1],
    fontVariations: [FontVariation("wght", weight.toDouble())],
    color: color ?? palette.ink,
  );
}

SlideTheme _slideTheme(SlidePalette palette) {
  return SlideTheme(
    display: _slideText(palette, 92, 700, height: 1.06),
    title: _slideText(palette, 60, 700, height: 1.1),
    subtitle: _slideText(palette, 44, 450, color: palette.muted),
    heading: _slideText(palette, 40, 600),
    body: _slideText(palette, 44, 400, height: 1.35),
    small: _slideText(palette, 32, 400, height: 1.35),
    label: _slideText(palette, 32, 600),
    caption: _slideText(palette, 30, 400, color: palette.muted),
    code: _slideText(
      palette,
      38,
      400,
      height: 1.45,
      family: atkinsonMonoFamily,
    ),
    numbers: _slideText(
      palette,
      72,
      600,
      height: 1.1,
      family: atkinsonMonoFamily,
    ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
    accent: palette.accents.first,
    accents: palette.accents,
    shapes: palette.shapes,
    muted: palette.muted,
    card: BoxDecoration(
      color: palette.raised,
      borderRadius: BorderRadius.circular(24),
    ),
    cardPadding: const EdgeInsets.all(28),
    spacing: const SlideSpacing(
      page: EdgeInsets.fromLTRB(112, 80, 112, 88),
      xs: 8,
      sm: 16,
      md: 24,
      lg: 32,
      xl: 56,
    ),
  );
}
