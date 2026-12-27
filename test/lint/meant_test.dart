import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";

import "lint_slides.dart";

const _because = "The next step moves the word clear";
const _mark = MeantOverlap("planet", because: _because);

const _word = Text("Night", style: TextStyle(fontSize: 60));

/// The word at the left of [_planet], which covers its end, called "word".
Widget _named({MeantOverlap? meant = _mark, double left = 200}) => Positioned(
  left: left,
  top: 200,
  child: Inspect(name: "word", meant: meant, child: _word),
);

Widget _planet({String name = "planet", double left = 300}) => Positioned(
  left: left,
  top: 150,
  width: 200,
  height: 200,
  child: Inspect(name: name, child: box),
);

/// Draws the word and then a planet of two tiles over it.
class _SkyPainter extends CustomPainter {
  const _SkyPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.inspectAs("Night", meant: _mark);
    TextPainter(
        text: const TextSpan(
          text: "Night",
          style: TextStyle(fontSize: 60, color: Color(0xFF14213D)),
        ),
        textDirection: TextDirection.ltr,
      )
      ..layout()
      ..paint(canvas, const Offset(200, 200))
      ..dispose();
    canvas
      ..inspectAs("planet")
      ..saveLayer(null, Paint())
      ..drawRect(const Rect.fromLTWH(260, 150, 60, 200), Paint())
      ..drawRect(const Rect.fromLTWH(325, 150, 60, 200), Paint())
      ..restore()
      ..drawRect(const Rect.fromLTWH(900, 150, 60, 200), Paint());
  }

  @override
  bool shouldRepaint(_SkyPainter oldDelegate) => false;
}

final _place = Signal.constant(300.0, debugLabel: "planet");

/// The word behind the planet, which only the first stage shows covered.
class _MovedClear extends Slide {
  const _MovedClear();

  @override
  String get id => "MovedClear";

  @override
  bool get hasFooter => false;

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) => Stack(
      children: [
        _named(),
        _planet(left: ref.watch(_place)),
      ],
    ),
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("covered", (ref) sync* {});
    yield ref.stage("clear", (ref) sync* {
      yield _place(900.0, 500.ms);
    });
  }
}

void main() {
  Future<List<LintFinding>> lint(
    WidgetTester tester,
    List<Widget> children,
  ) async =>
      (await (await tester.takeOf(Still(children))).lint()).of("overlap");

  testWidgets("lists an overlap that is meant with its reason, not as a "
      "problem", (tester) async {
    final finding = (await lint(tester, [_named(), _planet()])).single;

    expect(
      finding.level,
      LintLevel.meant,
      reason: "The slide says this one is meant",
    );
    expect(
      finding.message,
      allOf(contains('"Night"'), contains('"planet"'), contains(_because)),
      reason: "A reader should see what is meant, and why",
    );
    expect(
      finding.toJson()["level"],
      "meant",
      reason: "The JSON report should tell it apart too",
    );
  });

  testWidgets("takes a mark on either of the two", (tester) async {
    final findings = await lint(tester, [
      _named(meant: null),
      const Positioned(
        left: 300,
        top: 150,
        width: 200,
        height: 200,
        child: Inspect(
          name: "planet",
          meant: MeantOverlap("word", because: _because),
          child: box,
        ),
      ),
    ]);

    expect(
      findings.single.level,
      LintLevel.meant,
      reason: "Which of the two carries the mark makes no difference",
    );
  });

  testWidgets("still reports the same word under anything else", (
    tester,
  ) async {
    final findings = await lint(tester, [
      _named(),
      _planet(),
      _planet(name: "moon", left: 210),
    ]);

    expect(
      findings.map((finding) => finding.level),
      unorderedEquals([LintLevel.meant, LintLevel.problem]),
      reason: "The mark is about the planet alone",
    );
  });

  testWidgets("still reports the planet over another word", (tester) async {
    final findings = await lint(tester, [
      _named(),
      const Positioned(
        left: 200,
        top: 280,
        child: Text("Moon", style: TextStyle(fontSize: 60)),
      ),
      _planet(),
    ]);

    expect(
      findings
          .singleWhere((finding) => finding.level == LintLevel.problem)
          .message,
      contains('"Moon"'),
      reason: "The mark is about the word that carries it",
    );
  });

  testWidgets("names all that a painter draws in a layer, and nothing after "
      "it", (tester) async {
    final take = await tester.takeOf(
      const Still([
        Positioned.fill(child: CustomPaint(painter: _SkyPainter())),
      ]),
    );

    expect(
      take.frame().within("planet"),
      hasLength(2),
      reason: "The planet is the two tiles in its layer",
    );
    expect(
      (await take.lint()).of("overlap").single.level,
      LintLevel.meant,
      reason: "Its tiles make one meant overlap, not one each",
    );
  });

  testWidgets("warns about a mark whose two never overlap", (tester) async {
    final finding = (await lint(tester, [_named(), _planet(left: 900)])).single;

    expect(
      finding.level,
      LintLevel.warning,
      reason: "A stale mark would hide the next real overlap",
    );
    expect(
      finding.message,
      allOf(contains('"word"'), contains('"planet"'), contains("never")),
      reason: "It should say which mark to remove",
    );
  });

  testWidgets("says so when nothing has the name a mark gives", (tester) async {
    final findings = await lint(tester, [_named(), _planet(name: "Planet")]);

    expect(
      findings.map((finding) => finding.level),
      unorderedEquals([LintLevel.problem, LintLevel.warning]),
      reason: "A misspelled name excuses nothing",
    );
    expect(
      findings
          .singleWhere((finding) => finding.level == LintLevel.warning)
          .message,
      contains('nothing is called "planet"'),
      reason: "The author should look at the name",
    );
  });

  testWidgets("keeps a mark that holds in one of the stages", (tester) async {
    final take = await tester.takeOf(const _MovedClear());

    expect((await take.lint()).map((finding) => finding.level), [
      LintLevel.meant,
    ], reason: "The first stage is what the mark is for");
    expect(
      await take.lint(stages: const [1]),
      isEmpty,
      reason: "A look at one stage cannot tell what the others show",
    );
  });
}
