import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

class _Scripted extends Slide {
  const _Scripted(this.id, this.script);

  @override
  final String id;

  final AnimationGenerator script;

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Performer> animation(AnimationRef ref) => script(ref);
}

final _height = Signal.constant(0.0, debugLabel: "height");

Iterable<Performer> _oneStage(AnimationRef ref) sync* {
  yield* ref.stage("only", (ref) sync* {});
}

void main() {
  setUp(Playthrough.forgetShared);

  group("slide ids", () {
    test("two slides of one id are named by their id", () {
      const first = _Scripted("first", _oneStage);
      const second = _Scripted("second", _oneStage);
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
              isNot(contains("_Scripted")),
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
          _Scripted("loose", (ref) sync* {
            yield* ref(_height(1.0, 1.seconds));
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
      final steps = Playthrough([_Scripted("still", (ref) sync* {})]).steps(0);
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
