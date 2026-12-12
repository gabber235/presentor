import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:yaml/yaml.dart";
import "package:yaml_edit/yaml_edit.dart";

/// A colour preset and page background picked for a talks folder, as the
/// `presentor: style:` section of its root pubspec names them, or the
/// folder's own colours kept on a background.
@immutable
class StyleChoice {
  /// Creates the choice of the preset named [colors] on [background].
  const StyleChoice({required this.colors, required this.background})
    : own = null;

  /// Keeps the colours of the presenter's own, [own], on [background].
  const StyleChoice.own(SlideColors this.own, {required this.background})
    : colors = ownName;

  /// The style [deck] is shown with now: the preset its colours are, or
  /// its own colours when they are none of the presets, and the sky or
  /// paper.
  factory StyleChoice.of(Deck deck) {
    final background = deck.background == null ? "paper" : "sky";
    final preset = SlideColors.presets.entries
        .where((entry) => identical(entry.value, deck.colors))
        .firstOrNull
        ?.key;
    if (preset != null) {
      return StyleChoice(colors: preset, background: background);
    }
    return StyleChoice.own(deck.colors, background: background);
  }

  /// What [colors] says for colours of the presenter's own, such as
  /// `presentor: style: colors:` with brand colours in the folder.
  static const ownName = "own";

  /// What `background` can name: the sky of [SlideBackground.sky], or the
  /// theme's plain paper.
  static const backgrounds = ["sky", "paper"];

  /// The name of a preset in [SlideColors.presets], or [ownName].
  final String colors;

  /// The colours of the presenter's own when [colors] is [ownName].
  final SlideColors? own;

  /// Whether these are the presenter's own colours rather than a preset.
  bool get isOwn => own != null;

  /// One of [backgrounds].
  final String background;

  /// The colours of this choice: [own], or the preset [colors] names.
  SlideColors get slideColors => own ?? SlideColors.presets[colors]!;

  /// The background [background] names, `null` for the paper.
  SlideBackground? get slideBackground =>
      background == "sky" ? SlideBackground.sky : null;

  /// [deck] shown in this style, for a preview. A theme the deck gives
  /// directly still wins over the colours, as it does in the talk.
  Deck applyTo(Deck deck) => Deck(
    title: deck.title,
    slides: deck.slides,
    theme: deck.theme,
    darkTheme: deck.darkTheme,
    colors: slideColors,
    background: slideBackground,
    designSize: deck.designSize,
    group: deck.group,
    builder: deck.builder,
    plannedDuration: deck.plannedDuration,
    credit: deck.credit,
  );

  /// The section to paste into the root pubspec of a talks folder. Own
  /// colours are left out: they are in the pubspec already.
  String get yaml =>
      "presentor:\n"
      "  style:\n"
      "${isOwn ? "" : "    colors: $colors\n"}"
      "    background: $background\n";

  /// [pubspec] with this style in its `presentor: style:` section, keeping
  /// every other key, comment and the layout of the file. Throws a
  /// [FormatException] when [pubspec] or its `presentor:` section is not a
  /// map.
  String writeInto(String pubspec) {
    final editor = YamlEditor(pubspec);
    final root = editor.parseAt(const []);
    final section = {if (!isOwn) "colors": colors, "background": background};
    if (root is! YamlMap) {
      throw const FormatException("The pubspec is not a map of keys.");
    }
    final presentor = root.nodes["presentor"];
    if (presentor == null || presentor.value == null) {
      editor.update(const ["presentor"], {"style": section});
      return editor.toString();
    }
    if (presentor is! YamlMap) {
      throw const FormatException("presentor: in the pubspec is not a map.");
    }
    if (presentor.nodes["style"] is! YamlMap) {
      editor.update(const ["presentor", "style"], section);
      return editor.toString();
    }
    for (final MapEntry(:key, :value) in section.entries) {
      editor.update(["presentor", "style", key], value);
    }
    return editor.toString();
  }

  @override
  bool operator ==(Object other) =>
      other is StyleChoice &&
      other.colors == colors &&
      identical(other.own, own) &&
      other.background == background;

  @override
  int get hashCode => Object.hash(colors, own, background);

  @override
  String toString() => "${isOwn ? "your own colours" : colors} on $background";
}

/// Saves a [StyleChoice] for the talks folder and returns where it went.
typedef StyleSaver = Future<String> Function(StyleChoice choice);
