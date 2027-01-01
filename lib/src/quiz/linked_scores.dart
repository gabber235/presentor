import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";
import "package:presentor/quiz.dart";
import "package:presentor/src/presentation/tab_link.dart";
import "package:presentor/src/quiz/quiz_scripts.dart";

/// The awards of a quiz, kept the same in the tab of the slides and that of
/// the presenter view.
///
/// Each tab tells which answers it gave a point or took one back, so points
/// given in both at the same moment all count. What one tab accepted holds in
/// the other as it is, and is celebrated in both.
class LinkedScores extends LinkedState {
  /// Links the scores of [keeper], shown by [presentor].
  LinkedScores(this.keeper, this.presentor);

  /// The scores in this tab.
  final ScoreKeeper keeper;

  /// The talk in this tab.
  final Presentor presentor;

  @override
  String get name => "scores";

  @override
  bool get isWhole => false;

  @override
  Object? get snapshot => keeper.value.record.toJson();

  @override
  VoidCallback follow(void Function(Object? change) tell) {
    var known = keeper.value.awards;
    void changed() {
      final now = keeper.value.awards;
      final before = {for (final award in known) award.answer};
      final after = {for (final award in now) award.answer};
      known = now;
      final given = after.difference(before);
      final takenBack = before.difference(after);
      if (given.isEmpty && takenBack.isEmpty) return;
      final celebrated = celebratedNow(presentor.signals.read);
      tell({
        "given": ScoreRecord(
          awards: now.where((award) => given.contains(award.answer)),
          nextAward: keeper.value.record.nextAward,
        ).toJson(),
        "celebrated": [
          for (final award in now)
            if (celebrated.contains(award.id)) _toJson(award.answer),
        ],
        "takenBack": [for (final answer in takenBack) _toJson(answer)],
      });
    }

    keeper.addListener(changed);
    return () => keeper.removeListener(changed);
  }

  @override
  void apply(Object? change) {
    final told = change! as Map<String, Object?>;
    final given = ScoreRecord.fromJson(told["given"]).awards;
    final takenBack = _answers(told["takenBack"]);
    presentor.scripts.play(
      takeScores(
        (now) => now.merged(given: given, takenBack: takenBack),
        celebrated: _answers(told["celebrated"]),
      ),
    );
  }

  @override
  void restore(Object? snapshot) {
    final record = ScoreRecord.fromJson(snapshot);
    presentor.scripts.play(takeScores((now) => now.holding(record)));
  }

  static Map<String, Object?> _toJson(Answer answer) => {
    "question": answer.question,
    "player": answer.player,
  };

  static Set<Answer> _answers(Object? told) => {
    for (final answer in (told! as List).cast<Map<String, Object?>>())
      Answer(
        question: answer["question"]! as String,
        player: answer["player"]! as String,
      ),
  };
}
