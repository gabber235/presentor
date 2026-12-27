import "package:flutter/foundation.dart" show internal;
import "package:flutter/widgets.dart";
import "package:presentor/script.dart";
import "package:presentor/src/quiz/awards.dart";
import "package:presentor/src/quiz/celebration.dart";
import "package:presentor/src/quiz/scores.dart";

/// The scores that hold now, to read from a script or a binding:
///
/// ```dart
/// music.bind((read) => read(quizScores).totalOf(red) >= 10 ? win : calm);
/// ```
final quizScores = Signal<Scores>.constant(
  Scores.none,
  debugLabel: "quiz scores",
);

/// The celebrations that were started last, for [QuizCelebrations].
final quizCelebrations = Signal<List<CelebrationRun>>.constant(
  const [],
  debugLabel: "quiz celebrations",
);

/// A script that accepts [answer] as right and celebrates the player.
///
/// The award is for what the question is worth when the script is reached.
/// Nothing happens when an award already holds for the answer.
///
/// Every award celebrates beside the others. [landing] starts as the card
/// lands, at the point an editor calls `land`, and is cut with the
/// celebration. Cutting the script short leaves the award; [correctAward]
/// takes it back.
///
/// The same script serves a key, a button and a longer script:
///
/// ```dart
/// presentor.scripts.play(awardAnswer(answer, landing: bell()));
/// final demo = [reveal(), awardAnswer(answer), standings()].sequence();
/// ```
///
/// It plays where the [ScoreKeeper] of the deck is attached
/// ([ScoreKeeper.attach]), which remembers what it changes.
Script awardAnswer(Answer answer, {Script landing = nothing}) =>
    act((tx) => _award(tx, answer, landing));

/// A script that takes back the award [id] and cuts its celebration short,
/// with a landing that is still to come.
///
/// Nothing happens when the award does not hold any more, also when its
/// answer was awarded again since.
Script correctAward(AwardId id) => act((tx) => _correct(tx, id));

/// A script that awards [player] for slide [slideId] as [awardAnswer] does,
/// or corrects the award that holds, for a key that does both.
Script toggleAnswer(String slideId, Player player, {Script? landing}) =>
    act((tx) {
      final scores = _scoresIn(tx);
      final question = scores.questionOf(slideId);
      if (question == null || question.accepting?.call(tx.read) == false) {
        return nothing;
      }
      final answer = scores.answerOn(slideId, player);
      return switch (scores.awardFor(answer)) {
        final award? => _correct(tx, award.id),
        null => _award(tx, answer, landing ?? question.landing),
      };
    });

/// A script that forgets every award and cuts every celebration short.
Script clearScores() => act((tx) {
  tx
    ..set(quizScores, _scoresIn(tx).cleared())
    ..set(quizCelebrations, const <CelebrationRun>[]);
  return [
    for (final run in tx.read(quizCelebrations)) nothing.keyed(run._key),
  ].all();
});

/// A script that goes on with the scores of the [last] show, unless this one
/// gave a point already.
@internal
Script resumeScores(Scores last) => act((tx) {
  final now = _scoresIn(tx);
  if (now.record.nextAward == 1) tx.set(quizScores, now.resumed(last));
  return nothing;
});

/// A script that takes over the scores [taken] makes of these, which another
/// view of this show accepted, and celebrates the new awards of
/// [celebrated].
///
/// What was accepted holds, so no question is asked whether it still takes
/// answers.
@internal
Script takeScores(
  Scores Function(Scores now) taken, {
  Set<Answer> celebrated = const {},
}) => act((tx) {
  final before = _scoresIn(tx);
  final after = taken(before);
  final fresh = [
    for (final award in after.awards)
      if (celebrated.contains(award.answer) &&
          before.awardFor(award.answer) == null)
        CelebrationRun._(_celebrationOf(award, after)),
  ];
  tx
    ..set(quizScores, after)
    ..set(quizCelebrations, [
      for (final run in _playing(tx.read))
        if (after.holds(run.celebration.award!)) run,
      ...fresh,
    ]);
  return [
    for (final award in before.awards)
      if (!after.holds(award.id)) nothing.keyed(_CelebrationKey(award.id)),
    for (final run in fresh) run._script(_landingOf(run, after)),
  ].all();
});

/// The awards whose celebration plays.
@internal
Set<AwardId> celebratedNow(SignalReader read) => {
  for (final run in _playing(read)) run.celebration.award!,
};

Iterable<CelebrationRun> _playing(SignalReader read) => read(
  quizCelebrations,
).where((run) => read(run.isShown) || read(run.progress) == 0);

Celebration _celebrationOf(Award award, Scores scores) {
  final player = scores.playerOf(award.answer.player)!;
  final faces = player.faces;
  final earlier = scores.awards
      .takeWhile((other) => other.id != award.id)
      .where((other) => other.answer.player == player.id)
      .length;
  return Celebration(
    award: award.id,
    player: player,
    points: award.points,
    face: faces.isEmpty ? null : faces[earlier % faces.length],
  );
}

Script _landingOf(CelebrationRun run, Scores scores) {
  final answer = scores.awards
      .firstWhere((award) => award.id == run.celebration.award)
      .answer;
  return scores.questionFor(answer)?.landing ?? nothing;
}

Script _award(ScriptTransaction tx, Answer answer, Script landing) {
  final before = _scoresIn(tx);
  if (before.awardFor(answer) != null) return nothing;
  final after = before.award(answer);
  final run = CelebrationRun._(_celebrationOf(after.awardFor(answer)!, after));
  tx
    ..set(quizScores, after)
    ..set(quizCelebrations, [..._playing(tx.read), run]);
  return run._script(landing);
}

Script _correct(ScriptTransaction tx, AwardId id) {
  final before = _scoresIn(tx);
  final after = before.correct(id);
  if (identical(before, after)) return nothing;
  tx.set(quizScores, after);
  return nothing.keyed(_CelebrationKey(id));
}

Scores _scoresIn(ScriptTransaction tx) {
  final now = tx.read(quizScores);
  if (now.players.isNotEmpty) return now;
  throw StateError(
    "There is no quiz here: the deck has no players, or its ScoreKeeper is "
    "not attached to these signals",
  );
}

/// One celebration a script plays, beside any other.
class CelebrationRun {
  CelebrationRun._(this.celebration);

  /// Who is celebrated.
  final Celebration celebration;

  /// How far it is, from 0 to 1.
  final progress = Signal<double>.constant(
    0,
    debugLabel: "celebration progress",
  );

  /// Whether it plays. It holds only while its script does, so a celebration
  /// that is cut short is gone at once.
  final isShown = Signal<bool>.constant(false, debugLabel: "celebration shown");

  _CelebrationKey get _key => _CelebrationKey(celebration.award!);

  Script _script(Script landing) =>
      progress(1, celebrationLength, curve: Curves.linear)
          .at(0.2, landing, name: "land")
          .withBinding(isShown.bind((_) => true))
          .keyed(_key);
}

/// The award whose celebration is playing under [key], for the take recorder.
@internal
AwardId? celebrationAward(Object? key) =>
    key is _CelebrationKey ? key.award : null;

@immutable
class _CelebrationKey {
  const _CelebrationKey(this.award);

  final AwardId award;

  @override
  bool operator ==(Object other) =>
      other is _CelebrationKey && other.award == award;

  @override
  int get hashCode => Object.hash(_CelebrationKey, award);
}
