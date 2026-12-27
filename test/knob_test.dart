import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";

import "_test_helpers.dart";

final _turn = Knob.number("turn", 0.6);
final _pour = Knob.duration("pour", 800.ms);
final _count = Knob.integer("count", 3);

/// Waits [_pour] in its first stage and shows [_turn] and [_count].
class _KnobSlide extends Slide {
  const _KnobSlide();

  @override
  String get id => "_KnobSlide";

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) => Text("${ref.watch(_turn)} ${ref.watch(_count)}"),
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {
      yield wait(ref.read(_pour));
    });
  }
}

final _intro = Signal.constant(true, debugLabel: "intro");

/// Shows [_count] only in its first stage.
class _IntroKnobSlide extends Slide {
  const _IntroKnobSlide();

  @override
  String get id => "_IntroKnobSlide";

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) =>
        Text(ref.watch(_intro) ? "${ref.watch(_count)}" : "later"),
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {});
    yield ref.stage("two", (ref) sync* {
      ref.set(_intro, false);
    });
  }
}

const _deck = Deck(
  title: "Knobs",
  slides: [_KnobSlide()],
  designSize: Size(800, 450),
);

void main() {
  test("a knob has its default until it is set", () {
    expect(
      Signals().read(_turn),
      0.6,
      reason: "A knob that is not set has its default",
    );
    expect(
      Signals(
        overrides: Overrides({StudioSetting.knob.on("turn"): 0.9}),
      ).read(_turn),
      0.9,
      reason: "A knob that is set has the value it is set to",
    );
  });

  test("a duration knob takes milliseconds or written durations", () {
    expect(
      Signals(
        overrides: Overrides({StudioSetting.knob.on("pour"): 1200}),
      ).read(_pour),
      1200.ms,
      reason: "A number sets a duration knob in milliseconds",
    );
    expect(
      Signals(
        overrides: Overrides({StudioSetting.knob.on("pour"): "1.5s"}),
      ).read(_pour),
      1500.ms,
      reason: "A duration knob reads seconds written out",
    );
    expect(
      Signals(
        overrides: Overrides({StudioSetting.knob.on("pour"): "250ms"}),
      ).read(_pour),
      250.ms,
      reason: "A duration knob reads milliseconds written out",
    );
  });

  test("a value that does not fit the knob names the knob", () {
    expect(
      () => Signals(
        overrides: Overrides({StudioSetting.knob.on("count"): "many"}),
      ).read(_count),
      throwsA(
        isA<ArgumentError>().having(
          (error) => error.message,
          "message",
          contains('"count"'),
        ),
      ),
      reason: "The error names the knob whose value does not fit",
    );
  });

  test("resetting a knob brings back the value it was set to", () {
    final harness = AnimationHarness((ref) sync* {});
    final signals = Signals(
      overrides: Overrides({StudioSetting.knob.on("turn"): 0.9}),
    );
    AnimationRef(
        scope: "",
        presentor: harness.ref.presentor,
        signals: signals,
        animator: harness.animator,
      )
      ..set(_turn, 0.1)
      ..reset([_turn]);

    expect(
      signals.read(_turn),
      0.9,
      reason: "Resetting a knob brings back the value it was set to",
    );
  });

  test("a slide's script plays with the knobs it is given", () {
    expect(
      const _KnobSlide()
          .scriptSteps(
            overrides: Overrides({StudioSetting.knob.on("pour"): 2000}),
          )
          .first
          .duration,
      within(distance: 20000, from: 2000.ms, distanceFunction: _apart),
      reason: "The knob sets how long the first stage pours",
    );
  });

  testWidgets("a take shows the slide with its knobs, and lists them", (
    tester,
  ) async {
    final take = await tester.take(
      _deck,
      0,
      overrides: Overrides({StudioSetting.knob.on("turn"): 0.25}),
    );

    expect(
      take.read(_turn),
      0.25,
      reason: "The take shows the slide with the knob it is given",
    );
    expect(
      take.knobSettings.map((knob) => (knob.name, knob.value, knob.fallback)),
      {("turn", 0.25, 0.6), ("pour", 800.ms, 800.ms), ("count", 3, 3)},
      reason: "The take lists every knob with its value and fallback",
    );
  });

  testWidgets("a take remembers knobs read at earlier moments", (tester) async {
    final take = await tester.take(
      const Deck(
        title: "Intro",
        slides: [_IntroKnobSlide()],
        designSize: Size(800, 450),
      ),
      0,
      overrides: Overrides({StudioSetting.knob.on("count"): 5}),
    );
    await take.seek(stage: 1);

    expect(
      take.knobsRead,
      contains("count"),
      reason:
          "A knob only the first stage reads is still a knob the slide reads",
    );
  });
}

num _apart(Duration a, Duration b) => (a - b).abs().inMicroseconds;
