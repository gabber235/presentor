import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";

import "lint_slides.dart";

/// Shows [children] on a page that slides in over the page before it.
class _TurnIn extends Slide {
  const _TurnIn(this.children);

  @override
  String get id => "_TurnIn";

  final List<Widget> children;

  @override
  bool get hasFooter => false;

  @override
  Widget build(BuildContext context) => Stack(children: children);

  @override
  Turn turn(AnimationRef ref) => const Turn.slide();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {});
  }
}

final _left = Signal.constant(-400.0, debugLabel: "left");

/// Slides a label in from beyond the left edge in its first stage.
class _SlideIn extends Slide {
  const _SlideIn();

  @override
  String get id => "_SlideIn";

  @override
  bool get hasFooter => false;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      ConsumerBuilder(
        builder: (context, ref) => Positioned(
          left: ref.watch(_left),
          top: 100,
          child: const Text("Arrives", style: TextStyle(fontSize: 40)),
        ),
      ),
    ],
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {
      yield _left(100.0, 1.seconds);
    });
  }
}

final _passing = Signal.constant(0.0, debugLabel: "passing");

/// A packet that keeps flying past a label while the stage rests.
class _FlyingPast extends Slide {
  const _FlyingPast();

  @override
  String get id => "_FlyingPast";

  @override
  bool get hasFooter => false;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      const Positioned(
        left: 20,
        top: 100,
        child: Text("Switch", style: TextStyle(fontSize: 40)),
      ),
      ConsumerBuilder(
        builder: (context, ref) => Positioned(
          left: ref.watch(_passing),
          top: 100,
          child: const DecoratedBox(
            decoration: BoxDecoration(color: Color(0xFF1E88E5)),
            child: SizedBox(width: 60, height: 60),
          ),
        ),
      ),
    ],
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {
      // Over the label at every whole second, where the stage is looked at.
      yield fork(
        ref.loop(
          "pass",
          (_) => [_passing(800.0, 1.seconds, from: 30, curve: Curves.linear)],
        ),
      );
    });
  }
}

/// Where the hub of [_Flood] sends its letters from.
const _hub = Place.rect(Rect.fromLTWH(900, 500, 60, 60));

/// The letters a hub floods out, as actors that all start on the hub.
final _floodLetters = [
  for (var index = 0; index < 6; index++)
    BoxActor(
      "flood $index",
      _hub,
      (context) => const Text("A", style: TextStyle(fontSize: 40)),
    ),
];

/// A stage that rests at once while a hub floods its letters out to every
/// side and back, round after round, as a broadcast storm does next to a
/// resting network; beside it two labels cover each other and stand still.
///
/// Each round takes a second, so at every whole second, where the stage is
/// looked at, the letters are all on the hub, on top of each other.
class _Flood extends Slide {
  const _Flood();

  @override
  String get id => "_Flood";

  @override
  bool get hasFooter => false;

  @override
  Widget build(BuildContext context) => const Stack(
    children: [
      Positioned(
        left: 100,
        top: 100,
        child: Text("Still", style: TextStyle(fontSize: 40)),
      ),
      Positioned(
        left: 120,
        top: 110,
        child: Text("Cover", style: TextStyle(fontSize: 40)),
      ),
    ],
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {
      yield [
        for (final letter in _floodLetters)
          letter.fadeIn(duration: Duration.zero),
      ].all();
      yield fork(
        ref.loop(
          "flood",
          (_) => [
            [
              for (final (index, letter) in _floodLetters.indexed)
                [
                  letter.to(
                    _hub.shift(Offset.fromDirection(index * 1.0, 300)),
                    500.ms,
                  ),
                  letter.to(_hub, 500.ms),
                ].sequence(),
            ].all(),
          ],
        ),
      );
    });
  }
}

final _width = Signal.constant(200.0, debugLabel: "width");

/// A heading whose row widens until its text fits in the first stage, so
/// it overflows only while the stage animates.
class _Widening extends Slide {
  const _Widening();

  @override
  String get id => "_Widening";

  @override
  bool get hasFooter => false;

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) => Stack(children: [heading(ref.watch(_width))]),
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {
      yield _width(1200.0, 1.seconds);
    });
  }
}

final _drift = Signal.constant(100.0, debugLabel: "drift");

/// A heading too wide for its row that keeps drifting to and fro while
/// the stage rests, so it overflows while it moves.
class _DriftingOverflow extends Slide {
  const _DriftingOverflow();

  @override
  String get id => "_DriftingOverflow";

  @override
  bool get hasFooter => false;

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) => Stack(
      children: [
        Positioned(
          left: ref.watch(_drift),
          top: 100,
          width: 200,
          child: const Inspect(
            name: "heading",
            child: Row(
              children: [
                Text("Too wide for its row", style: TextStyle(fontSize: 40)),
              ],
            ),
          ),
        ),
      ],
    ),
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {
      yield fork(
        ref.loop(
          "drift",
          (_) => [_drift(400.0, 700.ms, from: 100, curve: Curves.linear)],
        ),
      );
    });
  }
}

final _shown = Signal.constant(0.0, debugLabel: "shown");

/// A grey label that fades in over a second, so halfway it is too faint.
class _FadeIn extends Slide {
  const _FadeIn();

  @override
  String get id => "_FadeIn";

  @override
  bool get hasFooter => false;

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) => Stack(
      children: [
        Positioned(
          left: 100,
          top: 100,
          child: Opacity(
            opacity: ref.watch(_shown),
            child: const Text(
              "Appears",
              style: TextStyle(fontSize: 40, color: Color(0xFF555555)),
            ),
          ),
        ),
      ],
    ),
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {
      yield _shown(1.0, 1.seconds, curve: Curves.linear);
    });
  }
}

final _across = Signal.constant(0.0, debugLabel: "across");

/// A box that crosses a label once while the stage animates and rests
/// clear of it.
class _Crossing extends Slide {
  const _Crossing();

  @override
  String get id => "_Crossing";

  @override
  bool get hasFooter => false;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      const Positioned(
        left: 400,
        top: 100,
        child: Text("Switch", style: TextStyle(fontSize: 40)),
      ),
      ConsumerBuilder(
        builder: (context, ref) => Positioned(
          left: ref.watch(_across),
          top: 100,
          child: const DecoratedBox(
            decoration: BoxDecoration(color: Color(0xFF1E88E5)),
            child: SizedBox(width: 60, height: 60),
          ),
        ),
      ),
    ],
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {
      yield _across(1200.0, 1.seconds, curve: Curves.linear);
    });
  }
}

final _queued = Signal.constant(2, debugLabel: "queued");

/// A queue of white numbers on yellow packets that grows by one each stage.
class _GrowingQueue extends Slide {
  const _GrowingQueue();

  @override
  String get id => "_GrowingQueue";

  @override
  bool get hasFooter => false;

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) => Stack(
      children: [
        for (var index = 0; index < ref.watch(_queued); index++)
          Positioned(
            left: 100.0 + index * 120,
            top: 100,
            child: Container(
              width: 100,
              height: 100,
              alignment: Alignment.center,
              color: const Color(0xFFFFD54F),
              child: Text(
                "${index + 1}",
                style: const TextStyle(fontSize: 40, color: Color(0xFFFFFFFF)),
              ),
            ),
          ),
      ],
    ),
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {});
    yield ref.stage("two", (ref) sync* {
      ref.set(_queued, 3);
    });
  }
}

void main() {
  testWidgets("reports a row that overflows only while a stage animates", (
    tester,
  ) async {
    final take = await tester.takeOf(const _Widening());

    final atRest = await take.lint();
    final during = await take.lint(during: true);

    expect(atRest.of("overflow"), isEmpty, reason: "It fits once widened");
    final overflow = during.of("overflow").single;
    expect(overflow.moment!.time < 1.seconds, isTrue);
    expect(overflow.message, contains('"heading"'));
  });

  testWidgets("reports a row that overflows while it keeps moving at rest", (
    tester,
  ) async {
    final take = await tester.takeOf(const _DriftingOverflow());

    final atRest = await take.lint();

    expect(
      atRest.of("overflow"),
      isNotEmpty,
      reason: "A box its content overflows is broken whether it moves or not",
    );
  });

  testWidgets("does not report a label that is too faint while it fades in", (
    tester,
  ) async {
    final take = await tester.takeOf(const _FadeIn());
    await take.seek(stage: 0, time: 400.ms);
    expect(
      take.frame().lint().rules,
      contains("contrast"),
      reason: "Halfway the fade the label is too faint to read",
    );

    final during = await take.lint(during: true);

    expect(during, isEmpty, reason: "Fading is what a fade does");
  });

  testWidgets("does not report a box that crosses a label on its way", (
    tester,
  ) async {
    final take = await tester.takeOf(const _Crossing());
    await take.seek(stage: 0, time: 350.ms);
    expect(
      take.frame().lint().rules,
      contains("overlap"),
      reason: "On its way the box covers the label",
    );

    final during = await take.lint(during: true);

    expect(during, isEmpty, reason: "Things pass each other while they move");
  });

  testWidgets("checks each stage once it has animated", (tester) async {
    final take = await tester.takeOf(const _SlideIn());

    final findings = await take.lint();

    expect(
      findings,
      isEmpty,
      reason:
          "Text that is cut off only while it slides in should not be "
          "reported, since the stage rests with it in view",
    );
  });

  testWidgets("checks only the stages asked for", (tester) async {
    final take = await tester.takeOf(const _Widening());

    final later = await take.lint(during: true, stages: const [1, 9]);

    expect(
      later.rules,
      isNot(contains("overflow")),
      reason: "The heading overflows only in the first stage",
    );
  });

  testWidgets("reports a problem once while its family changes", (
    tester,
  ) async {
    final take = await tester.takeOf(const _GrowingQueue());

    final findings = await take.lint();

    expect(
      findings.of("contrast").single.moment?.stage,
      0,
      reason:
          "A queue that gains a packet in the next stage is the same "
          "problem, reported where it is first seen",
    );
  });

  testWidgets("does not report what flies past at rest", (tester) async {
    final take = await tester.takeOf(const _FlyingPast());

    final atRest = await take.lint();
    final during = await take.lint(during: true);

    expect(
      atRest.of("overlap"),
      isEmpty,
      reason: "A packet of a loop that crosses a label at rest is motion",
    );
    expect(
      during.of("overlap"),
      isEmpty,
      reason: "Looking while the stage animates too does not make it wrong",
    );
  });

  testWidgets("at rest judges a still overlap, but not a flood that loops "
      "next to it", (tester) async {
    final take = await tester.takeOf(const _Flood());

    final atRest = await take.lint();
    final during = await take.lint(during: true);

    bool ofTheFlood(LintFinding finding) =>
        finding.shapes.any((shape) => shape.label == "A");
    expect(
      atRest.of("overlap").where(ofTheFlood),
      isEmpty,
      reason:
          "Letters that a loop floods out cover each other on the hub only "
          "on their way: that is motion",
    );
    expect(
      atRest.of("overlap").where((finding) => !ofTheFlood(finding)),
      isNotEmpty,
      reason: "Two labels that cover each other and stand still are judged",
    );
    expect(
      during.of("overlap").where(ofTheFlood),
      isEmpty,
      reason: "Looking while the stage animates too does not make it wrong",
    );
  });

  group("during a page turn", () {
    const leaving = Still([
      Positioned(
        left: 100,
        top: 100,
        child: Text("Leaving", style: TextStyle(fontSize: 40)),
      ),
      Positioned(left: 600, top: 100, width: 300, height: 100, child: box),
    ]);

    /// The findings of the frame halfway the turn to [coming].
    Future<List<LintFinding>> turnTo(
      WidgetTester tester,
      _TurnIn coming,
    ) async {
      final take = await tester.take(
        Deck(
          title: "Lint",
          slides: [leaving, coming],
          designSize: const Size(1920, 1080),
        ),
        1,
      );
      await take.seek(stage: 0, time: 300.ms);
      return take.frame().lint();
    }

    testWidgets("never judges the page that leaves against the one that "
        "comes", (tester) async {
      final findings = await turnTo(
        tester,
        const _TurnIn([
          Positioned(left: 120, top: 90, width: 300, height: 100, child: box),
          Positioned(
            left: 620,
            top: 110,
            child: Text("Coming", style: TextStyle(fontSize: 40)),
          ),
        ]),
      );

      expect(
        findings,
        isEmpty,
        reason:
            "Each page is fine on its own; that they cross while the deck "
            "turns is the turn",
      );
    });

    testWidgets("still reports an overlap on the page that comes", (
      tester,
    ) async {
      final findings = await turnTo(
        tester,
        const _TurnIn([
          Positioned(
            left: 1100,
            top: 100,
            child: Text("Covered label", style: TextStyle(fontSize: 40)),
          ),
          Positioned(left: 1200, top: 80, width: 300, height: 100, child: box),
        ]),
      );

      expect(
        findings.where(
          (finding) =>
              finding.rule == "overlap" &&
              finding.message.contains('"Covered label"'),
        ),
        hasLength(1),
        reason: "A page is still judged on its own while it turns in",
      );
    });
  });

  testWidgets("does not report text cut off while it slides in", (
    tester,
  ) async {
    final take = await tester.takeOf(const _SlideIn());
    await take.seek(stage: 0, time: 500.ms);
    expect(
      take.frame().lint().rules,
      contains("cut"),
      reason: "On its way in the canvas edge cuts the label",
    );

    final findings = await take.lint(during: true);

    expect(
      findings,
      isEmpty,
      reason: "Text that slides in from beyond the edge is cut on purpose",
    );
  });
}
