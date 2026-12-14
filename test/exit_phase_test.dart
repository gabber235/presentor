import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

class _Launch extends Slide {
  const _Launch(this.script);

  final AnimationGenerator script;

  @override
  String get id => "Launch";

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Performer> animation(AnimationRef ref) => script(ref);
}

final _height = Signal.constant(0.0, debugLabel: "height");
final _fade = Signal.constant(0.0, debugLabel: "fade");

/// Stage `a` climbs for a second, then the slide's exit fades out over
/// half a second, saying goodbye a quarter second into it.
Iterable<Performer> _climbThenLeave(AnimationRef ref) sync* {
  yield* ref.stage("a", (ref) sync* {
    yield* ref.beat("in", 1.seconds, (time) => _height(1.0, time));
  });
  yield* ref.waitFor(250.ms);
  ref.say("Goodbye.");
  yield* ref.beat("leave", 500.ms, (time) => _fade(1.0, time));
}

void main() {
  setUp(Playthrough.forgetShared);

  final held = Overrides({StudioSetting.hold.on("Launch/a"): 3.seconds});

  test("a beat after the last stage block starts on the last stage's clock, "
      "when next is pressed on it", () {
    final [step] = Playthrough([
      const _Launch(_climbThenLeave),
    ], overrides: held).steps(0);
    final leave = step.beats.singleWhere((beat) => beat.key == "Launch/leave");
    expect(
      leave.start,
      Animator.onPressFrame(3.seconds) + 250.ms,
      reason:
          "The exit starts at the 3 second hold of stage a, and its beat a "
          "quarter second later, on the clock of stage a",
    );
    final climb = step.beats.singleWhere((beat) => beat.key == "Launch/a/in");
    expect(
      climb.start,
      Duration.zero,
      reason: "A beat of the stage itself keeps its own start",
    );
  });

  test("without a hold the exit starts when the last stage comes to rest", () {
    final [step] = Playthrough([const _Launch(_climbThenLeave)]).steps(0);
    expect(
      step.beats.singleWhere((beat) => beat.key == "Launch/leave").start,
      step.length + 250.ms,
      reason: "Next is pressed at the rest of stage a, and the exit follows",
    );
  });

  test("the exit is a phase of its own on the last step", () {
    final [step] = Playthrough([
      const _Launch(_climbThenLeave),
    ], overrides: held).steps(0);
    final exit = step.exit;
    expect(exit, isNotNull, reason: "The last step carries the slide's exit");
    expect(
      exit!.start,
      step.length,
      reason: "The exit starts when next is pressed on the last stage",
    );
    expect(
      exit.duration,
      Animator.onFrame(750.ms),
      reason: "The exit plays its wait and its beat",
    );
    expect(
      [for (final beat in exit.beats) beat.key],
      ["Launch/leave"],
      reason: "Only the beats the exit started belong to it",
    );
    expect(
      exit.beats.single.start,
      step.length + 250.ms,
      reason: "Exit beats are timed on the clock of the last stage",
    );
    expect(exit.notes, [
      ScriptNote("Goodbye.", at: step.length + Animator.onFrame(250.ms)),
    ], reason: "An exit note is said on the frame the exit reaches it");
    expect(
      step.notes.last,
      exit.notes.single,
      reason: "The last stage's notes end with what its exit says",
    );
    expect(exit.moves, ["fade"], reason: "The exit lists what it moves");
  });

  test("only the last step has an exit", () {
    final steps = Playthrough([
      _Launch((ref) sync* {
        yield* ref.stage("a", (ref) sync* {});
        yield* ref.stage("b", (ref) sync* {});
      }),
    ]).steps(0);
    expect(
      [for (final step in steps) step.exit != null],
      [false, true],
      reason: "The exit follows the last stage only",
    );
  });
}
