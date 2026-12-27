import "package:presentor/presentor.dart";
import "package:presentor/quiz.dart";
import "package:presentor/takes.dart";

/// The editable part of a recorded award and the effect on the standings.
mixin QuizOutcomes on PresentationExtension implements TakeOutcomeEditor {
  /// The roster of the quiz.
  List<Player> get players;

  String _name(Player player) =>
      players.any((other) => other.id != player.id && other.name == player.name)
      ? "${player.name} (${player.id})"
      : player.name;

  @override
  String? describeOutcome(TakeOutcome outcome) {
    if (outcome.operation == TakeScores.correction) return "Award correction";
    if (outcome.operation != TakeScores.award) return null;
    final result = outcome.result;
    final id = result["player"];
    final recipient = players
        .where((p) => p.id == id || p.formerIds.contains(id))
        .firstOrNull;
    return "Award · ${recipient == null ? id : _name(recipient)} · +${result["points"]} · ${result["question"]}";
  }

  @override
  List<StudioParameter<Object>> outcomeFields(TakeOutcome outcome) {
    final result = outcome.result;
    if (outcome.operation != TakeScores.award ||
        players.isEmpty ||
        result["award"] is! int ||
        result["question"] is! String ||
        result["points"] is! int ||
        result["player"] is! String) {
      return const [];
    }
    return [
      StudioParameter.choice(
        "player",
        "Recipient",
        fallback: players.first.id,
        choices: {for (final player in players) player.id: _name(player)},
      ),
      StudioParameter.integer("points", "Points", fallback: 1, min: 1),
    ];
  }

  @override
  OutcomeReview reviewOutcome(
    Deck deck,
    ResolvedOutcome outcome,
    ResolvedTake before,
    ResolvedTake after,
  ) {
    final at = outcome.output ?? Duration.zero;
    final previous = TakeScores.at(before, at, deck);
    final next = TakeScores.at(after, at, deck);
    final serial = outcome.record.result["award"];
    final award = next.awards.where((a) => a.id.serial == serial).firstOrNull;
    if (next.awards.length < previous.awards.length ||
        (award != null && _overlaps(deck, after, outcome.id, award.answer))) {
      return (
        problem:
            "This recipient already has an award for this question during that time.",
        changes: const [],
      );
    }
    return (
      problem: null,
      changes: [
        for (final player in players)
          if (previous.totalOf(player) != next.totalOf(player))
            "${_name(player)}  ·  ${previous.totalOf(player)} → ${next.totalOf(player)}",
      ],
    );
  }

  bool _overlaps(Deck deck, ResolvedTake take, String id, Answer answer) {
    final recipient = players.where((p) => p.id == answer.player).firstOrNull;
    final questions = {answer.question};
    for (final slide in deck.slides) {
      if (slide.question case QuizQuestion(
        :final id,
        :final formerIds,
      ) when id == answer.question) {
        questions
          ..add(slide.id)
          ..addAll(formerIds);
      }
    }
    for (final later in take.outcomes.skipWhile((o) => o.id != id).skip(1)) {
      if (later.output == null || later.corrects == id) return false;
      if (later.record.operation != TakeScores.award) continue;
      final result = later.record.result;
      if (!questions.contains(result["question"])) continue;
      final player = result["player"];
      if (player == answer.player ||
          (recipient?.formerIds.contains(player) ?? false)) {
        return true;
      }
    }
    return false;
  }
}
