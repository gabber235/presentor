import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// Colors of the launcher's own screens. Talks keep their own themes.
///
/// The stage colors are the [ChromeColors] the presenter chrome uses too.
abstract final class PickerColors {
  /// Background of the launcher window around the panels.
  static const chrome = Color(0xFFEDF0F4);

  /// Background of the deck list panel.
  static const panel = Color(0xFFF7F8FA);

  /// Main text color.
  static const ink = Color(0xFF1A2230);

  /// Color of secondary text, such as subtitles and counts.
  static const muted = Color(0xFF5B6576);

  /// Color of borders and dividers.
  static const edge = Color(0xFFD3D9E2);

  /// Color of a border under the pointer.
  static const edgeHover = Color(0xFF8D97A8);

  /// Color that marks the selected deck, slide or stage.
  static const selection = ChromeColors.accent;

  /// Background of the stage that shows the preview.
  static const stage = ChromeColors.navy;

  /// Main text color on the stage.
  static const onStage = ChromeColors.text;

  /// Secondary text color on the stage.
  static const onStageMuted = ChromeColors.muted;

  /// Deck row backgrounds. All white, so the animation between them only
  /// changes the opacity: animating from [Colors.transparent] (transparent
  /// black) would pass through grey.
  static const rowIdle = Color(0x00FFFFFF);

  /// Background of a deck row under the pointer.
  static const rowHovered = Color(0x80FFFFFF);

  /// Background of the selected deck row.
  static const rowSelected = Color(0xFFFFFFFF);
}

/// How much to scale the launcher so it reads on a 1920x1080 projector as
/// well as on a laptop.
extension PickerScale on BoxConstraints {
  /// The scale factor for the launcher at these constraints, from 1 on a laptop up to 1.35 on a large screen.
  double get pickerScale => (maxWidth / 1440).clamp(1.0, 1.35);
}

/// Text styles of the launcher, all in the bundled IBM Plex Sans.
extension PickerText on double {
  /// A Plex text style of [size] logical pixels times this scale.
  TextStyle plex({
    required double size,
    double weight = 400,
    Color color = PickerColors.ink,
    double height = 1.3,
  }) => TextStyle(
    fontFamily: ibmPlexSansFamily,
    fontSize: size * this,
    height: height,
    color: color,
    fontVariations: [FontVariation.weight(weight)],
    fontFeatures: const [FontFeature.tabularFigures()],
  );
}

/// The Presentor name with its mark: a slide frame with a title bar.
class PresentorMark extends StatelessWidget {
  /// Creates the mark at [scale].
  const PresentorMark({required this.scale, super.key});

  /// How much to scale the mark, see [PickerScale.pickerScale].
  final double scale;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 22 * scale,
          height: 22 * scale * 9 / 16,
          padding: EdgeInsets.all(2.5 * scale),
          decoration: BoxDecoration(
            border: Border.all(color: PickerColors.selection, width: 2 * scale),
            borderRadius: BorderRadius.circular(2.5 * scale),
          ),
          alignment: Alignment.topLeft,
          child: FractionallySizedBox(
            widthFactor: 0.6,
            heightFactor: 0.32,
            child: ColoredBox(color: PickerColors.selection),
          ),
        ),
        SizedBox(width: 10 * scale),
        Text("Presentor", style: scale.plex(size: 17, weight: 620)),
      ],
    );
  }
}

/// Explains the keys of the deck picker.
class KeyHints extends StatelessWidget {
  /// Creates the hints at [scale].
  const KeyHints({required this.scale, super.key});

  /// How much to scale the hints, see [PickerScale.pickerScale].
  final double scale;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 20 * scale,
      runSpacing: 8 * scale,
      children: [
        _KeyHint(
          keys: const [Icon(Icons.arrow_upward), Icon(Icons.arrow_downward)],
          label: "Move",
          scale: scale,
        ),
        _KeyHint(
          keys: const [Icon(Icons.arrow_back), Icon(Icons.arrow_forward)],
          label: "Groups and slides",
          scale: scale,
        ),
        _KeyHint(
          keys: const [Icon(Icons.arrow_downward)],
          label: "Stages",
          scale: scale,
        ),
        _KeyHint(keys: const [Text("Enter")], label: "Start", scale: scale),
        _KeyHint(keys: const [Text("/")], label: "Search", scale: scale),
        _KeyHint(keys: const [Text("Esc")], label: "Back", scale: scale),
      ],
    );
  }
}

/// A key drawn as a key cap, such as Enter or an arrow.
class KeyCap extends StatelessWidget {
  /// Creates a key cap around [child].
  const KeyCap({required this.scale, required this.child, super.key});

  /// How much to scale the key cap, see [PickerScale.pickerScale].
  final double scale;

  /// What is written on the key, usually a text or an icon.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 6 * scale, vertical: 1 * scale),
      decoration: BoxDecoration(
        border: Border.all(color: PickerColors.muted.withValues(alpha: 0.5)),
        borderRadius: BorderRadius.circular(4 * scale),
      ),
      child: IconTheme.merge(
        data: IconThemeData(color: PickerColors.ink, size: 13 * scale),
        child: DefaultTextStyle.merge(
          style: scale.plex(size: 12, weight: 600),
          child: child,
        ),
      ),
    );
  }
}

class _KeyHint extends StatelessWidget {
  const _KeyHint({
    required this.keys,
    required this.label,
    required this.scale,
  });

  final List<Widget> keys;
  final String label;
  final double scale;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final key in keys)
          Padding(
            padding: EdgeInsets.only(right: 4 * scale),
            child: KeyCap(scale: scale, child: key),
          ),
        SizedBox(width: 2 * scale),
        Text(label, style: scale.plex(size: 13, color: PickerColors.muted)),
      ],
    );
  }
}

/// How a [PickerButton] stands out.
enum PickerButtonKind {
  /// Filled blue, for the main action of a screen.
  primary,

  /// Outlined, for the other actions next to it.
  secondary,
}

/// A button on the launcher's stage, such as "Start presentation".
class PickerButton extends StatelessWidget {
  /// Creates a button that shows [label] and calls [onPressed].
  const PickerButton({
    required this.label,
    required this.onPressed,
    required this.scale,
    this.kind = PickerButtonKind.primary,
    super.key,
  });

  /// The text on the button.
  final String label;

  /// Called when the button is pressed.
  final VoidCallback onPressed;

  /// How much to scale the button, see [PickerScale.pickerScale].
  final double scale;

  /// How much the button stands out.
  final PickerButtonKind kind;

  @override
  Widget build(BuildContext context) {
    final padding = EdgeInsets.symmetric(
      horizontal: 22 * scale,
      vertical: 16 * scale,
    );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8 * scale),
    );
    final text = Text(
      label,
      style: scale.plex(size: 15, weight: 600, color: Colors.white),
    );
    return ExcludeFocus(
      child: switch (kind) {
        PickerButtonKind.primary => FilledButton(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: PickerColors.selection,
            foregroundColor: Colors.white,
            padding: padding,
            shape: shape,
          ),
          child: text,
        ),
        PickerButtonKind.secondary => OutlinedButton(
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(
            foregroundColor: PickerColors.onStage,
            side: const BorderSide(color: PickerColors.onStageMuted),
            padding: padding,
            shape: shape,
          ),
          child: text,
        ),
      },
    );
  }
}
