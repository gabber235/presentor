import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/engine.dart";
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

  test("a value the knob does not take leaves it what the code says", () {
    final overrides = Overrides({StudioSetting.knob.on("count"): "many"});
    expect(
      Signals(overrides: overrides).read(_count),
      3,
      reason: "A show should go on with the value of the code",
    );
    expect(
      _count.problemIn(overrides),
      contains("whole number"),
      reason: "A tool should be able to say why the value is not used",
    );
  });

  group("every ready kind", () {
    final player = Knob.text("player", "");
    final points = Knob.integer("points", 0, min: 0);
    final knobs = <Knob<Object>, (Object, Object)>{
      Knob.number("a", 1, max: 9): (2.5, 12),
      Knob.integer("b", 1, min: 0): (4, -1),
      Knob.toggle("c", fallback: false): (true, "yes"),
      Knob.duration("d", 1.seconds): (1500.ms, "soon"),
      Knob.choice("e", "low", {"low": "Low", "high": "High"}): (
        "high",
        "highest",
      ),
      Knob.text("f", "words"): ("more\nwords", 7),
      Knob.color("g", const Color(0xFF102030)): (
        const Color(0x80405060),
        "blueish",
      ),
      Knob.position("h", Offset.zero): (const Offset(3, 4.5), {"x": 3}),
      Knob.box("i", const Rect.fromLTWH(0, 0, 10, 10)): (
        const Rect.fromLTWH(1, 2, 30, 40),
        {"x": 1, "y": 2, "width": -3, "height": 4},
      ),
      Knob.rows("j", [player, points], const []): (
        [
          KnobValues({player: "Blue", points: 3}),
        ],
        "Blue",
      ),
    };
    for (final MapEntry(key: knob, value: (value, wrong)) in knobs.entries) {
      test("saves and loads a ${knob.kind.runtimeType}", () {
        Overrides having(Object saved) => Overrides.fromJson(
          Overrides({StudioSetting.knob.on(knob.name): saved}).toJson(),
        );
        expect(
          knob.valueIn(having(knob.kind.save(value))),
          value,
          reason: "What is saved should come back from the file the same",
        );
        expect(
          knob.valueIn(having(wrong)),
          knob.fallback,
          reason: "$wrong should fall back to the code",
        );
        expect(
          knob.problemIn(having(wrong)),
          isNotNull,
          reason: "A tool should be able to say why $wrong is not used",
        );
      });
    }
  });

  test("values take a whole number for any number, and no other type", () {
    final values = KnobValues().having(_turn, 2);
    expect(values.read(_turn), 2.0, reason: "A talk writes 2 as easily as 2.0");
    expect(
      () => values.having<Object>(_count, "many"),
      throwsArgumentError,
      reason: "The mistake should show where it is made",
    );
  });

  test("a row that lost a field in the code keeps the others", () {
    final player = Knob.text("player", "");
    final points = Knob.integer("points", 0);
    final scores = Knob.rows("scores", [player, points], const []);
    final rows = scores.valueIn(
      Overrides({
        StudioSetting.knob.on("scores"): [
          {"player": "Blue", "colour": "blue"},
        ],
      }),
    );
    expect(
      (rows.single.read(player), rows.single.read(points)),
      ("Blue", 0),
      reason: "The names should not be lost with a field the talk renamed",
    );
  });

  test("a value the code cannot give fails where the knob is made", () {
    expect(
      () => Knob.integer("count", 9, max: 5),
      throwsArgumentError,
      reason: "A fallback outside the limits is a mistake in the code",
    );
    expect(
      () => Knob.choice("side", "up", {"left": "Left"}),
      throwsArgumentError,
      reason: "A fallback that is no choice is a mistake in the code",
    );
  });

  test("a changed knob reaches signals that run, but not a moved one", () {
    final signals = Signals()
      ..read(_turn)
      ..read(_count);
    final harness = AnimationHarness((ref) sync* {});
    harness.ref.set(_turn, 0.1);
    harness.read(_count);
    final changed = Overrides({
      StudioSetting.knob.on("turn"): 0.9,
      StudioSetting.knob.on("count"): 8,
    });
    signals.giveKnobs(changed);
    harness.signals.giveKnobs(changed);
    expect(
      (signals.read(_turn), signals.read(_count)),
      (0.9, 8),
      reason: "A slide on screen should follow while a knob is changed",
    );
    expect(
      (harness.read(_turn), harness.read(_count)),
      (0.1, 8),
      reason: "What an animation moved should stay where it moved it",
    );
  });

  test("resetting a knob brings back the value it was set to", () {
    final harness = AnimationHarness(
      (ref) sync* {},
      overrides: Overrides({StudioSetting.knob.on("turn"): 0.9}),
    );
    harness.ref
      ..set(_turn, 0.1)
      ..reset([_turn]);

    expect(
      harness.read(_turn),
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
