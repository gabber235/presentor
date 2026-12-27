import "dart:convert";

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor_test/presentor_test.dart";

import "lint_slides.dart";

/// A picture of one pixel.
final _dot = base64Decode(
  "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==",
);

/// A card in the theme's surface colour with text in a fixed dark grey,
/// which reads in light and disappears in dark.
class _Card extends StatelessWidget {
  const _Card();

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 600,
    height: 200,
    child: ColoredBox(
      color: Theme.of(context).colorScheme.surface,
      child: const Center(
        child: Text(
          "Dark grey",
          style: TextStyle(fontSize: 40, color: Color(0xFF222222)),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets("warns about a picture that says nothing", (tester) async {
    Image picture({String? label, bool decorates = false}) => Image(
      image: MemoryImage(_dot),
      width: 100,
      height: 100,
      semanticLabel: label,
      excludeFromSemantics: decorates,
    );
    final take = await tester.takeOf(
      Still([
        picture(),
        picture(label: "A map of the city"),
        picture(decorates: true),
        Semantics(label: "The team", child: picture()),
        ExcludeSemantics(child: picture()),
      ]),
    );
    final findings = await take.lint();
    expect(
      [
        for (final finding in findings)
          if (finding.rule == "alt") finding.level,
      ],
      [LintLevel.warning],
      reason: "only the first picture leaves out who cannot see it",
    );
  });

  testWidgets("warns about text too small to read", (tester) async {
    final findings = await tester.lintOf([
      const Positioned(
        left: 100,
        top: 100,
        child: Text("Tiny print", style: TextStyle(fontSize: 10)),
      ),
    ]);

    final small = findings.singleWhere((finding) => finding.rule == "small");
    expect(small.level, LintLevel.warning);
  });

  testWidgets("warns once about a family of small texts", (tester) async {
    final findings = await tester.lintOf([
      Positioned(
        left: 100,
        top: 100,
        child: Row(
          spacing: 20,
          children: [
            for (var number = 1; number <= 5; number++)
              Text("$number", style: const TextStyle(fontSize: 14)),
          ],
        ),
      ),
    ]);

    expect(
      findings.of("small").single.message,
      allOf(contains("5 texts"), contains("14 px, below 18 px")),
    );
  });

  testWidgets("does not warn about text that rounds to readable", (
    tester,
  ) async {
    final findings = await tester.lintOf([
      const Positioned(
        left: 100,
        top: 100,
        child: Text("Almost", style: TextStyle(fontSize: 17.6)),
      ),
    ]);

    expect(
      findings.of("small"),
      isEmpty,
      reason: "18 px is not below 18 px, as the message would print it",
    );
  });

  testWidgets("reports a family of unreadable numbers once", (tester) async {
    final findings = await tester.lintOf([
      for (var index = 0; index < 4; index++)
        Positioned(
          left: 100.0 + index * 120,
          top: 100,
          child: Container(
            width: 100,
            height: 100,
            alignment: Alignment.center,
            color: const Color(0xFFFFD54F),
            child: Text(
              "${index + 1}",
              style: const TextStyle(fontSize: 40, color: Color(0xFFFFFFFF)),
            ),
          ),
        ),
    ]);

    expect(
      findings.of("contrast").single.message,
      contains('4 texts "*"'),
      reason: "White numbers on four yellow packets are one problem",
    );
  });

  testWidgets("reports text that only the light theme makes readable", (
    tester,
  ) async {
    const card = Positioned(left: 100, top: 100, child: _Card());
    final light = await tester.lintOf([card]);
    final dark = await tester.lintOf([card], brightness: Brightness.dark);

    expect(light.of("contrast"), isEmpty);
    expect(
      dark.of("contrast").single.message,
      allOf(contains('"Dark grey"'), contains("below 3:1")),
      reason: "Dark text on a card that turns dark is unreadable",
    );
  });
}
