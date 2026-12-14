import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/src/film_frames.dart";

void main() {
  test("a film counts whole frames of the talk with no drift", () {
    for (final fps in [60, 30, 20]) {
      final frames = filmFramesUntil(10.minutes, fps);
      final every = Animator.framesPerSecond ~/ fps;
      expect(
        frames.length,
        10 * 60 * fps + 1,
        reason: "ten minutes at $fps fps should be every frame and the last",
      );
      for (final (count, time) in frames.indexed) {
        expect(
          time,
          Animator.timeOf(count * every),
          reason:
              "film frame $count at $fps fps should be talk frame "
              "${count * every}, however long the film ran",
        );
      }
    }
  });

  test("a film whose frames are not frames of the talk is refused", () {
    for (final fps in [24, 25, 50]) {
      expect(
        () => filmFramesUntil(1.seconds, fps),
        throwsArgumentError,
        reason: "$fps fps does not divide the talk's 60 frames a second",
      );
    }
  });
}
