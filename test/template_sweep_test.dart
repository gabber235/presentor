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
          for (final (amount, slide) in [
            for (final amount in Amount.values) (amount, sample.build(amount)),
            for (final amount in Amount.values)
              if (sample.withPicture?.call(amount) case final slide?)
                (amount, slide),
          ]) {
            final take = await tester.take(page.deckOf(slide), 0);
            final where =
                "\"${slide.label ?? name}\" on a "
                "${page.size.width.round()} by ${page.size.height.round()} "
                "page, ${page.brightness.name}";
            if (amount != Amount.much || _readableWhenFull.contains(name)) {
              await take.seek(stage: take.script.length - 1, time: _settled);
              expect(
                take.frame().textsBelow(page.size.shortestSide * _smallest),
                isEmpty,
                reason:
                    "$where should set no text below ${_smallest * 100}% of "
                    "the page, so the back of a room can read it",
              );
            }
            final problems = [
              for (final finding in await take.lint())
                if (finding.level == LintLevel.problem) finding,
            ];
            expect(
              problems,
              isEmpty,
              reason: "$where should show no lint problems",
            );
          }
        }
      },
    );
  }

  for (final MapEntry(key: name, value: texts) in _captions.entries) {
    testWidgets("the captions and names of the $name template can be read "
        "from the back of a room", (tester) async {
      final sample = templateSamples[name]!;
      for (final page in _pages) {
        for (final (pictured, slide) in [
          (false, sample.build(Amount.normal)),
          if (sample.withPicture?.call(Amount.normal) case final slide?)
            (true, slide),
        ]) {
          final take = await tester.take(page.deckOf(slide), 0);
          await take.seek(stage: take.script.length - 1, time: _settled);
          final frame = take.frame();
          for (final text in texts) {
            final sizes = [
              for (final shape in frame.shapes)
                if (shape.kind == ShapeKind.text && shape.label == text)
                  ?shape.fontSize,
            ];
            if (pictured && sizes.isEmpty) continue;
            expect(
              sizes,
              isNotEmpty,
              reason: "\"$text\" should be on the $name slide",
            );
            expect(
              sizes,
              everyElement(
                greaterThanOrEqualTo(page.size.shortestSide * _caption),
              ),
              reason:
                  "\"$text\" should be at least ${_caption * 100}% of a "
                  "${page.size.width.round()} by "
                  "${page.size.height.round()} page",
            );
          }
        }
      }
    });
  }
}

/// The least share of the page's shorter side any text of a slide is high,
/// the footer left out.
const _smallest = 0.024;

/// The templates that keep every text that large with too much of it too.
const _readableWhenFull = {"bars"};

/// The least share of the page's shorter side a caption or a name is high.
const _caption = 0.03;

/// Long after every entrance has ended.
final _settled = 12.seconds;

/// The captions and names of the samples with a normal amount of text, by
/// the name of their template.
const _captions = {
  "title": ["Robin Vos, Sam de Wit"],
  "quote": ["Robin Vos"],
  "closing": ["robin@example.com", "example.com/tiles"],
  "image": ["Four houses under three hills"],
  "photo": ["A morning in spring"],
  "number": ["tiles in one planet"],
  "beforeafter": ["Before", "After"],
};

extension on Frame {
  /// The texts drawn smaller than [least], the quiet footer left out. A
  /// painted text has no known size and is judged by how high its letters
  /// stand, which is a little less.
  List<Shape> textsBelow(double least) => [
    for (final shape in shapes)
      if (shape.kind == ShapeKind.text &&
          shape.label != "Templates" &&
          shape.label != PresentorCredit.text &&
          (shape.fontSize ?? shape.bounds.height / 0.9) < least)
        shape,
  ];
}

/// A page the templates have to fit: its shape and the style it is in.
typedef _Page = ({
  Size size,
  SlideColors colors,
  Brightness brightness,
  bool sky,
});

extension on _Page {
  /// A deck of [slide] alone on this page.
  Deck deckOf(Slide slide) => Deck(
    title: "Templates",
    colors: colors,
    background: sky ? SlideBackground.sky : null,
    designSize: size,
    slides: [slide],
  );
}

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
