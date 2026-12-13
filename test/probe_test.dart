import "dart:convert";

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";

final _progress = Signal.constant(0.0, debugLabel: "progress");
final _lit = Signal.constant(false, debugLabel: "lit");
final _pulse = Signal.constant(0.0, debugLabel: "pulse");
final _marker = Signal.constant(0, debugLabel: "marker");
final _unnamed = Signal.constant(0.0);

/// Fills [_progress] in its first stage; lights [_lit] half a second into
/// its second stage and then keeps [_pulse] going in the background, while
/// [_marker] is never touched.
class _ProbedSlide extends Slide {
  const _ProbedSlide();

  @override
  String get id => "_ProbedSlide";

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) => Text(
      "${ref.watch(_progress)} ${ref.watch(_lit)} ${ref.watch(_pulse)} "
      "${ref.watch(_marker)} ${ref.watch(_unnamed)}",
    ),
  );

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {
      yield* ref(_progress(1.0, 1.seconds, curve: Curves.linear));
      ref.set(_unnamed, 1.0);
    });
    yield* ref.stage("two", (ref) sync* {
      yield* ref.waitFor(500.ms);
      ref.set(_lit, true);
      yield ref.loopScript("pulse", (ref) sync* {
        yield* ref(_pulse(1.0, 200.ms));
        yield* ref(_pulse(0.0, 200.ms));
      });
    });
  }
}

final _glow = Signal.constant(0.0, debugLabel: "glow");

/// Starts [_glow] pulsing in the background of its first stage, which keeps
/// pulsing through the two stages after it.
class _GlowingSlide extends Slide {
  const _GlowingSlide();

  @override
  String get id => "_GlowingSlide";

  @override
  Widget build(BuildContext context) =>
      ConsumerBuilder(builder: (context, ref) => Text("${ref.watch(_glow)}"));

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {
      yield ref.loopScript("glow", (ref) sync* {
        yield* ref(_glow(1.0, 300.ms));
        yield* ref(_glow(0.0, 300.ms));
      });
      yield* ref.waitFor(200.ms);
    });
    yield* ref.stage("two", (ref) sync* {
      yield* ref.waitFor(200.ms);
    });
    yield* ref.stage("three", (ref) sync* {
      yield* ref.waitFor(200.ms);
    });
  }
}

final _corners = [
  for (var corner = 1; corner <= 4; corner++)
    Signal.constant(0, debugLabel: "corner_$corner"),
];

/// Sets the first two [_corners] without animating at the start of its
/// second stage, which the slide does not show before, while the last two
/// keep their value throughout.
class _CornerSlide extends Slide {
  const _CornerSlide();

  @override
  String get id => "_CornerSlide";

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) =>
        Text("${ref.watch(_corners[2])} ${ref.watch(_corners[3])}"),
  );

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {
      yield* ref.waitFor(300.ms);
    });
    yield* ref.stage("two", (ref) sync* {
      ref
        ..set(_corners[0], 1)
        ..set(_corners[1], 1);
      yield* ref.waitFor(200.ms);
    });
  }
}

const _deck = Deck(
  title: "Probes",
  slides: [_ProbedSlide(), _CornerSlide()],
  designSize: Size(800, 450),
);

void main() {
  testWidgets("reads every named signal at the moment shown", (tester) async {
    final take = await tester.take(_deck, 0);
    await take.seek(stage: 0, time: 500.ms);

    final values = take.values;
    expect(values["progress"], closeTo(0.5, 0.02));
    expect(values["lit"], false);
    expect(
      values.keys,
      isNot(contains(null)),
      reason:
          "Signals without a name cannot be told apart, so they are left out",
    );
  });

  testWidgets("seeking on in steps off the frame grid shows what a fresh "
      "seek shows", (tester) async {
    // Every 300 ms is off the frame grid, where a take rounds to the
    // nearest frame so it can play on from the moment shown.
    final moments = [for (var ms = 0; ms <= 2100; ms += 300) ms.ms];
    final take = await tester.take(_deck, 0);
    final onward = <Map<String, Object?>>[];
    for (final time in moments) {
      await take.seek(stage: 1, time: time);
      expect(take.time, Animator.onFrame(time));
      onward.add(take.values);
    }
    for (final (index, time) in moments.indexed) {
      final fresh = await tester.take(_deck, 0);
      await fresh.seek(stage: 1, time: time);
      expect(fresh.values, onward[index], reason: "at $time");
    }
  });

  testWidgets("traces each stage's signals over time", (tester) async {
    final take = await tester.take(_deck, 0);

    final timeline = await take.timeline();

    expect(timeline.stages, hasLength(2));
    final first = timeline.stages[0];
    expect(
      first.rest,
      StageRest.holds,
      reason: "Nothing moves once the first stage has animated",
    );
    expect(first.traces["progress"]!.first, 0.0);
    expect(first.traces["progress"]!.last, closeTo(1.0, 0.001));

    final second = timeline.stages[1];
    expect(
      second.rest,
      StageRest.movesOn,
      reason: "The pulse keeps playing while the stage waits for the press",
    );
    final lit = second.traces["lit"]!;
    expect(
      lit.changes.single.time.inMilliseconds,
      inInclusiveRange(450, 550),
      reason: "A switch should say when it happened",
    );
    expect(
      timeline.unchanged,
      contains("marker"),
      reason: "A signal nothing ever changes is worth knowing about",
    );
    expect(timeline.unchanged, isNot(contains("progress")));
  });

  testWidgets("prints a timeline an agent can read", (tester) async {
    final take = await tester.take(_deck, 0);

    final text = (await take.timeline()).toText();

    expect(text, contains("progress"));
    expect(text, contains("0 -> 1"));
    expect(text, contains("moves on"));
    expect(text, contains("never changes: marker"));
    expect(
      text,
      contains("stage 1  animates 1.00s, looked at 2.00s more, then holds"),
      reason:
          "Stages read from 1, and each says how long it animates and how "
          "long past that it was looked at",
    );
    expect(text, isNot(contains("stage 0")));
  });

  testWidgets("counts the slide's animation and its changes", (tester) async {
    final take = await tester.take(_deck, 0);

    final timeline = await take.timeline();

    final text = timeline.toText();
    expect(
      text.split("\n").first,
      matches(RegExp(r"^animates 1\.5\ds in 2 stages, \d+ changes$")),
      reason: "The report should open with the slide's totals",
    );
    expect(
      RegExp(r"progress .*, (\d+) changes").firstMatch(text)?[1],
      "${timeline.stages.first.traces["progress"]!.changes.length}",
    );
    final json = timeline.toJson();
    expect(json["ms"], closeTo(1500, 20));
    expect(json["changes"], timeline.changes);
    final stages = json["stages"]! as List<Object?>;
    expect(
      [for (final stage in stages) (stage! as Map<String, Object?>)["stage"]],
      [1, 2],
      reason: "Stages read from 1 in JSON too, as a Moment does",
    );
    final progress =
        ((stages.first! as Map<String, Object?>)["signals"]!
            as Map<String, Object?>)["progress"]!;
    expect((progress as Map<String, Object?>)["count"], greaterThan(4));
  });

  testWidgets("sees a signal set between stages", (tester) async {
    final take = await tester.take(_deck, 1);

    final timeline = await take.timeline(hold: 200.ms);

    expect(
      timeline.unchanged,
      isNot(contains("corner_1")),
      reason: "A signal set at the start of a stage changes, if instantly",
    );
    final text = timeline.toText();
    expect(
      text,
      contains(
        RegExp(r"stage 2 .*\n.*corner_\* +2 signals, set 0 -> 1 at start"),
      ),
      reason: "The stage should show what it set when it began",
    );
    expect(
      text,
      contains("never changes: corner_* (2 of 4: 3-4)"),
      reason: "A family that changes in part should name what never does",
    );
  });

  test("wraps a long list of signals that never change", () {
    final names = [
      for (final first in "abcdef".split(""))
        for (final second in "abcdef".split("")) "signal_$first$second",
    ];
    final timeline = Timeline([
      StageTrace(
        stage: 0,
        duration: Duration.zero,
        hold: Duration.zero,
        rest: StageRest.holds,
        traces: {
          for (final name in names)
            name: Trace(name, [const Sample(Duration.zero, 0)], before: 0),
        },
      ),
    ]);

    final text = timeline.toText();

    expect(
      text.split("\n").map((line) => line.length),
      everyElement(lessThanOrEqualTo(100)),
      reason: "A long list should wrap instead of running on",
    );
    expect(text, contains("signal_ff"), reason: "Wrapping loses no name");
  });

  testWidgets("one stage alone reads as it does in the whole timeline", (
    tester,
  ) async {
    final deck = Deck(
      title: "Glow",
      slides: const [_GlowingSlide()],
      designSize: const Size(800, 450),
    );
    final whole = await (await tester.take(deck, 0)).timeline();
    final alone = await (await tester.take(deck, 0)).timeline(stages: [1]);

    expect(
      alone.stages.single.toJson(),
      whole.stages[1].toJson(),
      reason:
          "A loop still pulsing from the stage before should not look like "
          "a jump at the start of the stage traced alone",
    );
  });

  testWidgets("writes a number that is not finite as text in JSON", (
    tester,
  ) async {
    const deck = Deck(
      title: "Never",
      slides: [_NeverSlide()],
      designSize: Size(800, 450),
    );

    final timeline = await (await tester.take(deck, 0)).timeline();

    final never =
        ((timeline.toJson()["stages"]! as List<Object?>).single!
                as Map<String, Object?>)["signals"]!
            as Map<String, Object?>;
    expect(
      (never["never"]! as Map<String, Object?>)["before"],
      "-Infinity",
      reason: "JSON has no infinity, so the report should name it",
    );
    expect(() => jsonEncode(timeline.toJson()), returnsNormally);
  });
}

final _never = Signal.constant(double.negativeInfinity, debugLabel: "never");

/// Sets [_never], which starts at a time that never was, to a real time.
class _NeverSlide extends Slide {
  const _NeverSlide();

  @override
  String get id => "_NeverSlide";

  @override
  Widget build(BuildContext context) =>
      ConsumerBuilder(builder: (context, ref) => Text("${ref.watch(_never)}"));

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {
      yield* ref.waitFor(100.ms);
      ref.set(_never, 1.0);
    });
  }
}
