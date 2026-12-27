import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";

import "template_samples.dart";

void main() {
  setUpAll(loadAppFonts);

  for (final MapEntry(key: name, value: sample) in templateSamples.entries) {
    testWidgets(
      "the $name template has no lint problems on any page, in any style, with any amount of text",
      (tester) async {
        for (final page in _pages) {
          for (final slide in [
            for (final amount in Amount.values) sample.build(amount),
            for (final amount in Amount.values)
              ?sample.withPicture?.call(amount),
          ]) {
            final take = await tester.take(
              Deck(
                title: "Templates",
                colors: page.colors,
                background: page.sky ? SlideBackground.sky : null,
                designSize: page.size,
                slides: [slide],
              ),
              0,
              brightness: page.brightness,
            );
            final problems = [
              for (final finding in await take.lint())
                if (finding.level == LintLevel.problem) finding,
            ];
            expect(
              problems,
              isEmpty,
              reason:
                  "\"${slide.label ?? name}\" should show no lint problems on a "
                  "${page.size.width.round()} by ${page.size.height.round()} "
                  "page, ${page.brightness.name}",
            );
          }
        }
      },
    );
  }
}

/// A page the templates have to fit: its shape and the style it is in.
typedef _Page = ({
  Size size,
  SlideColors colors,
  Brightness brightness,
  bool sky,
});

const _pages = <_Page>[
  (
    size: Size(1920, 1080),
    colors: SlideColors.sky,
    brightness: Brightness.light,
    sky: false,
  ),
  (
    size: Size(1920, 1080),
    colors: SlideColors.graphite,
    brightness: Brightness.dark,
    sky: true,
  ),
  (
    size: Size(1440, 1080),
    colors: SlideColors.ocean,
    brightness: Brightness.light,
    sky: true,
  ),
  (
    size: Size(1080, 1920),
    colors: SlideColors.ember,
    brightness: Brightness.dark,
    sky: false,
  ),
];
