import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart" show ScriptedSlide;

final _height = Signal.constant(0.0, debugLabel: "height");

Iterable<Script> _oneStage(AnimationRef ref) sync* {
  yield ref.stage("only", (ref) sync* {});
}

void main() {
  setUp(Playthrough.forgetShared);

  group("slide ids", () {
    test("two slides of one id are named by their id", () {
      const first = ScriptedSlide(_oneStage, id: "first");
      const second = ScriptedSlide(_oneStage, id: "second");
      expect(
        () => Playthrough([first.withId("again"), second.withId("again")]),
        throwsA(
          isA<ArgumentError>().having(
            (error) => "${error.message}",
            "message",
            allOf(
              contains('"again"'),
              contains('withId("...")'),
              isNot(contains("_SlideWithId")),
              isNot(contains("ScriptedSlide")),
            ),
          ),
        ),
        reason:
            "The error names the shared id and how to give one slide "
            "another, not a type",
      );
    });

    test("a template takes the id it is given", () {
      final slide = BulletPointSlide(id: "goals", title: "Goals", bullets: []);
      expect(slide.id, "goals", reason: "A template has the id it is given");
    });
  });

  group("a script needs a stage block", () {
    test("a script that plays without a stage block is an error", () {
      expect(
        () => Playthrough([
          ScriptedSlide(id: "loose", (ref) sync* {
            yield _height(1.0, 1.seconds);
          }),
        ]).steps(0),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            "message",
            allOf(contains('"loose"'), contains("ref.stage(")),
          ),
        ),
        reason:
            "A script without a stage block cannot be held, retimed or "
            "carry sounds by key, so it is rejected with a fix",
      );
    });

    test("a slide without a script has one stage keyed by its id", () {
      final steps = Playthrough([
        ScriptedSlide(id: "still", (ref) sync* {}),
      ]).steps(0);
      expect(
        steps,
        hasLength(1),
        reason: "A slide without a script shows once",
      );
      expect(
        steps.single.key,
        "still",
        reason: "Its one stage is keyed by the slide's id",
      );
    });
  });
}
