import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/quiz.dart";

const _red = Player("Red", color: Color(0xFFFF0000));
const _metadata = #testMetadata;

class _Page extends Slide with QuestionSlide {
  const _Page({this.landing = nothing});

  final Script landing;

  @override
  String get id => "page";

  @override
  Question get question => Question(points: 2, landing: landing);

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("ask", (ref) => const []);
  }

  @override
  Object? information(Object key) =>
      key == _metadata ? "kept" : super.information(key);

  @override
  Widget build(BuildContext context) => const SizedBox();
}

class _Controls extends PresentationExtension {
  _Controls(this.pressed);

  final VoidCallback pressed;

  @override
  Widget build(
    BuildContext context, {
    required Presentor presentor,
    required String? title,
    required Widget child,
  }) => PresentationContributions(
    onKey: (event) {
      if (event.logicalKey != LogicalKeyboardKey.keyG) return false;
      pressed();
      return true;
    },
    overlay: const SizedBox(key: ValueKey("custom-overlay")),
    child: child,
  );
}

void main() {
  testWidgets("a plain deck has no quiz scope or digit interception", (
    tester,
  ) async {
    const deck = Deck(title: "Plain", slides: [_Page()]);
    await tester.pumpWidget(MaterialApp(home: Builder(builder: deck.build)));
    expect(
      find.byType(ScoresScope),
      findsNothing,
      reason: "questions are metadata until the quiz extension is installed",
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await tester.pump();
    expect(
      find.byKey(const ValueKey("slide_number")),
      findsOneWidget,
      reason:
          "the ordinary host keeps slide numbering on a slide with optional metadata",
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets("quiz and independent input contributions compose", (
    tester,
  ) async {
    var pressed = 0;
    final deck = Deck(
      title: "Quiz",
      slides: const [_Page()],
      extensions: [
        const Quiz(players: [_red], memory: ScoreMemory.none),
        _Controls(() => pressed++),
      ],
    );
    await tester.pumpWidget(MaterialApp(home: Builder(builder: deck.build)));
    await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await tester.pump();
    final context = tester.element(find.byType(PresentationView));
    expect(
      pressed,
      1,
      reason: "a separate extension should receive its own key",
    );
    expect(
      Scores.of(context).totalOf(_red),
      2,
      reason:
          "the quiz extension should receive scoring digits in the same shell",
    );
    expect(
      find.byKey(const ValueKey("custom-overlay")),
      findsOneWidget,
      reason:
          "the independent overlay should stay mounted beside quiz celebrations",
    );
    await tester.pumpWidget(const SizedBox());
  });

  test("changing a slide id preserves quiz and other extension metadata", () {
    final slide = const _Page().withId("renamed");
    expect(
      slide.question?.points,
      2,
      reason: "the question should survive navigation renaming",
    );
    expect(
      slide.information(_metadata),
      "kept",
      reason: "other extension metadata should survive too",
    );
    expect(
      Quiz.of(const Deck(title: "Plain", slides: [])),
      isNull,
      reason: "quiz configuration should be absent from an ordinary deck",
    );
  });

  test("a single player award is discoverable before the first live input", () {
    const sound = SoundTrack("bell", pitchSpread: 30);
    const quiz = Quiz(players: [_red], memory: ScoreMemory.none);
    final deck = Deck(
      title: "Solo",
      extensions: const [quiz],
      slides: [_Page(landing: cue(sound))],
    );
    expect(
      quiz.liveEffects(deck),
      [sound],
      reason:
          "the build should prepare live award sounds even for a single player",
    );
    expect(
      quiz.recurringEffects(deck),
      isEmpty,
      reason: "a single award does not imply rapid repeated input",
    );
  });
}
