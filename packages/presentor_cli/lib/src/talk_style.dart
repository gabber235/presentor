import "dart:math" as math;

import "package:presentor_cli/src/talks_folder.dart";

/// The look of a talk, from the `style` key of the `presentor:` section of
/// the folder's root pubspec, which every talk inherits, and of the talk's
/// own pubspec, which wins key by key:
///
/// ```yaml
/// presentor:
///   style:
///     colors: ocean
///     background: sky
/// ```
///
/// `colors` names a preset, or is a map of colours of the presenter's own
/// on top of one (see [TalkStyle.colors] and [ColorChange]):
///
/// ```yaml
/// presentor:
///   style:
///     colors:
///       from: graphite
///       shapes: ["#0B5FFF", "#FFB020", "#12B886", "#7C4DFF", "#FF6B3D"]
///       ink: "#101828"
///       dark:
///         paper: "#0B1020"
/// ```
///
/// `presentor generate` writes it as Dart to [file] in each talk, so the
/// talk's deck reads `Deck(colors: talkColors, background: talkBackground,
/// ...)` and follows the folder.
class TalkStyle {
  /// Creates a style with the colour preset [colors], changed by [light]
  /// and [dark], on the page [background].
  const TalkStyle({
    this.colors = "sky",
    this.background = "paper",
    this.light = const ColorChange(),
    this.dark = const ColorChange(),
  });

  /// The style of a folder or talk that says nothing: sky colours on plain
  /// paper, the look of a `Deck` with no style of its own.
  static const plain = TalkStyle();

  /// The colour presets `colors` can name: the presets of `SlideColors`.
  static const presets = ["sky", "ocean", "ember", "graphite"];

  /// What `background` can name: `sky`, `SlideBackground.sky`, or `paper`,
  /// the theme's plain surface.
  static const backgrounds = ["sky", "paper"];

  /// The generated file in a talk, relative to its folder.
  static const file = "lib/style.g.dart";

  /// The name of a `SlideColors` preset, one of [presets]; with colours of
  /// the presenter's own, the preset they start from.
  final String colors;

  /// What every page is painted with, one of [backgrounds].
  final String background;

  /// The colours of light slides that differ from the preset [colors].
  final ColorChange light;

  /// The colours of dark slides that differ from the preset [colors].
  final ColorChange dark;

  /// Whether the colours are the presenter's own rather than a preset.
  bool get isCustom => !light.isEmpty || !dark.isEmpty;

  /// This style with the keys that [section] sets, a `style:` section from
  /// the pubspec named by [where]. A `colors` key replaces the colours
  /// whole, preset or own. Throws a [TalksFolderException] that says what
  /// is wrong with the section.
  TalkStyle merge(Object? section, {required String where}) {
    if (section == null) return this;
    if (section is! Map) {
      throw TalksFolderException(
        "presentor: style: in $where must be a map, such as\n"
        "  style:\n    colors: ocean",
      );
    }
    _checkKeys(section, _keys, "style key", where);
    final background = _pick(
      section,
      "background",
      this.background,
      backgrounds,
      where,
    );
    final colors = section["colors"];
    if (colors is! Map) {
      return TalkStyle(
        colors: _pick(section, "colors", this.colors, presets, where),
        background: background,
        light: colors == null ? light : const ColorChange(),
        dark: colors == null ? this.dark : const ColorChange(),
      );
    }
    _checkKeys(colors, _colorKeys, "colors key", where);
    final dark = colors["dark"];
    if (dark != null && dark is! Map) {
      throw TalksFolderException(
        "colors: dark: in $where must be a map of colours, such as\n"
        '  dark:\n    paper: "#0B1020"',
      );
    }
    if (dark is Map) {
      _checkKeys(dark, ColorChange.keys, "colors: dark: key", where);
    }
    return TalkStyle(
      colors: _pick(colors, "from", "sky", presets, where),
      background: background,
      light: ColorChange.parse(colors, where: "colors: in $where"),
      dark: dark is Map
          ? ColorChange.parse(dark, where: "colors: dark: in $where")
          : const ColorChange(),
    );
  }

  static String _pick(
    Map<Object?, Object?> section,
    String key,
    String inherited,
    List<String> choices,
    String where,
  ) {
    final value = section[key] ?? inherited;
    if (value is String && choices.contains(value)) return value;
    throw TalksFolderException(
      'Unknown $key "$value" in $where; pick one of ${choices.join(", ")}.',
    );
  }

  static void _checkKeys(
    Map<Object?, Object?> section,
    List<String> known,
    String what,
    String where,
  ) {
    for (final key in section.keys) {
      if (known.contains(key)) continue;
      throw TalksFolderException(
        'Unknown $what "$key" in $where; known: ${known.join(", ")}.',
      );
    }
  }

  static const _keys = ["colors", "background"];
  static const _colorKeys = ["from", ...ColorChange.keys, "dark"];

  /// The text of each place where colours of the presenter's own make text
  /// hard to read: text below [minTextContrast] on the paper or the cards,
  /// or a first shape, the panel of the title slide, that white text does
  /// not read on. Empty for the presets, which all read well.
  List<String> get contrastWarnings {
    if (!isCustom) return const [];
    return [
      ...light.contrastWarnings(presetSurfaces[colors]!.light, "light"),
      ...dark.contrastWarnings(presetSurfaces[colors]!.dark, "dark"),
    ];
  }

  /// The Dart source of [file].
  String get source =>
      """
// Generated by `presentor generate` from the presentor: style: settings of
// this folder and this talk. Do not edit; change the pubspecs instead.

${isCustom ? 'import "dart:ui" show Color;\n\n' : ""}import "package:presentor/presentor.dart";

/// The colours of this talk, from the presentor: style: settings.
$_colorsSource

/// What every page of this talk is painted with, from the presentor:
/// style: settings; `null` is the plain paper.
${background == "paper" ? "const SlideBackground? talkBackground = null;" : "const talkBackground = SlideBackground.$background;"}
""";

  /// `talkColors`: the preset, or the presenter's colours on top of it.
  String get _colorsSource {
    if (!isCustom) return "const talkColors = SlideColors.$colors;";
    return [
      "final talkColors = SlideColors.custom(",
      "  from: SlideColors.$colors,",
      if (!light.isEmpty) "  light: ${light.dart},",
      if (!dark.isEmpty) "  dark: ${dark.dart},",
      ");",
    ].join("\n");
  }
}

/// The lowest contrast ratio text may have, from WCAG AA for body text, as
/// `SlidePalette.minTextContrast` of the framework.
const minTextContrast = 4.5;

/// Colours of one brightness that differ from a preset, as `CustomPalette`
/// of the framework holds them: each one `0xRRGGBB`, `null` to keep the
/// preset's.
class ColorChange {
  /// Changes the colours given.
  const ColorChange({
    this.shapes,
    this.paper,
    this.raised,
    this.ink,
    this.muted,
  });

  /// The change [section] makes, a map whose [keys] are `"#RRGGBB"` colours
  /// (other keys are left to the caller). Throws a [TalksFolderException]
  /// that names [where] and says what is wrong.
  factory ColorChange.parse(
    Map<Object?, Object?> section, {
    required String where,
  }) {
    int? color(String key) {
      if (!section.containsKey(key)) return null;
      return parseHex(section[key], "$key in $where");
    }

    List<int>? shapes;
    if (section.containsKey("shapes")) {
      final list = section["shapes"];
      final (:min, :max) = shapeCount;
      if (list is! List || list.length < min || list.length > max) {
        throw TalksFolderException(
          "shapes in $where must be a list of $min to $max colours, such as\n"
          '  shapes: ["#0B5FFF", "#FFB020", "#12B886"]',
        );
      }
      shapes = [
        for (final (index, value) in list.indexed)
          parseHex(value, "shape ${index + 1} in $where"),
      ];
    }
    return ColorChange(
      shapes: shapes,
      paper: color("paper"),
      raised: color("raised"),
      ink: color("ink"),
      muted: color("muted"),
    );
  }

  /// The keys of a change in the pubspec.
  static const keys = ["shapes", "paper", "raised", "ink", "muted"];

  /// The fewest and most shape colours: the theme needs two, the presets
  /// have five.
  static const shapeCount = (min: 2, max: 5);

  /// The shape colours, the first the panel of the title slide.
  final List<int>? shapes;

  /// The background of a slide.
  final int? paper;

  /// The fill of cards.
  final int? raised;

  /// Text and lines.
  final int? ink;

  /// Secondary text.
  final int? muted;

  /// Whether nothing changes.
  bool get isEmpty =>
      shapes == null &&
      paper == null &&
      raised == null &&
      ink == null &&
      muted == null;

  /// The `0xRRGGBB` of [value], a `"#RRGGBB"` string; throws a
  /// [TalksFolderException] that calls it [what].
  static int parseHex(Object? value, String what) {
    if (value == null) {
      throw TalksFolderException(
        "$what has no colour. Put it in quotes, such as \"#0B5FFF\": "
        "YAML reads an unquoted # as the start of a comment.",
      );
    }
    final match = RegExp(r"^#([0-9a-fA-F]{6})$").firstMatch("$value");
    if (match == null) {
      throw TalksFolderException(
        'Bad colour "$value" for $what; write it as "#RRGGBB", such as '
        '"#0B5FFF".',
      );
    }
    return int.parse(match[1]!, radix: 16);
  }

  /// The Dart of a `CustomPalette` with these colours.
  String get dart {
    String hex(int color) =>
        "Color(0xFF${color.toRadixString(16).padLeft(6, "0").toUpperCase()})";
    final fields = [
      if (shapes case final shapes?) "shapes: [${shapes.map(hex).join(", ")}]",
      if (paper case final paper?) "paper: ${hex(paper)}",
      if (raised case final raised?) "raised: ${hex(raised)}",
      if (ink case final ink?) "ink: ${hex(ink)}",
      if (muted case final muted?) "muted: ${hex(muted)}",
    ];
    return "const CustomPalette(${fields.join(", ")})";
  }

  /// Where the colours of this change, on top of a preset with [preset]
  /// paper, cards and ink, make text hard to read on [brightness] slides.
  List<String> contrastWarnings(PresetSurfaces preset, String brightness) {
    if (isEmpty) return const [];
    final paper = this.paper ?? preset.paper;
    final raised = this.raised ?? preset.raised;
    final ink = this.ink ?? preset.ink;
    final warnings = <String>[];
    void check(String text, int color, String surface, int fill) {
      final ratio = contrastRatio(color, fill);
      if (ratio >= minTextContrast) return;
      warnings.add(
        "On $brightness slides, $text ${_hex(color)} on $surface "
        "${_hex(fill)} has contrast ${ratio.toStringAsFixed(1)}, below "
        "$minTextContrast (WCAG AA).",
      );
    }

    if (this.ink != null || this.paper != null || this.raised != null) {
      check("ink", ink, "paper", paper);
      if (raised != paper) check("ink", ink, "cards", raised);
    }
    if (muted case final muted?) {
      check("muted text", muted, "paper", paper);
      if (raised != paper) check("muted text", muted, "cards", raised);
    }
    if (shapes case [final panel, ...]) {
      check("white text", 0xFFFFFF, "the title slide's panel (shape 1)", panel);
    }
    return warnings;
  }

  static String _hex(int color) =>
      "#${color.toRadixString(16).padLeft(6, "0").toUpperCase()}";
}

/// The WCAG contrast ratio of two `0xRRGGBB` colours, from 1 (none) to 21,
/// as the framework's `contrastRatio` measures it.
double contrastRatio(int a, int b) {
  final lighter = math.max(_luminance(a), _luminance(b));
  final darker = math.min(_luminance(a), _luminance(b));
  return (lighter + 0.05) / (darker + 0.05);
}

double _luminance(int color) {
  double channel(int shift) {
    final value = ((color >> shift) & 0xFF) / 255;
    return value <= 0.03928
        ? value / 12.92
        : math.pow((value + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * channel(16) + 0.7152 * channel(8) + 0.0722 * channel(0);
}

/// The paper, cards and ink of a preset in one brightness, the colours a
/// change is checked against.
typedef PresetSurfaces = ({int paper, int raised, int ink});

/// The surfaces of each preset of `SlideColors`, light and dark. A test in
/// presentor_test checks them against the framework's presets.
const presetSurfaces = <String, ({PresetSurfaces light, PresetSurfaces dark})>{
  "sky": (
    light: (paper: 0xF6F7FB, raised: 0xFFFFFF, ink: 0x171C33),
    dark: (paper: 0x11152B, raised: 0x1B2142, ink: 0xEEF0FB),
  ),
  "ocean": (
    light: (paper: 0xF2F7F8, raised: 0xFFFFFF, ink: 0x0F2530),
    dark: (paper: 0x0B1A21, raised: 0x132832, ink: 0xE8F3F5),
  ),
  "ember": (
    light: (paper: 0xFBF6F1, raised: 0xFFFFFF, ink: 0x2A1A14),
    dark: (paper: 0x1C1210, raised: 0x2A1C18, ink: 0xF7EDE6),
  ),
  "graphite": (
    light: (paper: 0xF5F5F4, raised: 0xFFFFFF, ink: 0x1C1C1E),
    dark: (paper: 0x141416, raised: 0x1F2023, ink: 0xEDEDEF),
  ),
};
