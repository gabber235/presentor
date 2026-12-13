import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

class _ScriptedSlide extends Slide {
  const _ScriptedSlide(this.generator, {this.name})
    : id = name ?? "_ScriptedSlide";

  @override
  final String id;

  final AnimationGenerator generator;
  final String? name;

  @override
  String? get label => name;

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Performer> animation(AnimationRef ref) => generator(ref);
}

Iterable<Performer> _plantsClockAndQuestions(AnimationRef ref) sync* {
  yield* ref.stage("here_clock", (ref) sync* {
    ref.say("Here is the clock.");
  });
  yield* ref.stage("two", (ref) sync* {
    ref
      ..plant("clock")
      ..plant("questions");
  });
}

Iterable<Performer> _quiet(AnimationRef ref) sync* {
  yield* ref.stage("one", (ref) sync* {});
}

Iterable<Performer> _paysClockAndMarker(AnimationRef ref) sync* {
  yield* ref.stage("one", (ref) sync* {
    ref
      ..payOff("clock")
      ..payOff("marker");
  });
}

final _deck = Deck(
  title: "Threads",
  slides: [
    const _ScriptedSlide(_plantsClockAndQuestions, name: "Opening"),
    const _ScriptedSlide(_quiet, name: "Middle"),
    const _ScriptedSlide(_paysClockAndMarker, name: "Payoff"),
  ],
);

void main() {
  test("each plant and payoff belongs to the stage that reaches it", () {
    final steps = const _ScriptedSlide(_plantsClockAndQuestions).script();

    expect(
      [for (final step in steps) step.plants],
      [
        <String>[],
        ["clock", "questions"],
      ],
    );
  });

  test("follows every thread through the deck", () {
    final threads = _deck.threads();

    final clock = threads.singleWhere((thread) => thread.name == "clock");
    expect(clock.plants, [const ScriptPlace(slide: 0, stage: 1)]);
    expect(clock.payoffs, [const ScriptPlace(slide: 2, stage: 0)]);
    expect(clock.problem, isNull, reason: "The clock is set up and paid off");
  });

  test("finds threads that never pay off or were never set up", () {
    final problems = {
      for (final thread in _deck.threads()) thread.name: thread.problem,
    };

    expect(problems["questions"], ThreadProblem.neverPaidOff);
    expect(problems["marker"], ThreadProblem.neverPlanted);
  });

  test("finds a payoff that comes before its plant", () {
    final deck = Deck(
      title: "Backwards",
      slides: [
        const _ScriptedSlide(_paysClockAndMarker, name: "Payoff"),
        const _ScriptedSlide(_plantsClockAndQuestions, name: "Opening"),
      ],
    );

    final clock = deck.threads().singleWhere(
      (thread) => thread.name == "clock",
    );
    expect(clock.problem, ThreadProblem.paidOffFirst);
  });
}
