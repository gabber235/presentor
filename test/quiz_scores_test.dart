import "dart:io";

import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/quiz.dart";

import "_test_helpers.dart";

const _red = Player("red", color: Color(0xFFE5484D));
const _blue = Player("blue", color: Color(0xFF3E63DD));
const _players = [_red, _blue];

/// A slide that shows its label and the totals of every player, as
/// `label red=1 blue=0`.
class _Page extends Slide with QuestionSlide {
  const _Page(this.id, {this.question});

  @override
  final String id;

  @override
  final Question? question;

  @override
  Iterable<Script> script(AnimationRef ref) sync* {}

  @override
  Widget build(BuildContext context) {
    final scores = Scores.of(context);
    final totals = [
      for (final player in scores.players)
        "${player.name}=${scores.totalOf(player)}",
    ];
    return Center(child: Text([id, ...totals].join(" ")));
  }
}

const _deck = [
  _Page("intro"),
  _Page("q1", question: Question()),
  _Page("q2", question: Question(points: 3)),
  _Page("end"),
];

extension on WidgetTester {
  Future<Presentor> present({
    List<Slide> slides = _deck,
    List<Player> players = _players,
    ScoreMemory scoreMemory = ScoreMemory.none,
    CelebrationBuilder? celebration,
    int start = 0,
  }) async {
    await pumpWidget(
      MaterialApp(
        home: Presentation(
          slides: slides,
          extensions: [
            Quiz(
              players: players,
              memory: scoreMemory,
              celebration: celebration,
            ),
          ],
          positionMemory: PositionMemory.none,
          initialSlide: start,
        ),
      ),
    );
    await pump();
    return widget<PresentationData>(find.byType(PresentationData)).presentor;
  }

  Future<void> pressKey(LogicalKeyboardKey key, {bool shift = false}) async {
    if (shift) await sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await sendKeyEvent(key);
    if (shift) await sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await pump(16.ms);
  }

  /// Lets every celebration and page turn play out.
  Future<void> settle() => pump(2.seconds);

  Scores get scores =>
      widget<ScoresScope>(find.byType(ScoresScope).first).scores;
}

final _slideNumber = find.byKey(const ValueKey("slide_number"));

void main() {
  testWidgets("the board marks players and confirms a public reset", (
    tester,
  ) async {
    await tester.present(start: 1);
    await tester.tapAt(const Offset(400, 590));
    await tester.pump();
    await tester.pump(300.ms);
    await tester.tap(find.tooltip("Players"));
    await tester.pump();
    final red = find.byKey(const ValueKey(("answer", "red")));
    bool? marked() => tester
        .widget<Semantics>(
          find.byWidgetPredicate(
            (w) =>
                w is Semantics &&
                w.properties.label == _red.name &&
                (w.properties.button ?? false),
          ),
        )
        .properties
        .toggled;
    expect(
      marked(),
      isFalse,
      reason: "The board should announce an unmarked player",
    );
    await tester.tap(red);
    await tester.pump();
    expect(
      marked(),
      isTrue,
      reason: "The awarded player must announce their mark",
    );
    expect(
      tester.scores.isMarked("q1", _red),
      isTrue,
      reason: "A touch should award the player without opening notes",
    );
    await tester.tap(find.tooltip("Clear all scores (⇧⌫)"));
    await tester.pump();
    expect(
      find.text("Clear all scores?"),
      findsOneWidget,
      reason: "The public prompt should explain what is being cleared",
    );
    expect(
      tester.scores.awards,
      isNotEmpty,
      reason: "A stray tap must never erase the scores",
    );
    await tester.tap(find.text("Confirm"));
    await tester.pump();
    expect(
      tester.scores.awards,
      isEmpty,
      reason: "Confirm should clear the score",
    );
    await tester.settle();
  });

  testWidgets("a digit marks its player on a question slide and again "
      "unmarks them", (tester) async {
    await tester.present(start: 1);

    await tester.pressKey(LogicalKeyboardKey.digit1);
    await tester.settle();
    expect(
      tester.scores.markedOn("q1"),
      equals([_red]),
      reason: "1 should mark the first player as right on the question",
    );
    expect(
      find.text("q1 red=1 blue=0"),
      findsOneWidget,
      reason: "the slide should read the new total through Scores.of",
    );

    await tester.pressKey(LogicalKeyboardKey.digit1);
    await tester.settle();
    expect(
      tester.scores.markedOn("q1"),
      isEmpty,
      reason: "pressing 1 again should unmark the first player",
    );
  });

  testWidgets("marks stay with their slide and count its points into the "
      "totals", (tester) async {
    await tester.present(start: 1);

    await tester.pressKey(LogicalKeyboardKey.digit2);
    await tester.pressKey(LogicalKeyboardKey.arrowRight);
    await tester.settle();
    await tester.pressKey(LogicalKeyboardKey.numpad2);
    await tester.pressKey(LogicalKeyboardKey.digit1);
    await tester.pressKey(LogicalKeyboardKey.arrowLeft);
    await tester.pressKey(LogicalKeyboardKey.arrowRight);
    await tester.settle();

    final scores = tester.scores;
    expect(
      scores.markedOn("q1"),
      equals([_blue]),
      reason:
          "the mark on the first question should survive going back "
          "and forth",
    );
    expect(
      scores.markedOn("q2"),
      equals([_red, _blue]),
      reason: "the number pad should mark players as the number row does",
    );
    expect(
      [scores.totalOf(_red), scores.totalOf(_blue)],
      equals([3, 4]),
      reason:
          "each total should add the points of the questions answered "
          "right",
    );
  });

  testWidgets("digits on a question slide never type a slide number, and "
      "0 and digits past the players do nothing", (tester) async {
    final presentor = await tester.present(start: 1);

    for (final key in [LogicalKeyboardKey.digit0, LogicalKeyboardKey.digit3]) {
      await tester.pressKey(key);
      expect(
        _slideNumber,
        findsNothing,
        reason: "$key should not start typing a slide number on a question",
      );
    }
    await tester.pressKey(LogicalKeyboardKey.enter);
    await tester.settle();
    expect(
      tester.scores.marks,
      isEmpty,
      reason: "0 and 3 should mark nobody with two players",
    );
    expect(
      presentor.currentSlideIndex,
      equals(1),
      reason: "no jump should happen on a question slide",
    );
  });

  testWidgets("digits still type a slide number on a slide without a "
      "question", (tester) async {
    final presentor = await tester.present();

    await tester.pressKey(LogicalKeyboardKey.digit4);
    expect(
      _slideNumber,
      findsOneWidget,
      reason: "a digit should start typing a slide number on other slides",
    );
    await tester.pressKey(LogicalKeyboardKey.enter);
    await tester.settle();
    expect(
      presentor.currentSlideIndex,
      equals(3),
      reason: "4 and Enter should go to the fourth slide",
    );
  });

  testWidgets("a deck without players keeps the slide number jump on its "
      "question slides", (tester) async {
    await tester.present(players: const [], start: 1);

    await tester.pressKey(LogicalKeyboardKey.digit1);
    expect(
      _slideNumber,
      findsOneWidget,
      reason: "a question takes no answers when nobody plays",
    );
  });

  testWidgets("marking plays a celebration with the player's name, which "
      "goes away by itself", (tester) async {
    await tester.present(start: 1);

    await tester.pressKey(LogicalKeyboardKey.digit2);
    await tester.pump(500.ms);
    expect(
      find.descendant(
        of: find.byType(PlayerCelebration),
        matching: find.text("blue"),
      ),
      findsOneWidget,
      reason: "marking should celebrate the player by name",
    );
    expect(
      find.text("+1"),
      findsOneWidget,
      reason: "the celebration should say what the answer was worth",
    );

    await tester.settle();
    expect(
      find.byType(PlayerCelebration),
      findsNothing,
      reason: "the celebration should end by itself",
    );

    await tester.pressKey(LogicalKeyboardKey.digit2);
    await tester.pump(500.ms);
    expect(
      find.byType(PlayerCelebration),
      findsNothing,
      reason: "unmarking should not celebrate",
    );
  });

  testWidgets("two quick marks celebrate beside each other, and unmarking "
      "cuts only one short", (tester) async {
    await tester.present(
      start: 1,
      celebration: (context, celebration, progress) =>
          Text("hooray ${celebration.player.name}"),
    );

    await tester.pressKey(LogicalKeyboardKey.digit1);
    await tester.pump(200.ms);
    await tester.pressKey(LogicalKeyboardKey.digit2);
    await tester.pump(200.ms);
    for (final name in ["red", "blue"]) {
      expect(
        find.text("hooray $name"),
        findsOneWidget,
        reason: "the second celebration should not replace the first",
      );
    }

    await tester.pressKey(LogicalKeyboardKey.digit1);
    await tester.pump(16.ms);
    expect(
      find.text("hooray red"),
      findsNothing,
      reason: "a corrected answer should stop celebrating",
    );
    expect(
      find.text("hooray blue"),
      findsOneWidget,
      reason: "the other player should celebrate on",
    );
    await tester.settle();
  });

  testWidgets("a deck's own celebration replaces Presentor's", (tester) async {
    await tester.present(
      start: 2,
      celebration: (context, celebration, progress) =>
          Text("hooray ${celebration.player.name} ${celebration.points}"),
    );

    await tester.pressKey(LogicalKeyboardKey.digit1);
    await tester.pump(500.ms);
    expect(
      find.text("hooray red 3"),
      findsOneWidget,
      reason: "the deck's builder should show the celebration",
    );
    expect(
      find.byType(PlayerCelebration),
      findsNothing,
      reason: "Presentor's own celebration should not show next to it",
    );
    await tester.settle();
  });

  testWidgets("Shift + Backspace twice clears every score", (tester) async {
    await tester.present(start: 1);
    await tester.pressKey(LogicalKeyboardKey.digit1);
    await tester.settle();

    await tester.pressKey(LogicalKeyboardKey.backspace, shift: true);
    expect(
      tester.scores.marks,
      isNotEmpty,
      reason: "one press should only ask to clear",
    );
    expect(
      find.byKey(const ValueKey("presenter_action:quiz.clear")),
      findsOneWidget,
      reason: "the dock should ask to press again",
    );

    await tester.pressKey(LogicalKeyboardKey.backspace, shift: true);
    expect(
      tester.scores.marks,
      isEmpty,
      reason: "the second press should clear every mark",
    );
  });

  testWidgets("a single Shift + Backspace is forgotten after a few seconds", (
    tester,
  ) async {
    await tester.present(start: 1);
    await tester.pressKey(LogicalKeyboardKey.digit1);
    await tester.pressKey(LogicalKeyboardKey.backspace, shift: true);
    await tester.pump(4.seconds);

    await tester.pressKey(LogicalKeyboardKey.backspace, shift: true);
    expect(
      tester.scores.marks,
      isNotEmpty,
      reason: "a press long after the first should ask again, not clear",
    );
    await tester.settle();
  });

  group("the scores file", () {
    late Directory folder;
    setUp(() => folder = Directory.systemTemp.createTempSync("scores"));
    tearDown(() => folder.deleteSync(recursive: true));

    testWidgets("keeps the marks for the next run of the deck", (tester) async {
      final memory = ScoreMemory.file("${folder.path}/quiz.json");
      await tester.present(start: 2, scoreMemory: memory);
      await tester.pressKey(LogicalKeyboardKey.digit2);
      await tester.settle();

      await tester.pumpWidget(const SizedBox());
      await tester.present(start: 0, scoreMemory: memory);
      expect(
        tester.scores.markedOn("q2"),
        equals([_blue]),
        reason: "a new run should start with the marks of the last one",
      );
      expect(
        find.text("intro red=0 blue=3"),
        findsOneWidget,
        reason: "the totals should follow from the remembered marks",
      );
    });

    test("reads a broken file as no marks", () {
      final path = "${folder.path}/broken.json";
      File(path).writeAsStringSync("{not json");
      expect(
        ScoreMemory.file(path).read(),
        isNull,
        reason: "a broken file should not stop the show",
      );
    });

    test("leaves no half written file behind", () {
      final path = "${folder.path}/quiz.json";
      final record = Scores.forDeck(
        players: _players,
        slides: _deck,
      ).toggled("q1", _red).record;
      ScoreMemory.file(path).write(record);
      expect(
        folder.listSync().map((file) => file.uri.pathSegments.last),
        equals(["quiz.json"]),
        reason: "the file should be written beside and moved into place",
      );
      expect(
        ScoreMemory.file(path).read()?.awards,
        equals(record.awards),
        reason: "the file should read back what was written",
      );
    });
  });

  group("Scores", () {
    final scores = Scores.forDeck(players: _players, slides: _deck);

    test("ranks the highest total first and lets ties share a rank", () {
      const green = Player("green", color: Color(0xFF30A46C));
      final three = Scores.forDeck(
        players: const [_red, _blue, green],
        slides: _deck,
      ).toggled("q2", _blue).toggled("q1", green).toggled("q1", _red);
      expect(
        [
          for (final score in three.ranking)
            "${score.rank} ${score.player.name} ${score.total}",
        ],
        equals(["1 blue 3", "2 red 1", "2 green 1"]),
        reason: "ties should keep the order of the players and share a rank",
      );
    });

    test("refuses a mark on a slide without a question", () {
      expect(
        () => scores.toggled("intro", _red),
        throwsArgumentError,
        reason: "only a question takes answers",
      );
    });

    test("a slide asks a question with withQuestion and keeps it under "
        "another id", () {
      final slide = const _Page(
        "plain",
      ).withQuestion(const Question(points: 2)).withId("again");
      expect(
        slide.question?.points,
        equals(2),
        reason: "withId should keep the question of the slide",
      );
    });
  });

  testWidgets("closed questions consume digits without changing the score", (
    tester,
  ) async {
    final open = Signal.constant(false);
    final slide = _Page(
      "q1",
      question: Question(accepting: (read) => read(open)),
    );
    final show = await tester.present(slides: [slide, _deck.last]);
    await tester.pressKey(LogicalKeyboardKey.digit1);
    expect(
      tester.scores.awards,
      isEmpty,
      reason: "a closed question must ignore an early mark",
    );
    expect(
      _slideNumber,
      findsNothing,
      reason: "an early mark must not start a jump",
    );
    show.signals.set(open, true);
    await tester.pressKey(LogicalKeyboardKey.digit1);
    expect(
      tester.scores.isMarked("q1", _red),
      isTrue,
      reason: "an open question should take a mark",
    );
    show.signals.set(open, false);
    await tester.pressKey(LogicalKeyboardKey.digit1);
    expect(
      tester.scores.isMarked("q1", _red),
      isTrue,
      reason: "a closed question must ignore a correction too",
    );
    await tester.settle();
  });

  testWidgets("the presenter view shows who is marked on the slide and "
      "marks a player on a click", (tester) async {
    tester.view
      ..physicalSize = const Size(1440, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final open = Signal.constant(false);
    final slides = [
      _deck.first,
      _Page("q1", question: Question(accepting: (read) => read(open))),
    ];
    final presentor = Presentor(signals: Signals(), slides: slides)
      ..jumpTo(const PresentationPosition(1));
    addTearDown(presentor.dispose);
    final toggled = <Player>[];
    await tester.pumpWidget(
      MaterialApp(
        home: PresentationContributions(
          presenterHeader: const QuizAnswers(slideId: "q1"),
          child: ScoresScope(
            scores: Scores.forDeck(
              players: _players,
              slides: slides,
            ).toggled("q1", _blue),
            child: Actions(
              actions: {
                ToggleAnswer: CallbackAction<ToggleAnswer>(
                  onInvoke: (intent) => toggled.add(intent.player),
                ),
              },
              child: PresentationData(
                presentor: presentor,
                signals: presentor.signals,
                child: PresenterView(
                  presentor: presentor,
                  canvasSize: const Size(1920, 1080),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(
      find.byKey(const ValueKey(("answer", "red"))),
      findsNothing,
      reason: "players should be hidden until the question opens",
    );
    presentor.signals.set(open, true);
    await tester.pump();

    expect(
      find.bySemanticsLabel("Marked right: blue"),
      findsOneWidget,
      reason: "the presenter should see who is marked on the question",
    );
    await tester.tap(find.byKey(const ValueKey(("answer", "red"))));
    expect(
      toggled,
      equals([_red]),
      reason: "a click on a player should toggle them as their digit does",
    );
  });

  testWidgets("the scoreboard ranks the players by their totals", (
    tester,
  ) async {
    final scores = Scores.forDeck(
      players: _players,
      slides: _deck,
    ).toggled("q2", _blue);
    await tester.pumpWidget(
      MaterialApp(
        home: ScoresScope(
          scores: scores,
          child: const SizedBox(width: 1600, child: Scoreboard()),
        ),
      ),
    );

    double top(String name) => tester.getTopLeft(find.text(name)).dy;
    expect(
      top("blue"),
      lessThan(top("red")),
      reason: "the player with the highest total should be on top",
    );
    expect(
      find.text("3"),
      findsOneWidget,
      reason: "the leader's row should show their total",
    );
  });
}
