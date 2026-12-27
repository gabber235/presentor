import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";
import "package:presentor/quiz.dart";
import "package:presentor/src/presentation/tab_link.dart";

/// Who answered what, kept the same in the tab of the slides and that of the
/// presenter view.
///
/// A mark made in one tab is made in the other as a presenter would, so the
/// slides celebrate it whichever tab it comes from.
class LinkedScores extends LinkedState {
  /// Links the scores of [keeper], shown by [presentor].
  LinkedScores(this.keeper, this.presentor);

  /// The scores in this tab.
  final ScoreKeeper keeper;

  /// The talk in this tab.
  final Presentor presentor;

  @override
  String get name => "scores";

  static Set<(String, String)> _marksOf(Scores scores) => {
    for (final slide in scores.questions.keys)
      for (final player in scores.players)
        if (scores.isMarked(slide, player)) (slide, player.id),
  };

  @override
  Object? get snapshot => [
    for (final (slide, player) in _marksOf(keeper.value)) [slide, player],
  ];

  @override
  VoidCallback follow(void Function(Object? change) tell) {
    var known = _marksOf(keeper.value);
    void changed() {
      final now = _marksOf(keeper.value);
      if (setEquals(now, known)) return;
      known = now;
      tell(snapshot);
    }

    keeper.addListener(changed);
    return () => keeper.removeListener(changed);
  }

  @override
  void apply(Object? change) => _mark(
    change,
    (slide, player) => presentor.scripts.play(toggleAnswer(slide, player)),
  );

  @override
  void restore(Object? snapshot) => _mark(snapshot, keeper.toggle);

  void _mark(Object? told, void Function(String slide, Player player) toggle) {
    final wanted = {
      for (final mark in (told! as List).cast<List<Object?>>())
        (mark[0]! as String, mark[1]! as String),
    };
    final all = {...wanted, ..._marksOf(keeper.value)};
    for (final (slide, id) in all) {
      final player = keeper.value.players
          .where((player) => player.id == id)
          .firstOrNull;
      if (player == null || keeper.value.questionOf(slide) == null) continue;
      if (keeper.value.isMarked(slide, player) ==
          wanted.contains((slide, id))) {
        continue;
      }
      toggle(slide, player);
    }
  }
}
