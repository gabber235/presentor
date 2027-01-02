import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/src/lint.dart";
import "package:presentor_test/src/lint_level.dart";
import "package:presentor_test/src/take.dart";

/// Lint as the gate of a deck's tests.
extension DeckLint on Deck {
  /// Adds a test for every slide of this deck in each theme, which fails on
  /// any lint problem while a stage rests ([TakeLint.lint]): text covered,
  /// cut off or too faint, a box its content overflows. Warnings do not
  /// fail it; look at them with `presentor check`. A box that overflows only
  /// while a stage animates is not judged here either, `presentor check`
  /// is the tool for it.
  void testLintAtRest() {
    for (final brightness in Brightness.values) {
      for (final (index, slide) in slides.indexed) {
        testWidgets("slide ${index + 1} (${slide.id}) has no lint problems "
            "at rest, ${brightness.name}", (tester) async {
          final take = await tester.take(this, index, brightness: brightness);
          final problems = [
            for (final finding in await take.lint())
              if (finding.level == LintLevel.problem) finding,
          ];
          expect(
            problems,
            isEmpty,
            reason: "The slide should show no lint problems at rest",
          );
        });
      }
    }
  }
}
