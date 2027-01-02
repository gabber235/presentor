import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";

import "lint_slides.dart";

const _ink = Color(0xFF040814);

Color _inked(double alpha) => _ink.withValues(alpha: alpha);

void main() {
  /// Whether words in the middle and words in the top left corner are told to be
  /// covered by [fill], which lies over all but
  /// the last line of the picture, as a fill of all of it is its background.
  Future<(bool, bool)> covered(WidgetTester tester, Decoration fill) async {
    const style = TextStyle(fontSize: 40, color: Color(0xFF222222));
    final findings = await tester.lintOf([
      const Center(child: Text("middle", style: style)),
      const Positioned(left: 20, top: 20, child: Text("corner", style: style)),
      Positioned.fill(bottom: 1, child: DecoratedBox(decoration: fill)),
    ]);
    bool isCovered(String words) => findings.any(
      (finding) =>
          finding.rule == "overlap" && finding.message.contains('"$words"'),
    );
    return (isCovered("middle"), isCovered("corner"));
  }

  for (final (name, fill, found) in [
    (
      "a darker edge around a clear middle",
      BoxDecoration(
        gradient: RadialGradient(
          radius: 1.1,
          colors: [_inked(0), _inked(0), _inked(.9)],
          stops: const [0, .45, 1],
        ),
      ),
      (false, true),
    ),
    (
      "an edge that is only a little darker",
      BoxDecoration(
        gradient: RadialGradient(radius: 1, colors: [_inked(0), _inked(.3)]),
      ),
      (false, false),
    ),
    (
      "a fill that fades out to the right",
      BoxDecoration(
        gradient: LinearGradient(
          colors: [_inked(1), _inked(0), _inked(0)],
          stops: const [0, .3, 1],
        ),
      ),
      (false, true),
    ),
    (
      "a band over the middle",
      BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_inked(0), _inked(1), _inked(0)],
          stops: const [.45, .5, .55],
        ),
      ),
      (true, false),
    ),
    (
      "a gradient of full colours",
      const BoxDecoration(gradient: LinearGradient(colors: [_ink, _ink])),
      (true, true),
    ),
    (
      "a gradient that repeats, of which the clear parts are not known",
      BoxDecoration(
        gradient: LinearGradient(
          end: const Alignment(-.9, 0),
          tileMode: TileMode.repeated,
          colors: [_inked(0), _inked(1)],
        ),
      ),
      (true, true),
    ),
    ("a thin veil", BoxDecoration(color: _inked(.2)), (false, false)),
    ("a veil that hides most", BoxDecoration(color: _inked(.7)), (true, true)),
  ]) {
    testWidgets("$name covers what it hides and nothing else", (tester) async {
      expect(
        await covered(tester, fill),
        found,
        reason: "(the middle, the corner) under $name",
      );
    });
  }
}
