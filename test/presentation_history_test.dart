import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/quiz.dart";

final _answerShown = Signal.constant(0.0, debugLabel: "answer shown");

/// A question whose photo shows at once and whose answer waits for its
/// second step.
class _Question extends Slide {
  const _Question(this.id, {this.revision});

  @override
  final String id;
  final int? revision;

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("photo", (ref) sync* {
      ref.set(_answerShown, 0.0);
    });
    yield ref.stage("answer", (ref) sync* {
      ref.set(_answerShown, 1.0);
    });
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Disclosure(
        id: "$id/photo",
        child: Secret(child: Text("$id photo")),
      ),
      SignaledOpacity(
        signal: _answerShown,
        child: Disclosure(
          id: "$id/answer",
          revision: revision,
          child: Secret(child: Text("$id answer")),
        ),
      ),
      Secret(child: Text("$id unnamed")),
    ],
  );
}

final _face = BoxActor(
  "face",
  const Place.align(Alignment.center),
  (context) => const Disclosure(
    id: "face",
    child: Secret(
      child: SizedBox(width: 200, height: 100, child: Text("the face")),
    ),
  ),
);

/// A slide whose actor comes on stage at its second step.
class _Cast extends Slide {
  const _Cast();

  @override
  String get id => "cast";

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("empty", (ref) sync* {});
    yield ref.stage("face", (ref) sync* {
      yield _face.fadeIn(duration: 400.ms);
    });
  }
}

const _questions = [_Question("q1"), _Question("q2"), _Question("q3")];

extension on WidgetTester {
  Future<void> present([List<Slide> slides = _questions]) async {
    view
      ..physicalSize = const Size(1440, 900)
      ..devicePixelRatio = 1;
    addTearDown(view.reset);
    await pumpWidget(
      MaterialApp(
        home: Presentation(
          slides: slides,
          secrets: true,
          positionMemory: PositionMemory.none,
          extensions: [Quiz(players: const [], memory: ScoreMemory.none)],
        ),
      ),
    );
    await settle();
  }

  Future<void> settle() async {
    for (var frame = 0; frame < 4; frame++) {
      await pump(16.ms);
    }
  }

  Future<void> pressKey(LogicalKeyboardKey key, {bool shift = false}) async {
    if (shift) await sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await sendKeyEvent(key);
    if (shift) await sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await settle();
  }

  Future<void> reveal() async {
    await pressKey(LogicalKeyboardKey.keyH, shift: true);
    await pressKey(LogicalKeyboardKey.keyH, shift: true);
  }

  Future<void> next() => pressKey(LogicalKeyboardKey.arrowRight);

  Future<void> toggleOverview() async {
    await pressKey(LogicalKeyboardKey.keyO);
    await pump(1.seconds);
  }

  /// Which of [texts] the overview shows uncovered.
  Set<String> uncovered(Iterable<String> texts) => {
    for (final text in texts)
      if (!SecretMode.hiddenOf(
        element(
          find.descendant(
            of: find.byType(SlidePicture),
            matching: find.text(text),
          ),
        ),
      ))
        text,
  };
}

const _all = [
  "q1 photo",
  "q1 answer",
  "q1 unnamed",
  "q2 photo",
  "q2 answer",
  "q3 photo",
  "q3 answer",
];

void main() {
  testWidgets("the overview shows only what the audience has seen", (
    tester,
  ) async {
    await tester.present();
    await tester.reveal();
    await tester.next();
    await tester.pressKey(LogicalKeyboardKey.digit3);
    await tester.pressKey(LogicalKeyboardKey.enter);
    await tester.toggleOverview();

    expect(
      tester.uncovered(_all),
      equals({"q1 photo", "q1 answer", "q3 photo"}),
      reason:
          "a finished question should show, a skipped one stay covered and "
          "an unfinished one show its photo",
    );
  });

  testWidgets("hiding the secrets again covers what was seen", (tester) async {
    await tester.present();
    await tester.reveal();
    await tester.pressKey(LogicalKeyboardKey.keyH, shift: true);
    await tester.toggleOverview();

    expect(
      tester.uncovered(_all),
      isEmpty,
      reason: "the lock should win over everything seen before",
    );
    await tester.toggleOverview();
    await tester.next();
    await tester.reveal();
    await tester.toggleOverview();
    expect(
      tester.uncovered(_all),
      equals({"q1 photo", "q1 answer"}),
      reason: "a reveal should bring back what was seen",
    );
  });

  testWidgets("running through hidden secrets presents nothing", (
    tester,
  ) async {
    await tester.present();
    await tester.next();
    await tester.next();
    await tester.next();
    await tester.next();
    await tester.reveal();
    await tester.toggleOverview();

    expect(
      tester.uncovered(_all),
      equals({"q3 photo"}),
      reason: "only what is on screen since the reveal has been seen",
    );
  });

  testWidgets("a blank screen presents nothing until it lifts", (tester) async {
    await tester.present();
    final history = PresentationHistory.maybeOf(
      tester.element(find.text("q1 photo")),
    )!;
    await tester.pressKey(LogicalKeyboardKey.keyB);
    Actions.invoke(
      tester.element(find.text("q1 photo")),
      const ToggleSecrets(),
    );
    await tester.pump();
    Actions.invoke(
      tester.element(find.text("q1 photo")),
      const ToggleSecrets(),
    );
    await tester.settle();
    expect(
      history.wasPresented("q1/photo"),
      isFalse,
      reason: "nobody sees a photo behind a black screen",
    );

    await tester.pressKey(LogicalKeyboardKey.keyX);
    expect(
      history.wasPresented("q1/photo"),
      isTrue,
      reason: "the photo shows once the screen lifts",
    );
  });

  testWidgets("a review presents nothing that was skipped", (tester) async {
    await tester.present();
    await tester.next();
    await tester.next();
    await tester.reveal();
    await tester.pressKey(LogicalKeyboardKey.arrowLeft);
    final history = PresentationHistory.maybeOf(
      tester.element(find.text("q1 answer")),
    )!;

    expect(
      history.wasPresented("q1/answer"),
      isFalse,
      reason: "looking back should not count as presenting the answer",
    );
    expect(
      history.wasPresented("q2/photo"),
      isTrue,
      reason: "the live slide was seen before going back",
    );
  });

  testWidgets("another revision has to be presented again", (tester) async {
    await tester.present(const [_Question("q1", revision: 1)]);
    await tester.reveal();
    await tester.next();
    final history = PresentationHistory.maybeOf(
      tester.element(find.text("q1 answer")),
    )!;

    expect(
      history.wasPresented("q1/answer", revision: 1),
      isTrue,
      reason: "the revision on screen was seen",
    );
    expect(
      history.wasPresented("q1/answer", revision: 2),
      isFalse,
      reason: "a changed answer was not",
    );
  });

  testWidgets("an actor counts once it has faded in", (tester) async {
    await tester.present(const [_Cast()]);
    await tester.reveal();
    final history = PresentationHistory.maybeOf(
      tester.element(find.byType(PresentedSlides)),
    )!;
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.settle();
    expect(
      history.wasPresented("face"),
      isFalse,
      reason: "the first faint frames give nothing to see",
    );

    await tester.pump(300.ms);
    await tester.pump(300.ms);
    expect(
      history.wasPresented("face"),
      isTrue,
      reason: "the actor stands on the audience's screen",
    );
  });
}
