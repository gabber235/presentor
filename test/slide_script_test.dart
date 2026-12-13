import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

final _step = Signal.constant(0, debugLabel: "step");

class _NarratedSlide extends Slide {
  const _NarratedSlide();

  @override
  String get id => "_NarratedSlide";

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("frame_starts_left", (ref) sync* {
      ref
        ..say("A frame starts at the left computer.")
        ..set(_step, 1);
    });

    yield* ref.stage("two", (ref) sync* {});

    yield* ref.stage("switch_reads_mac", (ref) sync* {
      ref.set(_step, 2);
      yield* ref.waitFor(500.ms);
      ref
        ..say("The switch reads the MAC address.")
        ..say("Not the IP address.");
    });
  }
}

class _ScriptedSlide extends Slide {
  _ScriptedSlide(this.generator);

  @override
  String get id => "_ScriptedSlide";

  final AnimationGenerator generator;

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Performer> animation(AnimationRef ref) => generator(ref);
}

void main() {
  test("each stage says which labelled signals it moves", () {
    final packets = Signal.list(3, (_) => 0.0, label: "packet");
    final slide = _ScriptedSlide((ref) sync* {
      yield* ref.stage("one", (ref) sync* {
        ref.set(_step, 1);
      });

      yield* ref.stage("two", (ref) sync* {});

      yield* ref.stage("three", (ref) sync* {
        for (final packet in packets) {
          yield* ref(packet(1.0, 200.ms));
        }
      });
    });

    expect(
      [for (final step in slide.script()) step.moves],
      [
        // The first stage turns the slide's page in, which puts it on stage.
        ["cast", "slide *_opacity", "step"],
        <String>[],
        ["packet_*"],
      ],
      reason:
          "A stage should name the signals that end it with another value, "
          "with numbered signals folded into one family",
    );
  });

  test("each note belongs to the stage in which it is said", () {
    expect(
      [
        for (final step in const _NarratedSlide().script())
          [for (final note in step.notes) note.text],
      ],
      [
        ["A frame starts at the left computer."],
        <String>[],
        ["The switch reads the MAC address.", "Not the IP address."],
      ],
      reason:
          "Notes should be grouped per stage, in the order they are said, "
          "with an empty list for a stage that says nothing",
    );
  });

  test("each step knows how long it animates", () {
    final durations = [
      for (final step in const _NarratedSlide().script())
        step.duration.inMilliseconds,
    ];
    expect(
      durations,
      [0, 0, closeTo(500, 20)],
      reason:
          "A stage should last as long as its script plays before it waits "
          "for the next press",
    );
  });

  test("each note knows when in its step it is said", () {
    final times = [
      for (final note in const _NarratedSlide().script()[2].notes)
        note.at.inMilliseconds,
    ];
    expect(
      times,
      [closeTo(500, 20), closeTo(500, 20)],
      reason:
          "Notes said after a wait within the step should be timed from "
          "the press that started the step",
    );
  });

  test("each step has the time planned for it in its script", () {
    final slide = _ScriptedSlide((ref) sync* {
      yield* ref.stage("one", (ref) sync* {
        ref.plan(30.seconds);
      });
      yield* ref.stage("two", (ref) sync* {});
      yield* ref.stage("three", (ref) sync* {
        ref.plan(1.minutes);
      });
    });
    expect(
      [for (final step in slide.script()) step.planned],
      [30.seconds, null, 1.minutes],
      reason: "A plan should belong to the stage in which the script makes it",
    );
  });

  test("a slide without notes has an empty step for every stage", () {
    expect(
      MockSlide().script(),
      [
        const ScriptStep(
          notes: [],
          duration: Duration.zero,
          moves: ["cast", "slide *_opacity"],
          key: "MockSlide",
        ),
      ],
      reason:
          "A slide without a script still has its first stage, which "
          "turns its page in and is keyed by the slide's id",
    );
  });

  test("going back a stage does not repeat its notes", () {
    final harness = AnimationHarness(const _NarratedSlide().animation)..tick();
    harness.animator
      ..nextStage(harness.ref)
      ..previousStage(harness.ref);
    expect(
      harness.animator.notesAt(0),
      ["A frame starts at the left computer."],
      reason:
          "Replaying the script after going back should not add the "
          "first stage's note a second time",
    );
  });
}
