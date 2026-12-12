import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:starlink/starlink.dart";

void main() {
  final slides = starlinkDeck.slides;

  // Each scene plays on the stage the scene before it left, as in the
  // talk, so its steps are read from the deck played through.
  final play = Playthrough(slides);
  late final scripts = [
    for (var slide = 0; slide < slides.length; slide++) play.steps(slide),
  ];

  test("every slide has a label for the presenter view's strip", () {
    for (final slide in slides) {
      expect(slide.label, isNotNull, reason: "${slide.runtimeType}");
    }
  });

  test("every step carries its narration and a plan", () {
    for (final (number, slide) in slides.indexed) {
      for (final (index, step) in scripts[number].indexed) {
        final where = "${slide.label}, step ${index + 1}";
        expect(step.notes, isNotEmpty, reason: where);
        expect(step.planned, isNotNull, reason: where);
      }
    }
  });

  test("the plans fit the talk's planned duration", () {
    final planned = [
      for (final steps in scripts)
        for (final step in steps) step.planned!,
    ].fold(Duration.zero, (sum, step) => sum + step);
    expect(planned, lessThanOrEqualTo(starlinkDeck.plannedDuration!));
    expect(
      planned,
      greaterThan(starlinkDeck.plannedDuration! - const Duration(minutes: 1)),
    );
  });
}
