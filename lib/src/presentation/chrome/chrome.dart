import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// The colors of everything Presentor draws around and over the slides: the
/// presenter dock, the clock, the slide overview and the launcher.
///
/// Slides keep their own theme; this chrome looks the same in every deck.
abstract final class ChromeColors {
  /// The surface of every panel, and the background of full screen views.
  static const navy = Color(0xFF1D2533);

  /// Buttons, fields and key caps on [navy].
  static const raised = Color(0xFF2A3447);

  /// Separators and outlines on [navy].
  static const line = Color(0xFF3A465C);

  /// Main text on [navy].
  static const text = Color(0xFFE8ECF2);

  /// Secondary text on [navy].
  static const muted = Color(0xFFA9B3C2);

  /// What is active, selected or focused, and nothing else.
  static const accent = Color(0xFF0072CE);

  /// [accent] where it must stand out on [navy], such as a field border.
  static const accentLight = Color(0xFF3D9BFF);

  /// The presenter's own marks: the pen and the laser.
  static const ink = Color(0xFFE53935);
}

/// Text styles of the chrome, all in IBM Plex Sans with figures of equal
/// width so changing numbers do not shift. Signs of the keyboard it lacks come
/// from JetBrains Mono.
extension ChromeText on double {
  /// Text of this size in logical pixels.
  TextStyle chrome({
    double weight = 500,
    Color color = ChromeColors.text,
    double height = 1.25,
  }) => TextStyle(
    fontFamily: ibmPlexSansFamily,
    fontFamilyFallback: const [jetBrainsMonoFamily],
    fontSize: this,
    height: height,
    color: color,
    fontVariations: [FontVariation.weight(weight)],
    fontFeatures: const [FontFeature.tabularFigures()],
  );
}

/// Gives the text fields, sliders and other controls in [child] the colors
/// of the chrome.
///
/// The presenter view keeps the theme of the slides, so its pictures look
/// like them. Put this around the controls of a [PresenterPanel], and not
/// around a [SlidePicture].
class ChromeTheme extends StatelessWidget {
  /// Shows [child] in the colors of the chrome.
  const ChromeTheme({required this.child, super.key});

  /// The controls.
  final Widget child;

  @override
  Widget build(BuildContext context) => Theme(
    data: ThemeData(
      fontFamily: ibmPlexSansFamily,
      colorScheme: const ColorScheme.dark(
        primary: ChromeColors.accentLight,
        surface: ChromeColors.raised,
        surfaceContainerHighest: ChromeColors.navy,
        onSurface: ChromeColors.text,
        onSurfaceVariant: ChromeColors.muted,
        outline: ChromeColors.line,
      ),
    ),
    child: child,
  );
}

/// A navy panel of the chrome, floating over the slides.
class ChromeSurface extends StatelessWidget {
  /// Creates a panel around [child].
  const ChromeSurface({
    required this.child,
    this.padding = const EdgeInsets.all(8),
    super.key,
  });

  /// Room between the panel's edge and [child].
  final EdgeInsetsGeometry padding;

  /// What the panel shows.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: ChromeColors.navy.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ChromeColors.line.withValues(alpha: 0.6)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 18,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: padding,
        child: DefaultTextStyle(style: 15.0.chrome(), child: child),
      ),
    );
  }
}

/// A key drawn as a key cap, such as Enter or an arrow, on the chrome.
class ChromeKeyCap extends StatelessWidget {
  /// Creates a key cap that shows [label].
  const ChromeKeyCap(this.label, {super.key});

  /// What is written on the key.
  final String label;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: ChromeColors.raised,
        border: Border.all(color: ChromeColors.line),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Text(label, style: 12.0.chrome(weight: 600)),
      ),
    );
  }
}

/// A key cap followed by what it does, such as "Esc back".
class ChromeKeyHint extends StatelessWidget {
  /// Creates a hint that shows [keys] followed by [label].
  const ChromeKeyHint({required this.keys, required this.label, super.key});

  /// The keys, each drawn as a key cap.
  final List<String> keys;

  /// What the keys do.
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final key in keys) ...[
          ChromeKeyCap(key),
          const SizedBox(width: 4),
        ],
        const SizedBox(width: 2),
        Text(label, style: 13.0.chrome(weight: 400, color: ChromeColors.muted)),
      ],
    );
  }
}
