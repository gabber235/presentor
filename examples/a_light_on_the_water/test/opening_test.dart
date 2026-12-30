import "package:a_light_on_the_water/src/score.dart";
import "package:a_light_on_the_water/src/stage.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

void main() {
  final [still, spotted] = chapters["A point of light"]!;

  test("the talk opens on a picture that waits for the first click", () {
    final signals = Signals();
    expect(still.isStill, isTrue, reason: "Nothing should move at first");
    expect(
      story.now(signals.read),
      3,
      reason: "The still should show the moment at which the story starts",
    );
    expect(
      signals.read(breathing),
      0,
      reason: "The sea should stand still until the first click",
    );
  });

  test("the story goes evenly through its first stretch", () {
    final signals = Signals();
    final story = Story([spotted]);
    for (final share in [0.0, .25, .5, .75, 1.0]) {
      signals.set(spotted.travelled, share);
      expect(
        story.now(signals.read),
        closeTo(3 + 17.6 * share, 1e-9),
        reason: "At $share of the stretch the story should be as far",
      );
    }
  });
}
