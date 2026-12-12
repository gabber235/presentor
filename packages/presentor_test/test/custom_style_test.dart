import "dart:io";

import "dart:ui" show Color;

import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_cli/src/talk_style.dart";

import "fixtures/custom_style.g.dart";

/// The style the fixture was generated from.
final _style = TalkStyle.plain.merge({
  "colors": {
    "from": "graphite",
    "shapes": ["#0B5FFF", "#FFB020", "#12B886", "#7C4DFF", "#FF6B3D"],
    "ink": "#101828",
    "dark": {"paper": "#0B1020"},
  },
  "background": "sky",
}, where: "fixture");

/// [source] without what dart format changes: space and trailing commas.
String _unformatted(String source) =>
    source.replaceAll(RegExp(r"\s+"), "").replaceAll(RegExp(r",(?=[)\]])"), "");

void main() {
  test("the fixture is what presentor generate writes", () {
    expect(
      _unformatted(
        File("test/fixtures/custom_style.g.dart").readAsStringSync(),
      ),
      _unformatted(_style.source),
      reason:
          "the fixture must be the generator's output, so that importing it "
          "proves the output compiles; write it again from the style above",
    );
  });

  test("the generated colours are the ones the pubspec names", () {
    expect(talkColors.light.shapes, const [
      Color(0xFF0B5FFF),
      Color(0xFFFFB020),
      Color(0xFF12B886),
      Color(0xFF7C4DFF),
      Color(0xFFFF6B3D),
    ], reason: "shapes keep their order");
    expect(
      talkColors.light.ink,
      const Color(0xFF101828),
      reason: "ink is the given one",
    );
    expect(
      talkColors.light.paper,
      SlideColors.graphite.light.paper,
      reason: "paper comes from the preset named by from",
    );
    expect(
      talkColors.dark.paper,
      const Color(0xFF0B1020),
      reason: "dark: paper changes the dark slides",
    );
    expect(
      talkBackground,
      SlideBackground.sky,
      reason: "the background is generated next to the colours",
    );
  });

  test("the command line knows the surfaces of every preset", () {
    for (final MapEntry(key: name, value: colors)
        in SlideColors.presets.entries) {
      final surfaces = presetSurfaces[name];
      expect(surfaces, isNotNull, reason: "$name is in the command line");
      for (final (brightness, palette, known) in [
        ("light", colors.light, surfaces!.light),
        ("dark", colors.dark, surfaces.dark),
      ]) {
        int rgb(Color color) => color.toARGB32() & 0xFFFFFF;
        expect(
          (
            paper: rgb(palette.paper),
            raised: rgb(palette.raised),
            ink: rgb(palette.ink),
          ),
          known,
          reason:
              "the contrast check of $name $brightness uses the framework's "
              "colours; update presetSurfaces in talk_style.dart",
        );
      }
    }
    expect(
      presetSurfaces.keys,
      SlideColors.presets.keys,
      reason: "the command line and the framework have the same presets",
    );
    expect(
      TalkStyle.presets,
      SlideColors.presets.keys,
      reason: "the presets a pubspec may name are the framework's",
    );
  });
}
