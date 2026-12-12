import "dart:math";

import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/picker_chrome.dart";
import "package:presentor_launcher/src/slide_thumbnail.dart";
import "package:presentor_launcher/src/style_choice.dart";

/// Shows slide [slide] of [deck] in every colour preset, light above dark,
/// on the sky or the paper, and saves the picked style for the talks folder
/// with [save]. When the deck has colours of the presenter's own, such as
/// brand colours from the folder's pubspec, they come first and start out
/// picked, and saving a preset over them asks to confirm. A splash screen fills its page with colour and hides the
/// background, so in place of one it shows the next slide that is not.
///
/// Without [save], as on the web or when the launcher does not know the
/// folder, it shows the `presentor: style:` section to paste into the root
/// pubspec instead. Escape or the back button call [onClosed].
class StylePicker extends StatefulWidget {
  /// Creates a style picker that previews [deck].
  const StylePicker({
    required this.deck,
    required this.scale,
    required this.onClosed,
    this.slide = 0,
    this.save,
    super.key,
  });

  /// The deck whose slide is shown in every style.
  final Deck deck;

  /// The index of the slide to show.
  final int slide;

  /// How much to scale the screen, see [PickerScale.pickerScale].
  final double scale;

  /// Called when the presenter leaves the style picker.
  final VoidCallback onClosed;

  /// Writes the picked style into the talks folder, or `null` where the
  /// launcher cannot.
  final StyleSaver? save;

  @override
  State<StylePicker> createState() => _StylePickerState();
}

class _StylePickerState extends State<StylePicker> {
  final _stills = SlideStills();
  final _focus = FocusNode(debugLabel: "style picker");
  final _previews = <(StyleChoice, Brightness), Deck>{};
  late final _original = StyleChoice.of(widget.deck);
  late var _choice = _original;

  /// What saving said, shown next to the buttons.
  String? _saved;
  var _saving = false;

  /// Whether the presenter was told that saving replaces their own colours.
  var _confirming = false;

  /// Whether saving [_choice] replaces colours of the presenter's own.
  bool get _replacesOwn => _original.isOwn && !_choice.isOwn;

  @override
  void initState() {
    super.initState();
    _focus.requestFocus();
  }

  @override
  void dispose() {
    _focus.dispose();
    _stills.dispose();
    super.dispose();
  }

  late final int _shownSlide = () {
    final slides = widget.deck.slides;
    for (var index = widget.slide; index < slides.length; index++) {
      if (slides[index] is! SplashScreenSlide) return index;
    }
    return widget.slide;
  }();

  /// One deck per style and brightness, so each preview keeps its stills.
  Deck _preview(StyleChoice choice, Brightness brightness) => _previews
      .putIfAbsent((choice, brightness), () => choice.applyTo(widget.deck));

  void _pick(StyleChoice choice) => setState(() {
    _choice = choice;
    _saved = null;
    _confirming = false;
  });

  /// The choice of the colours [name] on the picked background.
  StyleChoice _withColors(String name) => name == StyleChoice.ownName
      ? StyleChoice.own(_original.own!, background: _choice.background)
      : StyleChoice(colors: name, background: _choice.background);

  Future<void> _save(StyleSaver save) async {
    if (_replacesOwn && !_confirming) {
      setState(() => _confirming = true);
      return;
    }
    final choice = _choice;
    setState(() => _confirming = false);
    setState(() => _saving = true);
    String message;
    try {
      final path = await save(choice);
      message =
          "Saved $choice in $path. Run presentor generate and restart the "
          "launcher to use it.";
    } on Exception catch (error) {
      message = "Could not save the style: $error";
    }
    if (!mounted) return;
    setState(() {
      _saving = false;
      _saved = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scale = widget.scale;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): widget.onClosed,
      },
      child: Focus(
        focusNode: _focus,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            48 * scale,
            36 * scale,
            48 * scale,
            24 * scale,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      "Style",
                      style: scale.plex(
                        size: 28,
                        weight: 650,
                        height: 1.15,
                        color: PickerColors.onStage,
                      ),
                    ),
                  ),
                  for (final background in StyleChoice.backgrounds)
                    Padding(
                      padding: EdgeInsets.only(left: 8 * scale),
                      child: BackgroundTile(
                        background: background,
                        selected: _choice.background == background,
                        scale: scale,
                        onTap: () => _pick(
                          _choice.isOwn
                              ? StyleChoice.own(
                                  _choice.own!,
                                  background: background,
                                )
                              : StyleChoice(
                                  colors: _choice.colors,
                                  background: background,
                                ),
                        ),
                      ),
                    ),
                ],
              ),
              SizedBox(height: 24 * scale),
              Expanded(child: _buildPresets(scale)),
              SizedBox(height: 24 * scale),
              _buildFooter(scale),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPresets(double scale) {
    final presets = [
      if (_original.isOwn) StyleChoice.ownName,
      ...SlideColors.presets.keys,
    ];
    final gap = 16 * scale;
    final labelHeight = 40 * scale;
    final padding = 10 * scale;
    final aspect = widget.deck.canvasSize.aspectRatio;
    return LayoutBuilder(
      builder: (context, constraints) {
        final column =
            (constraints.maxWidth - gap * (presets.length - 1)) /
            presets.length;
        final width = min(
          column - 2 * padding,
          (constraints.maxHeight - labelHeight - 3 * padding) / 2 * aspect,
        );
        return Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: gap,
            children: [
              for (final colors in presets)
                PresetColumn(
                  key: ValueKey(colors),
                  name: colors,
                  colors: _withColors(colors).slideColors,
                  selected: _choice.colors == colors,
                  scale: scale,
                  onTap: () => _pick(_withColors(colors)),
                  previews: [
                    for (final brightness in Brightness.values.reversed)
                      SizedBox(
                        width: width,
                        child: _thumbnail(_withColors(colors), brightness),
                      ),
                  ],
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _thumbnail(StyleChoice choice, Brightness brightness) {
    final deck = _preview(choice, brightness);
    return Builder(
      builder: (context) => Theme(
        data: Theme.of(context).copyWith(brightness: brightness),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(4 * widget.scale),
          child: SlideThumbnail(
            key: ObjectKey(deck),
            deck: deck,
            slide: _shownSlide,
            stills: _stills,
          ),
        ),
      ),
    );
  }

  Widget _buildFooter(double scale) {
    final save = widget.save;
    final note = scale.plex(size: 15, color: PickerColors.onStageMuted);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: save == null
              ? StyleYaml(choice: _choice, scale: scale)
              : Text(
                  _confirming
                      ? "This replaces your own colours in the folder's "
                            "pubspec.yaml with ${_choice.colors}. Press "
                            "Replace to go on."
                      : _saved ?? "",
                  style: note,
                ),
        ),
        SizedBox(width: 24 * scale),
        PickerButton(
          label: "Back",
          kind: PickerButtonKind.secondary,
          scale: scale,
          onPressed: widget.onClosed,
        ),
        SizedBox(width: 12 * scale),
        if (save == null)
          PickerButton(
            label: "Copy YAML",
            scale: scale,
            onPressed: () =>
                Clipboard.setData(ClipboardData(text: _choice.yaml)),
          )
        else
          PickerButton(
            label: _confirming ? "Replace" : "Use this style",
            scale: scale,
            onPressed: _saving ? () {} : () => _save(save),
          ),
      ],
    );
  }
}

/// A filled tile that picks the page background: the sky or the paper.
class BackgroundTile extends StatelessWidget {
  /// Creates the tile of [background], one of [StyleChoice.backgrounds].
  const BackgroundTile({
    required this.background,
    required this.selected,
    required this.scale,
    required this.onTap,
    super.key,
  });

  /// The background this tile picks.
  final String background;

  /// Whether [background] is the one picked.
  final bool selected;

  /// How much to scale the tile, see [PickerScale.pickerScale].
  final double scale;

  /// Called when the tile is tapped.
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? Colors.white : PickerColors.onStageMuted;
    return Material(
      color: selected
          ? PickerColors.selection
          : PickerColors.onStage.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(8 * scale),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8 * scale),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 16 * scale,
            vertical: 10 * scale,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                background == "sky" ? Icons.gradient : Icons.crop_square,
                size: 18 * scale,
                color: color,
              ),
              SizedBox(width: 8 * scale),
              Text(
                background == "sky" ? "Sky" : "Paper",
                style: scale.plex(size: 15, weight: 600, color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The name of a colour preset above its [previews], light above dark, on a
/// filled tile when it is the one picked.
class PresetColumn extends StatelessWidget {
  /// Creates the column of the preset called [name], in [colors].
  const PresetColumn({
    required this.name,
    required this.colors,
    required this.selected,
    required this.scale,
    required this.onTap,
    required this.previews,
    super.key,
  });

  /// The name of the preset in [SlideColors.presets], or
  /// [StyleChoice.ownName] for the presenter's own colours.
  final String name;

  /// The colours of the column, whose first shape is its swatch.
  final SlideColors colors;

  /// Whether this preset is the one picked.
  final bool selected;

  /// How much to scale the column, see [PickerScale.pickerScale].
  final double scale;

  /// Called when the column is tapped.
  final VoidCallback onTap;

  /// The thumbnails of the preset.
  final List<Widget> previews;

  @override
  Widget build(BuildContext context) {
    final padding = 10 * scale;
    final swatch = colors.light.shapes.first;
    return Material(
      color: selected
          ? PickerColors.selection.withValues(alpha: 0.28)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(10 * scale),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10 * scale),
        child: Padding(
          padding: EdgeInsets.all(padding),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: padding,
            children: [
              SizedBox(
                height: 40 * scale - padding,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 12 * scale,
                      height: 12 * scale,
                      decoration: BoxDecoration(
                        color: swatch,
                        shape: BoxShape.circle,
                      ),
                    ),
                    SizedBox(width: 8 * scale),
                    Text(
                      name == StyleChoice.ownName
                          ? "Your own"
                          : "${name[0].toUpperCase()}${name.substring(1)}",
                      style: scale.plex(
                        size: 17,
                        weight: 620,
                        color: selected
                            ? PickerColors.onStage
                            : PickerColors.onStageMuted,
                      ),
                    ),
                    if (selected) ...[
                      SizedBox(width: 6 * scale),
                      Icon(
                        Icons.check,
                        size: 18 * scale,
                        color: PickerColors.onStage,
                      ),
                    ],
                  ],
                ),
              ),
              ...previews,
            ],
          ),
        ),
      ),
    );
  }
}

/// The `presentor: style:` section of [choice] to paste into the root
/// pubspec of the talks folder, on a filled tile.
class StyleYaml extends StatelessWidget {
  /// Creates the section of [choice].
  const StyleYaml({required this.choice, required this.scale, super.key});

  /// The style the section names.
  final StyleChoice choice;

  /// How much to scale the section, see [PickerScale.pickerScale].
  final double scale;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          "Paste into the root pubspec.yaml, then run presentor generate:",
          style: scale.plex(size: 15, color: PickerColors.onStageMuted),
        ),
        SizedBox(height: 8 * scale),
        DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.25),
            borderRadius: BorderRadius.circular(8 * scale),
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: 16 * scale,
              vertical: 12 * scale,
            ),
            child: SelectableText(
              choice.yaml.trimRight(),
              style: TextStyle(
                fontFamily: jetBrainsMonoFamily,
                fontSize: 14 * scale,
                height: 1.4,
                color: PickerColors.onStage,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
