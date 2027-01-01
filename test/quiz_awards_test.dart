import "dart:convert";
import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/quiz.dart";

const _red = Player("Red", id: "p1", color: Color(0xFFE5484D));
const _blue = Player("Blue", id: "p2", color: Color(0xFF3E63DD));

BigTextSlide _slide(String id) => BigTextSlide(id: id, text: id);

Slide _asks(String id, [Question question = const Question()]) =>
    _slide(id).withQuestion(question);

const _redOnQ1 = Answer(question: "q1", player: "p1");
const _blueOnQ1 = Answer(question: "q1", player: "p2");

void main() {
  Scores scores({
    List<Player> players = const [_red, _blue],
    List<Slide>? slides,
    ScoreRecord? record,
  }) => Scores.forDeck(
    players: players,
    slides: slides ?? [_asks("q1"), _asks("q2", const Question(points: 3))],
    record: record,
  );

  group("an award", () {
    test("keeps what it earned when the question changes its worth", () {
      final changed = scores()
          .award(_redOnQ1)
          .forDeck(
            players: const [_red, _blue],
            slides: [_asks("q1", const Question(points: 10))],
          );
      expect(
        [changed.totalOf(_red), changed.award(_blueOnQ1).totalOf(_blue)],
        equals([1, 10]),
        reason: "only an award accepted after the change earns the new worth",
      );
    });

    test("holds for a player and question that are renamed and moved", () {
      const renamed = Player("Crimson", id: "p1", color: Color(0xFFE5484D));
      final question = const QuizQuestion("capital", points: 2);
      final before = scores(slides: [_asks("q1", question), _asks("q2")]);
      final after = before
          .award(before.answerOn("q1", _red))
          .forDeck(
            players: const [_blue, renamed],
            slides: [_asks("q2"), _asks("cities", question)],
          );
      expect(
        after.markedOn("cities"),
        equals([renamed]),
        reason: "the ids should carry the award to the new name and slide",
      );
      expect(after.totalOf(renamed), 2, reason: "the points should follow");
    });

    test("is accepted once for one answer", () {
      final once = scores().award(_redOnQ1);
      expect(
        identical(once.award(_redOnQ1), once),
        isTrue,
        reason: "a repeated request should change nothing",
      );
    });

    test("is refused for a question or player the deck does not have", () {
      for (final answer in const [
        Answer(question: "nowhere", player: "p1"),
        Answer(question: "q1", player: "nobody"),
      ]) {
        expect(
          () => scores().award(answer),
          throwsArgumentError,
          reason: "$answer should not be accepted",
        );
      }
    });
  });

  group("a correction", () {
    test("takes back only its own award", () {
      final both = scores().award(_redOnQ1).award(_blueOnQ1);
      final corrected = both.correct(both.awardFor(_redOnQ1)!.id);
      expect(
        [corrected.totalOf(_red), corrected.totalOf(_blue)],
        equals([0, 1]),
        reason: "the award of the other player should hold",
      );
    });

    test("that comes late leaves a later award of the same answer", () {
      final first = scores().award(_redOnQ1);
      final id = first.awardFor(_redOnQ1)!.id;
      final again = first.correct(id).award(_redOnQ1);
      expect(
        again.awardFor(_redOnQ1)!.id,
        isNot(id),
        reason: "the second award should have an id of its own",
      );
      expect(
        again.correct(id).totalOf(_red),
        1,
        reason: "the old id should not reach the new award",
      );
    });

    test("from before every score was cleared reaches no new award", () {
      final first = scores().award(_redOnQ1);
      final again = first.cleared().award(_redOnQ1);
      expect(
        again.correct(first.awards.single.id).totalOf(_red),
        1,
        reason: "clearing should not give out the same ids again",
      );
    });
  });

  test("twelve players all score, and the digit keys reach nine", () {
    final team = [
      for (var index = 1; index <= 12; index++)
        Player("Player $index", id: "$index", color: const Color(0xFF3E63DD)),
    ];
    var all = scores(players: team);
    for (final player in team) {
      all = all.award(all.answerOn("q1", player));
    }
    expect(
      all.markedOn("q1"),
      equals(team),
      reason: "every player should be able to score",
    );
    expect(
      [all.playerOfDigit(9), all.playerOfDigit(10)],
      equals([team[8], null]),
      reason: "a digit is one key, from 1 to 9",
    );
  });

  test("players may share a name but no id, now or before", () {
    const twin = Player("Red", id: "p3", color: Color(0xFFE5484D));
    expect(
      scores(players: const [_red, twin]).players,
      hasLength(2),
      reason: "a name is only what shows on screen",
    );
    for (final players in const [
      [_red, _red],
      [
        _red,
        Player("Green", formerIds: {"p1"}, color: Color(0xFF30A46C)),
      ],
      [Player("", color: Color(0xFF30A46C))],
    ]) {
      expect(
        () => scores(players: players),
        throwsArgumentError,
        reason:
            "$players should be refused, since awards could not be told "
            "apart",
      );
    }
  });

  test("slides share a question of one id, and it counts once", () {
    const question = QuizQuestion("capital", points: 2);
    final shared = scores(
      slides: [_asks("photo", question), _asks("answer", question)],
    ).toggled("photo", _red);
    expect(
      [shared.isMarked("answer", _red), shared.totalOf(_red)],
      equals([true, 2]),
      reason: "the answer slide should show the mark without adding to it",
    );
    expect(
      () => scores(
        slides: [
          _asks("photo", question),
          _asks("answer", const QuizQuestion("capital", points: 5)),
        ],
      ),
      throwsArgumentError,
      reason: "one question cannot be worth two amounts",
    );
  });

  group("a scores file", () {
    late Directory folder;
    late File file;
    setUp(() {
      folder = Directory.systemTemp.createTempSync("awards");
      file = File("${folder.path}/quiz.json");
    });
    tearDown(() => folder.deleteSync(recursive: true));

    ScoreKeeper open({
      List<Player> players = const [_red, _blue],
      List<Slide>? slides,
    }) {
      final keeper = ScoreKeeper(
        players: players,
        slides: slides ?? [_asks("q1"), _asks("q2", const Question(points: 3))],
        memory: ScoreMemory.file(file.path),
        start: ScoreStart.lastScores,
      );
      addTearDown(keeper.dispose);
      return keeper;
    }

    test("keeps ids and points for the next run", () {
      final first = open();
      final gone = first.award(_redOnQ1)!;
      first
        ..correct(gone.id)
        ..award(_redOnQ1);
      final next = open(slides: [_asks("q1", const Question(points: 9))]);
      expect(
        next.value.awards,
        equals(first.value.awards),
        reason: "a restart should bring back the awards as accepted",
      );
      expect(
        next.correct(gone.id),
        isFalse,
        reason: "an id corrected before the restart should stay gone",
      );
    });

    test("replaces no newer file before it is safe elsewhere", () {
      const newer = '{"version": 3, "teams": ["red"]}';
      file.writeAsStringSync(newer);
      Directory("${file.path}.old").createSync();
      open().award(_redOnQ1);
      expect(
        File("${file.path}.old2").readAsStringSync(),
        newer,
        reason: "a name that is taken should not cost the file",
      );
      expect(open().value.awards, hasLength(1), reason: "the award is kept");
    });

    test("that cannot be read is kept, not taken for a missing one", () {
      file
        ..writeAsStringSync("secret")
        ..chmod("000");
      open().award(_redOnQ1);
      final kept = File("${file.path}.old");
      expect(kept.existsSync(), isTrue, reason: "it may be all there is");
      kept.chmod("600");
      expect(kept.readAsStringSync(), "secret", reason: "it stays whole");
    }, skip: Platform.isWindows ? "It has no file modes" : false);

    test("that cannot be replaced stays, and the next point tries again", () {
      final keeper = open()..award(_redOnQ1);
      final before = file.readAsStringSync();
      Process.runSync("chmod", ["500", folder.path]);
      keeper.award(_blueOnQ1);
      expect(keeper.saveProblem, isNotNull, reason: "it should be told");
      expect(file.readAsStringSync(), before, reason: "nothing is lost");

      Process.runSync("chmod", ["700", folder.path]);
      keeper.award(const Answer(question: "q2", player: "p1"));
      expect(keeper.saveProblem, isNull, reason: "all is saved again");
      expect(
        open().value.awards,
        hasLength(3),
        reason: "the point that was not saved should be there too",
      );
    }, skip: Platform.isWindows ? "It has no file modes" : false);

    test("without awards needs a next id that can be given out", () {
      const damaged =
          '{"version": 2, "nextAward": 0, "awards": [], "unresolved": []}';
      file.writeAsStringSync(damaged);
      open().award(_redOnQ1);
      expect(open().value.awards.map((award) => award.answer), [
        _redOnQ1,
      ], reason: "the first point should still be there on the next launch");
      expect(
        File("${file.path}.old").readAsStringSync(),
        damaged,
        reason: "a damaged file is kept as every other",
      );
    });

    test("with marks by name becomes awards, and keeps a copy", () {
      final old = jsonEncode({
        "marks": {
          "q1": ["Red"],
          "q2": ["Red", "Blue"],
        },
      });
      file.writeAsStringSync(old);
      const players = [
        Player("Red", id: "p1", formerIds: {"Red"}, color: Color(0xFFE5484D)),
        Player("Blue", color: Color(0xFF3E63DD)),
      ];

      final keeper = open(players: players);
      expect(
        players.map(keeper.value.totalOf),
        equals([4, 3]),
        reason: "every old mark should earn what its question is worth",
      );
      expect(
        File("${file.path}.old").readAsStringSync(),
        old,
        reason: "the marks should be kept as they were written",
      );

      final next = open(
        players: players,
        slides: [_asks("q1", const Question(points: 50)), _asks("q2")],
      );
      expect(
        next.value.awards,
        equals(keeper.value.awards),
        reason: "the marks should be turned into awards only once",
      );
    });

    test("keeps marks it cannot place until the deck names them", () {
      file.writeAsStringSync(
        jsonEncode({
          "marks": {
            "old slide": ["p1"],
            "q1": ["Someone", "p2"],
          },
        }),
      );
      final keeper = open();
      expect(
        keeper.value.record.unresolved,
        equals({
          const Answer(question: "old slide", player: "p1"),
          const Answer(question: "q1", player: "Someone"),
        }),
        reason: "marks of an unknown slide or player should be reported",
      );
      expect(
        keeper.value.totalOf(_red),
        0,
        reason: "a mark that cannot be placed should count for nothing",
      );

      final next = open(
        slides: [
          _asks("q1"),
          _asks("new", const QuizQuestion("moved", formerIds: {"old slide"})),
        ],
      );
      expect(
        next.value.markedOn("new"),
        equals([_red]),
        reason: "naming the old slide should place its mark",
      );
    });

    test("that is broken or newer is set aside, never overwritten", () {
      for (final (index, text) in [
        "{not json",
        '{"version": 3, "marks": {}}',
      ].indexed) {
        file.writeAsStringSync(text);
        final keeper = open();
        expect(
          keeper.value.awards,
          isEmpty,
          reason: "a file that cannot be read should not stop the show",
        );
        keeper.award(_redOnQ1);
        expect(
          File("${file.path}.old${index == 0 ? "" : "2"}").readAsStringSync(),
          text,
          reason: "what the file held should be there to recover",
        );
      }
    });
  });
}

extension on File {
  void chmod(String mode) => Process.runSync("chmod", [mode, path]);
}
