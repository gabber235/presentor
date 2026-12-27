import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/quiz.dart";

const _players = [
  Player("Red", id: "p1", color: Color(0xFFE5484D)),
  Player("Blue", id: "p2", color: Color(0xFF3E63DD)),
  Player("Green", id: "p3", color: Color(0xFF30A46C)),
];

final _slides = [
  BigTextSlide(id: "q1", text: "q1").withQuestion(const Question(points: 2)),
  BigTextSlide(id: "end", text: "end"),
];

Answer _answer(Player player) => Answer(question: "q1", player: player.id);

class _Quiz {
  _Quiz() {
    keeper.attach(signals);
    player.listen((event) {
      if (event is ScriptCueReached) bells.add((event.payload, event.at));
    });
    addTearDown(player.dispose);
    addTearDown(keeper.dispose);
  }

  final signals = Signals();
  final keeper = ScoreKeeper(players: _players, slides: _slides);
  late final player = ScriptPlayer(signals);
  final bells = <(Object, Duration)>[];

  ScriptHandle award(Player player) =>
      this.player.play(awardAnswer(_answer(player), landing: cue(player.id)));

  List<int> get totals => _players.map(keeper.value.totalOf).toList();

  List<String> get shown => [
    for (final run in signals.read(quizCelebrations))
      if (signals.read(run.isShown)) run.celebration.player.name,
  ];
}

void main() {
  test("three quick awards celebrate apart, and a correction cuts only its "
      "own", () {
    final quiz = _Quiz()..award(_players[0]);
    quiz.player.advance(100.ms);
    quiz.award(_players[1]);
    quiz.player.advance(200.ms);
    quiz.award(_players[2]);
    expect(
      quiz.shown,
      equals(["Red", "Blue", "Green"]),
      reason: "every award should play its own celebration",
    );

    final wrong = quiz.keeper.value.awardFor(_answer(_players[1]))!;
    quiz.player
      ..play(correctAward(wrong.id))
      ..advance(700.ms);
    expect(
      quiz.shown,
      equals(["Red", "Green"]),
      reason: "the other celebrations should play on",
    );
    expect(
      quiz.bells,
      equals([("p1", 300.ms), ("p3", 500.ms)]),
      reason: "a corrected award should not ring when it would have landed",
    );
    expect(
      quiz.totals,
      equals([2, 0, 2]),
      reason: "only the corrected award should be taken back",
    );

    quiz.player.advance(3.seconds);
    expect(quiz.shown, isEmpty, reason: "celebrations should end");
    expect(quiz.player.isActive, isFalse, reason: "nothing should tick on");
  });

  test("an award after a correction celebrates again, out of reach of the "
      "first id", () {
    final quiz = _Quiz()..award(_players[0]);
    final first = quiz.keeper.value.awards.single;
    quiz.player.play(correctAward(first.id));
    quiz.award(_players[0]);
    quiz.player
      ..play(correctAward(first.id))
      ..advance(400.ms);
    expect(quiz.totals, equals([2, 0, 0]), reason: "the new award should hold");
    expect(quiz.shown, equals(["Red"]), reason: "it should celebrate");
    expect(
      quiz.bells,
      equals([("p1", 300.ms)]),
      reason: "only the new award should ring",
    );
  });

  test("a repeated award changes and rings nothing more", () {
    final quiz = _Quiz()
      ..award(_players[0])
      ..award(_players[0]);
    quiz.player.advance(1.seconds);
    expect(quiz.totals, equals([2, 0, 0]), reason: "the points count once");
    expect(quiz.bells, hasLength(1), reason: "the bell should ring once");
  });

  test("cutting an award short keeps the points", () {
    final quiz = _Quiz();
    quiz.award(_players[0]).cancel();
    quiz.player.advance(1.seconds);
    expect(quiz.totals, equals([2, 0, 0]), reason: "the fact should hold");
    expect(quiz.shown, isEmpty, reason: "the celebration should be gone");
    expect(quiz.bells, isEmpty, reason: "a cut celebration should not ring");
  });

  test("awards decided at the same moment all show", () {
    final quiz = _Quiz();
    quiz.player
      ..play(
        parallel([for (final player in _players) awardAnswer(_answer(player))]),
      )
      ..advance(100.ms);
    expect(quiz.shown, hasLength(3), reason: "none should drop another");
  });

  test("a sequence goes on when the celebration in it is corrected", () {
    final quiz = _Quiz();
    quiz.player
      ..play(sequence([toggleAnswer("q1", _players[0]), cue("standings")]))
      ..advance(100.ms)
      ..play(toggleAnswer("q1", _players[0]))
      ..advance(200.ms);
    expect(
      quiz.bells.map((bell) => bell.$1),
      contains("standings"),
      reason: "the rest of the script should not wait for a cut celebration",
    );
  });

  test("clearing takes back every award and celebration", () {
    final quiz = _Quiz()
      ..award(_players[0])
      ..award(_players[1]);
    quiz.player
      ..play(clearScores())
      ..advance(1.seconds);
    expect(quiz.totals, equals([0, 0, 0]), reason: "no award should hold");
    expect(quiz.shown, isEmpty, reason: "nothing should celebrate on");
    expect(quiz.bells, isEmpty, reason: "no landing should be left");
  });

  test("a binding follows the scores, also through a correction", () {
    final music = Signal.constant("calm");
    final quiz = _Quiz();
    quiz.player.play(
      waitUntil((_) => false).withBinding(
        music.bind(
          (read) => read(quizScores).totalOf(_players[0]) >= 2 ? "win" : "calm",
        ),
      ),
    );
    quiz.award(_players[0]);
    expect(quiz.signals.read(music), "win", reason: "two points should win");
    quiz.keeper.correct(quiz.keeper.value.awards.single.id);
    expect(
      quiz.signals.read(music),
      "calm",
      reason: "a correction outside a script should reach the binding",
    );
  });

  test("an older picture neither takes an award nor brings one back", () {
    final quiz = _Quiz();
    final before = quiz.signals.clone();
    quiz.award(_players[0]);
    final awarded = quiz.signals.clone();
    quiz.signals.patchAll(before);
    expect(quiz.totals, equals([2, 0, 0]), reason: "a jump back keeps points");

    quiz.keeper.correct(quiz.keeper.value.awards.single.id);
    quiz.signals.patchAll(awarded);
    expect(
      [quiz.totals, quiz.signals.read(quizScores).awards],
      equals([
        [0, 0, 0],
        isEmpty,
      ]),
      reason: "coming back should not undo a correction",
    );
  });

  test("a seek back rewinds the celebration and keeps the points", () {
    final quiz = _Quiz();
    quiz.player.advance(500.ms);
    quiz.award(_players[0]);
    quiz.player
      ..advance(900.ms)
      ..seek(100.ms);
    expect(quiz.shown, isEmpty, reason: "nothing celebrated at that moment");
    expect(quiz.totals, equals([2, 0, 0]), reason: "accepted points remain");
    quiz.player.advance(600.ms);
    expect(quiz.shown, equals(["Red"]), reason: "playing on shows it again");
    expect(quiz.keeper.value.awards, hasLength(1), reason: "it counts once");
  });

  testWidgets("QuizCelebrations draws the celebrations of scripts beside each "
      "other", (tester) async {
    final quiz = _Quiz();
    final presentor = Presentor(signals: quiz.signals, slides: _slides);
    addTearDown(presentor.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: ScoresScope(
          scores: quiz.keeper.value,
          child: PresentationData(
            presentor: presentor,
            signals: quiz.signals,
            child: QuizCelebrations(
              builder: (context, celebration, progress) => Text(
                "${celebration.player.name} "
                "${(progress.value * 1500).round()}",
              ),
            ),
          ),
        ),
      ),
    );
    quiz.award(_players[0]);
    quiz.player.advance(300.ms);
    quiz.award(_players[1]);
    quiz.player.advance(600.ms);
    await tester.pump();
    for (final text in ["Red 600", "Blue 300"]) {
      expect(
        find.text(text),
        findsOneWidget,
        reason: "each celebration should be at its own progress",
      );
    }
    quiz.player.advance(3.seconds);
    await tester.pump();
    expect(find.byType(Text), findsNothing, reason: "both should be over");
  });

  group("in a live presentation", () {
    testWidgets("three presses before any frame all count and celebrate, and "
        "a correction cuts only its own", (tester) async {
      final memory = _Memory();
      final presentor = await tester.present(memory);
      const keys = [
        LogicalKeyboardKey.digit1,
        LogicalKeyboardKey.digit2,
        LogicalKeyboardKey.digit3,
      ];
      for (final key in keys) {
        await tester.sendKeyEvent(key);
      }
      expect(
        presentor.totals,
        equals([2, 2, 2]),
        reason: "every press should count at once, without a frame",
      );
      await tester.pump();
      await tester.pump(300.ms);
      expect(
        tester.celebrated,
        equals(["Red", "Blue", "Green"]),
        reason: "no press should replace the celebration of another",
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
      await tester.pump(16.ms);
      expect(
        [presentor.totals, tester.celebrated],
        equals([
          [2, 0, 2],
          ["Red", "Green"],
        ]),
        reason: "only the corrected answer should go, with its celebration",
      );
      expect(
        memory.writes,
        hasLength(4),
        reason: "each press should be remembered once",
      );

      await tester.pump(2.seconds);
      await tester.pump();
      expect(tester.celebrated, isEmpty, reason: "the others should end");
      expect(
        presentor.scripts.isActive,
        isFalse,
        reason: "the deck should rest after the celebrations",
      );
    });

    testWidgets("clearing takes back every score and celebration at once", (
      tester,
    ) async {
      final memory = _Memory();
      final presentor = await tester.present(memory);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
      await tester.pump();
      await tester.pump(100.ms);
      expect(tester.celebrated, hasLength(2), reason: "both should celebrate");

      for (var press = 0; press < 2; press++) {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.pump(16.ms);
      }
      expect(
        [presentor.totals, tester.celebrated, memory.writes.last.awards],
        equals([
          [0, 0, 0],
          isEmpty,
          isEmpty,
        ]),
        reason: "nothing should be left on screen or in the memory",
      );
      expect(
        presentor.scripts.runs,
        isEmpty,
        reason: "no celebration should play on unseen",
      );
    });

    testWidgets("jumping and going back write nothing and keep the scores", (
      tester,
    ) async {
      final memory = _Memory();
      final presentor = await tester.present(memory);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
      await tester.pump(2.seconds);
      final written = memory.writes.length;

      presentor.jumpTo(const PresentationPosition(1));
      await tester.pump(1.seconds);
      expect(presentor.totals, equals([2, 0, 0]), reason: "a jump keeps them");
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump(1.seconds);
      expect(presentor.totals, equals([2, 0, 0]), reason: "so does going back");
      await tester.sendKeyEvent(LogicalKeyboardKey.keyO);
      await tester.pump(1.seconds);
      expect(
        memory.writes,
        hasLength(written),
        reason: "only an accepted or corrected answer should be written",
      );
    });

    testWidgets("new players and new overrides keep the scores and the keys "
        "working", (tester) async {
      final memory = _Memory();
      await tester.present(memory);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
      await tester.pump(2.seconds);

      await tester.present(memory, players: _players.reversed.toList());
      final replayed = await tester.present(
        memory,
        players: _players.reversed.toList(),
        overrides: Overrides({StudioSetting.knob.on("gap"): 4.0}),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
      expect(
        replayed.totals,
        equals([2, 0, 2]),
        reason:
            "1 should mark the player who is first now, beside the award "
            "that held",
      );
      await tester.pump(2.seconds);
    });

    testWidgets("a hot reload keeps the scores and the keys working", (
      tester,
    ) async {
      final memory = _Memory();
      final before = await tester.present(memory);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
      await tester.pump(300.ms);

      tester.binding.reassembleApplication().ignore();
      final after = await tester.present(memory);
      expect(
        identical(before, after),
        isFalse,
        reason: "the reload should make a new presentor",
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
      expect(
        [after.totals, memory.writes.length],
        equals([
          [2, 2, 0],
          2,
        ]),
        reason:
            "a press should add to the scores from before the reload, "
            "remembered once",
      );
      await tester.pump(2.seconds);
      expect(tester.celebrated, isEmpty, reason: "celebrations should end");
    });

    testWidgets("players can join and leave a deck that is up", (tester) async {
      final memory = _Memory();
      final presentor = await tester.present(memory, players: const []);
      expect(
        [
          memory.reads,
          find.byType(QuizCelebrations).evaluate(),
          presentor.signals.isWritten(quizScores),
        ],
        equals([0, isEmpty, isFalse]),
        reason: "a deck without a quiz should carry nothing of one",
      );

      await tester.present(memory);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
      expect(presentor.totals, equals([2, 0, 0]), reason: "keys should mark");
      await tester.pump(2.seconds);

      await tester.present(memory, players: const []);
      expect(
        find.byType(QuizCelebrations),
        findsNothing,
        reason: "the quiz should go with its players",
      );
    });
  });
}

class _Memory implements ScoreMemory {
  int reads = 0;
  final writes = <ScoreRecord>[];

  @override
  ScoreRecord? read() {
    reads++;
    return writes.lastOrNull;
  }

  @override
  void write(ScoreRecord record) => writes.add(record);
}

extension on Signals {
  bool isWritten(Signal<Object?> signal) => clone().containsKey(signal);
}

extension on Presentor {
  List<int> get totals =>
      _players.map(signals.read(quizScores).totalOf).toList();
}

extension on WidgetTester {
  Future<Presentor> present(
    ScoreMemory memory, {
    List<Player> players = _players,
    Overrides overrides = Overrides.none,
  }) async {
    await pumpWidget(
      MaterialApp(
        home: Presentation(
          slides: _slides,
          extensions: [
            Quiz(
              players: players,
              memory: memory,
              celebration: (context, celebration, progress) =>
                  Text("hooray ${celebration.player.name}"),
            ),
          ],
          overrides: overrides,
          positionMemory: PositionMemory.none,
        ),
      ),
    );
    await pump();
    return widget<PresentationData>(find.byType(PresentationData)).presentor;
  }

  List<String> get celebrated => [
    for (final text in widgetList<Text>(find.textContaining("hooray ")))
      text.data!.split(" ").last,
  ];
}
