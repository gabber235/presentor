import "dart:convert";

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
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

final _grown = Signal.constant(0.1, debugLabel: "grown");

/// Text that grows to its own size.
class _ScaleIn extends Slide {
  const _ScaleIn();

  @override
  String get id => "ScaleIn";

  @override
  bool get hasFooter => false;

  @override
  Widget build(BuildContext context) => Center(
    child: ConsumerBuilder(
      builder: (context, ref) => Transform.scale(
        scale: ref.watch(_grown),
        child: const Text("Grows", style: TextStyle(fontSize: 40)),
      ),
    ),
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("grow", (ref) sync* {
      yield _grown(1.0, 1.seconds);
    });
  }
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

  for (final (name, child) in [
    (
      "a box that fits it in",
      const SizedBox(
        width: 60,
        child: FittedBox(
          child: Text("Shrunk to fit", style: TextStyle(fontSize: 40)),
        ),
      ),
    ),
    (
      "a scale",
      Transform.scale(
        scale: 0.25,
        child: const Text("Shrunk", style: TextStyle(fontSize: 40)),
      ),
    ),
    (
      "a turn and a scale",
      Transform.rotate(
        angle: 1,
        child: Transform.scale(
          scale: 0.25,
          child: const Text("Shrunk", style: TextStyle(fontSize: 40)),
        ),
      ),
    ),
  ]) {
    testWidgets("warns about text $name draws too small to read", (
      tester,
    ) async {
      final take = await tester.takeOf(
        Still([Positioned(left: 300, top: 300, child: child)]),
      );

      expect(
        (await take.lint()).of("small"),
        hasLength(1),
        reason: "What counts is the size the letters have on the slide",
      );
    });
  }

  testWidgets("accepts small text that a widget draws large", (tester) async {
    final take = await tester.takeOf(
      Still([
        Positioned(
          left: 300,
          top: 300,
          child: Transform.scale(
            scale: 4,
            child: const Text("Grown", style: TextStyle(fontSize: 10)),
          ),
        ),
      ]),
    );

    expect(
      (await take.lint()).of("small"),
      isEmpty,
      reason: "The letters are 40 px tall on the slide",
    );
  });

  testWidgets("does not warn about text that is still growing", (tester) async {
    final take = await tester.takeOf(const _ScaleIn());
    await take.seek(stage: 0, time: 100.ms);
    expect(
      take.frame().lint().of("small"),
      hasLength(1),
      reason: "On its way the text is too small to read",
    );

    expect(
      (await take.lint(during: true)).of("small"),
      isEmpty,
      reason: "An entrance starts small on purpose",
    );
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
