import "package:presentor_cli/src/talk_style.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:test/test.dart";
import "package:yaml/yaml.dart";

/// The `style:` section of [yaml], a `presentor: style:` block as a
/// pubspec holds it.
Object? _style(String yaml) =>
    ((loadYaml(yaml) as YamlMap)["presentor"] as YamlMap)["style"];

/// The message [section] fails with.
String _error(Object? section) {
  try {
    TalkStyle.plain.merge(section, where: "pubspec.yaml");
  } on TalksFolderException catch (error) {
    return error.message;
  }
  fail("$section should not parse");
}

void main() {
  group("custom colours", () {
    test("parse from a preset with overrides", () {
      final style = TalkStyle.plain.merge(
        _style("""
presentor:
  style:
    colors:
      from: ocean
      shapes: ["#0B5FFF", "#ffb020", "#12B886"]
      ink: "#101828"
      dark:
        paper: "#0B1020"
    background: sky
"""),
        where: "root",
      );
      expect(style.colors, "ocean", reason: "from names the preset");
      expect(style.isCustom, isTrue, reason: "overrides make it custom");
      expect(style.light.shapes, [
        0x0B5FFF,
        0xFFB020,
        0x12B886,
      ], reason: "hex in either case becomes 0xRRGGBB");
      expect(style.light.ink, 0x101828, reason: "ink is read");
      expect(style.light.paper, isNull, reason: "paper stays the preset's");
      expect(style.dark.paper, 0x0B1020, reason: "dark: changes dark slides");
      expect(style.background, "sky", reason: "background is still read");
    });

    test("the plain string form still names a preset", () {
      final style = TalkStyle.plain.merge({"colors": "ember"}, where: "root");
      expect(style.colors, "ember", reason: "a string is a preset");
      expect(style.isCustom, isFalse, reason: "a preset is not custom");
      expect(
        style.source,
        contains("const talkColors = SlideColors.ember;"),
        reason: "a preset stays a constant",
      );
    });

    test("a map without from starts from sky", () {
      final style = TalkStyle.plain.merge({
        "colors": {"ink": "#101828"},
      }, where: "root");
      expect(style.colors, "sky", reason: "sky is the default preset");
    });

    test("a talk's colors replace the folder's whole, other keys stay", () {
      final folder = TalkStyle.plain.merge({
        "colors": {
          "from": "ocean",
          "shapes": ["#0B5FFF", "#FFB020"],
        },
        "background": "sky",
      }, where: "root");
      expect(
        folder.merge({"background": "paper"}, where: "talk").isCustom,
        isTrue,
        reason: "a talk that only sets background keeps the folder's colours",
      );
      final preset = folder.merge({"colors": "ember"}, where: "talk");
      expect(
        preset.isCustom,
        isFalse,
        reason: "a talk's preset drops the folder's own colours",
      );
      expect(preset.colors, "ember", reason: "the talk's preset wins");
    });

    test("says what is wrong", () {
      for (final (section, why, says) in [
        (
          {
            "colors": {"ink": "#12345"},
          },
          "a short hex",
          '"#RRGGBB"',
        ),
        (
          {
            "colors": {"ink": "blue"},
          },
          "a colour name",
          "Bad colour",
        ),
        (
          {
            "colors": {"ink": null},
          },
          "an unquoted # read as a comment",
          "in quotes",
        ),
        (
          {
            "colors": {
              "shapes": ["#0B5FFF"],
            },
          },
          "one shape",
          "2 to 5 colours",
        ),
        (
          {
            "colors": {"shapes": List.filled(6, "#0B5FFF")},
          },
          "six shapes",
          "2 to 5 colours",
        ),
        (
          {
            "colors": {
              "shapes": ["#0B5FFF", "nope"],
            },
          },
          "a bad shape",
          "shape 2",
        ),
        (
          {
            "colors": {"accent": "#0B5FFF"},
          },
          "an unknown key",
          'Unknown colors key "accent"',
        ),
        (
          {
            "colors": {"from": "neon"},
          },
          "an unknown preset",
          'Unknown from "neon"',
        ),
        (
          {
            "colors": {"dark": "#000000"},
          },
          "a dark that is no map",
          "must be a map",
        ),
        (
          {
            "colors": {
              "dark": {"from": "ocean"},
            },
          },
          "from inside dark",
          'Unknown colors: dark: key "from"',
        ),
      ]) {
        expect(_error(section), contains(says), reason: "$section is $why");
      }
    });
  });

  group("generated Dart", () {
    test("builds the custom colours from the preset", () {
      final style = TalkStyle.plain.merge({
        "colors": {
          "from": "graphite",
          "shapes": ["#0B5FFF", "#FFB020"],
          "paper": "#ffffff",
          "dark": {"ink": "#F0F0F0"},
        },
      }, where: "root");
      expect(
        style.source,
        contains(
          "final talkColors = SlideColors.custom(\n"
          "  from: SlideColors.graphite,\n"
          "  light: const CustomPalette(shapes: [Color(0xFF0B5FFF), "
          "Color(0xFFFFB020)], paper: Color(0xFFFFFFFF)),\n"
          "  dark: const CustomPalette(ink: Color(0xFFF0F0F0)),\n"
          ");",
        ),
        reason: "each given colour becomes an opaque Color",
      );
    });

    test("leaves out a brightness that changes nothing", () {
      final style = TalkStyle.plain.merge({
        "colors": {"ink": "#101828"},
      }, where: "root");
      expect(
        style.source,
        isNot(contains("dark:")),
        reason: "dark slides follow the light change and the preset",
      );
    });
  });

  group("contrast", () {
    test("the presets and readable colours give no warnings", () {
      expect(
        TalkStyle.plain.merge({"colors": "ocean"}, where: "root"),
        isA<TalkStyle>().having(
          (style) => style.contrastWarnings,
          "warnings",
          isEmpty,
        ),
        reason: "presets are checked by the framework's tests",
      );
      final readable = TalkStyle.plain.merge({
        "colors": {
          "shapes": ["#0B5FFF", "#FFB020"],
          "ink": "#101828",
        },
      }, where: "root");
      expect(
        readable.contrastWarnings,
        isEmpty,
        reason: "dark ink on the light paper and white on blue both read",
      );
    });

    test("warns about ink, muted text and the title panel", () {
      final style = TalkStyle.plain.merge({
        "colors": {
          "shapes": ["#FFE066", "#0B5FFF"],
          "ink": "#9AA0A6",
          "muted": "#C0C0C0",
          "dark": {"paper": "#EEEEEE"},
        },
      }, where: "root");
      final warnings = style.contrastWarnings.join("\n");
      expect(
        warnings,
        contains("On light slides, ink #9AA0A6 on paper #F6F7FB"),
        reason: "grey ink fades on sky's light paper",
      );
      expect(
        warnings,
        contains("muted text #C0C0C0"),
        reason: "light grey muted text fades too",
      );
      expect(
        warnings,
        contains("white text #FFFFFF on the title slide's panel (shape 1)"),
        reason: "white text does not read on a pale yellow panel",
      );
      expect(
        warnings,
        contains("On dark slides, ink #EEF0FB on paper #EEEEEE"),
        reason: "a light dark paper under the preset's light ink",
      );
      expect(
        warnings,
        contains("below 4.5 (WCAG AA)"),
        reason: "the warning names the bar",
      );
    });

    test("measures contrast as WCAG does", () {
      expect(
        contrastRatio(0x000000, 0xFFFFFF),
        closeTo(21, 0.01),
        reason: "black on white is the most contrast there is",
      );
      expect(
        contrastRatio(0x777777, 0xFFFFFF),
        closeTo(4.48, 0.01),
        reason: "#777 on white is the well known near miss of AA",
      );
    });
  });
}
