import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

extension on List<CodeToken> {
  /// The tokens that are not plain text, as `kind(text)`.
  List<String> get colored => [
    for (final token in this)
      if (token.kind != CodeTokenKind.plain) "$token",
  ];
}

const _sum = """
int total = 0; // start
for (final price in prices) {
  total += price;
}
""";

final _code = CodeProperties(_sum, debugLabel: "test_code");

class _CodeSlide extends Slide {
  const _CodeSlide();

  @override
  String get id => "_CodeSlide";

  @override
  Widget build(BuildContext context) => Center(child: SignaledCode(_code));

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {});
    yield* ref.stage("two", (ref) sync* {
      yield* ref(_code.highlight(lines: [2, 3], duration: 100.ms));
    });
    yield* ref.stage("three", (ref) sync* {
      yield* ref(_code.morph("final total = prices.sum;", 100.ms));
    });
  }
}

extension on WidgetTester {
  /// Shows the code slide at [stage], or at its last stage when `null`.
  Future<void> pumpCode({int? stage = 0}) async {
    // The code style is sized for a slide canvas.
    view
      ..physicalSize = const Size(1920, 1080)
      ..devicePixelRatio = 1;
    addTearDown(view.reset);
    await pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: SlideAtStage(slides: const [_CodeSlide()], stage: stage),
      ),
    );
    await pump();
    await pump();
    await pump();
  }

  /// How visible line [number] of the code is.
  double opacityOfLine(int number) => widget<Opacity>(
    find
        .ancestor(of: find.text("$number"), matching: find.byType(Opacity))
        .first,
  ).opacity;
}

void main() {
  group("highlighting", () {
    test(
      "colors Dart keywords, types, calls, strings, numbers and comments",
      () {
        final tokens = CodeLanguage.dart.tokenize(
          'final name = User.load("ada", 0x1F); // greet\nprint(name);',
        );

        expect(
          tokens.colored,
          equals([
            "keyword(final)",
            "type(User)",
            "function(load)",
            'string("ada")',
            "number(0x1F)",
            "comment(// greet)",
            "function(print)",
          ]),
          reason: "Each part of the line should get its own kind",
        );
      },
    );

    test("tokens join back into the source", () {
      const source = "a /* b */ 'c\\'d' 1.5e3 \"\"\"x\ny\"\"\" end";

      expect(
        CodeLanguage.dart.tokenize(source).map((token) => token.text).join(),
        equals(source),
        reason: "Highlighting must never lose or add characters",
      );
    });

    test("splits a comment over several lines into one token per line", () {
      final lines = CodeLanguage.dart.highlight("a /* one\ntwo */ b");

      expect(
        lines[1].first,
        equals(const CodeToken(CodeTokenKind.comment, "two */")),
        reason: "The second line should still be colored as comment",
      );
    });

    test("an unclosed string ends with its line", () {
      final lines = CodeLanguage.dart.highlight("var a = 'open\nreturn a;");

      expect(
        lines[1].first,
        equals(const CodeToken(CodeTokenKind.keyword, "return")),
        reason: "A missing quote should not color the rest of the code",
      );
    });

    test("Python uses # comments and its own keywords", () {
      final tokens = CodeLanguage.python.tokenize("def area(r): # circle");

      expect(
        tokens.colored,
        equals(["keyword(def)", "function(area)", "comment(# circle)"]),
        reason: "Python code should be colored with Python rules",
      );
    });
  });

  group("line focus", () {
    test("dims every line outside the focus", () {
      final focus = LineFocus.on([2]);

      expect(
        [focus.of(1), focus.of(2), focus.highlightOf(2)],
        equals([0, 1, 1]),
        reason: "Line 2 should be in focus and on a band, line 1 dimmed",
      );
      expect(
        LineFocus.all.highlightOf(2),
        0,
        reason: "Without a focus no line should get a band",
      );
    });

    test("moves smoothly from one focus to another", () {
      final halfway = LineFocus.lerp(LineFocus.on([1]), LineFocus.on([2]), 0.5);

      expect(
        [halfway.of(1), halfway.of(2), halfway.of(3)],
        equals([0.5, 0.5, 0]),
        reason: "Halfway both lines should be half in focus",
      );
    });

    test("highlight animates the focus signal", () {
      final harness = AnimationHarness((ref) sync* {
        yield* ref(_code.highlight(lines: [3], duration: 100.ms));
      })..run(200.ms);

      expect(
        harness.read(_code.focus),
        equals(LineFocus.on([3])),
        reason: "After the highlight only line 3 should be in focus",
      );
    });
  });

  group("morph", () {
    const before = "keep\ngone\nend";
    const after = "keep\nnew\nend";

    List<(String, int?, double)> rowsAt(double progress) => [
      for (final row in CodeText.morphing(
        before,
        after,
        progress,
      ).rows(CodeLanguage.plain))
        (
          row.tokens.map((token) => token.text).join(),
          row.number,
          row.presence,
        ),
    ];

    test("folds the old line away, then the new line open", () {
      expect(
        rowsAt(0.25),
        equals([
          ("keep", 1, 1.0),
          ("gone", null, 0.5),
          ("new", 2, 0.0),
          ("end", 3, 1.0),
        ]),
        reason: "In the first half the leaving line should fold away",
      );
      expect(
        rowsAt(0.75),
        equals([
          ("keep", 1, 1.0),
          ("gone", null, 0.0),
          ("new", 2, 0.5),
          ("end", 3, 1.0),
        ]),
        reason: "In the second half the arriving line should fold open",
      );
    });

    test("shows only the new code once done", () {
      expect(
        rowsAt(1),
        equals([("keep", 1, 1.0), ("new", 2, 1.0), ("end", 3, 1.0)]),
        reason: "A finished morph should show the new code as it is",
      );
    });

    test("type changes the code character by character", () {
      final code = CodeProperties("let a = 1;");
      final harness = AnimationHarness((ref) sync* {
        yield* ref(code.type("let a = 2;", 100.ms));
      })..run(200.ms);

      expect(
        harness.read(code.text),
        equals(const CodeText("let a = 2;")),
        reason: "Typing should end at the new code",
      );
    });
  });

  test("typing keeps room for the last line number from the start", () {
    final twelve = [for (var line = 1; line <= 12; line++) "line$line"];
    final code = CodeProperties("");
    final harness = AnimationHarness((ref) sync* {
      yield* ref(code.type(twelve.join("\n"), 1200.ms));
      yield* ref(code.type("", 1200.ms));
    })..run(100.ms);
    expect(
      harness.read(code.text).lastLineNumber,
      12,
      reason:
          "While the first lines are typed, the line numbers already "
          "keep room for line 12, so they never widen at line 10",
    );
    harness.run(1600.ms);
    expect(
      harness.read(code.text).lastLineNumber,
      12,
      reason: "While lines are erased, the numbers keep their room too",
    );
    harness.run(1200.ms);
    expect(
      harness.read(code.text),
      equals(const CodeText("")),
      reason: "Once the typing ends the code is at rest, reserving nothing",
    );
  });

  group("SignaledCode", () {
    testWidgets("keeps empty lines", (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: presentationHarness(
            Signals(),
            Center(
              child: SignaledCode(CodeProperties("a\n\nb"), lineNumbers: false),
            ),
          ),
        ),
      );

      final lines = find.descendant(
        of: find.byType(SignaledCode),
        matching: find.byType(Row),
      );
      expect(
        tester.getSize(lines.at(1)).height,
        equals(tester.getSize(lines.at(0)).height),
        reason: "An empty line should be as tall as a line with code",
      );
      expect(
        lines,
        findsNWidgets(3),
        reason: "The empty line should still be a line",
      );
    });

    testWidgets("dims the lines outside the highlight", (tester) async {
      await tester.pumpCode(stage: 1);

      expect(
        tester.opacityOfLine(2),
        1,
        reason: "A highlighted line should be fully visible",
      );
      expect(
        tester.opacityOfLine(1),
        dimmedOpacity,
        reason: "A line outside the highlight should be dimmed",
      );
    });

    testWidgets("morphs into new code", (tester) async {
      await tester.pumpCode(stage: null);

      expect(
        find.textContaining("prices.sum", findRichText: true),
        findsOneWidget,
        reason: "The last stage should show the morphed code",
      );
    });
  });

  testWidgets("starts at its first stage", (tester) async {
    await tester.pumpCode();
    expect(
      tester.opacityOfLine(1),
      1,
      reason: "Before any highlight every line should be fully visible",
    );
  });
}
