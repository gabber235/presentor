import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";

class _ProblemGapSlide extends Slide {
  const _ProblemGapSlide();

  @override
  String get id => "_ProblemGapSlide";

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {}
}

void main() {
  test("golden images are named after the slide's id", () {
    const slide = _ProblemGapSlide();
    expect(
      goldenName(3, slide),
      "03__problem_gap_slide",
      reason: "A slide without an id of its own keeps the name of its class",
    );
    expect(
      goldenName(3, slide.withId("goals")),
      "03_goals",
      reason: "A slide under another id is named after that id",
    );
    expect(
      goldenName(12, slide.withId("Head drop")),
      "12_head_drop",
      reason: "An id becomes a file name in snake case",
    );
  });
}
