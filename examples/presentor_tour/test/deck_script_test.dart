import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_tour/presentor_tour.dart";

void main() {
  final slides = presentorTourDeck.slides;
  final play = Playthrough(slides);
  late final scripts = [
    for (var slide = 0; slide < slides.length; slide++) play.steps(slide),
  ];

  test("the tour plays by itself, in a loop", () {
    expect(presentorTourDeck.autoplay, isNotNull);
    expect(presentorTourDeck.autoplay!.loop, isTrue);
  });

  test("every step plans how long it stays up and outlasts its motion", () {
    for (final (number, slide) in slides.indexed) {
      for (final (index, step) in scripts[number].indexed) {
        final where = "${slide.label}, step ${index + 1}";
        expect(step.planned, isNotNull, reason: where);
        expect(
          step.planned,
          greaterThan(step.duration),
          reason: "$where rests a moment before the next step",
        );
      }
    }
  });

  test("a handout ends on the line that sets a folder up", () {
    final last = scripts.last;
    expect(
      [for (final step in last) step.inHandout],
      equals([true, false]),
      reason:
          "The last stage clears to the empty sky, so a handout should end "
          "on the stage before it",
    );
  });

  test("the film fits its planned length", () {
    final planned = [
      for (final steps in scripts)
        for (final step in steps) step.planned!,
    ].fold(Duration.zero, (sum, step) => sum + step);
    expect(planned, lessThanOrEqualTo(presentorTourDeck.plannedDuration!));
  });
}
