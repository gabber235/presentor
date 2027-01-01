import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";

class _ProblemGapSlide extends Slide {
  const _ProblemGapSlide();

  @override
  String get id => "_ProblemGapSlide";

  @override
  Iterable<Script> script(AnimationRef ref) sync* {}
}

void main() {
  test("pictures are named after the slide's number and id", () {
    const slide = _ProblemGapSlide();
    final deck = Deck(
      title: "Pictures",
      slides: [
        slide,
        slide.withId("goals"),
        slide.withId("Head drop"),
        slide.withId("HTMLSlide"),
      ],
    );
    expect(
      deck.pictureName(0),
      "01_problem_gap_slide",
      reason: "The first slide is slide 1, and a private class loses its _",
    );
    expect(
      deck.pictureName(1),
      "02_goals",
      reason: "A slide under another id is named after that id",
    );
    expect(
      deck.pictureName(2),
      "03_head_drop",
      reason: "An id becomes a file name in snake case",
    );
    expect(
      deck.pictureName(3),
      "04_html_slide",
      reason: "Capitals next to each other are one word",
    );
  });
}
