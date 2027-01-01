import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";
import "package:presentor/quiz.dart";
import "package:presentor/src/presentation/take_recorder.dart";
import "package:presentor/src/quiz/quiz_scripts.dart" show celebrationAward;
import "package:presentor_timing/takes.dart";

/// One celebration at a fixed point in a recording.
typedef TakeCelebration = ({Celebration celebration, double progress});

/// Records the awards of a deck as they are accepted and corrected, and gives
/// them back as they were at any moment of a take.
class TakeScores implements TakeSource {
  /// Records the awards of [keeper].
  const TakeScores(this.keeper, {this.presentor});

  /// What accepts and corrects the awards.
  final ScoreKeeper keeper;

  /// The host that reports a celebration cut short without a correction.
  final Presentor? presentor;

  static const _name = "scores";

  /// The operation of an accepted award.
  static const award = "award@1";

  /// The operation of a correction of one.
  static const correction = "award.correct@1";

  @override
  String get name => _name;

  @override
  Object? get initial => keeper.value.record.toJson();

  @override
  VoidCallback record(TakeRecorder recorder) {
    var held = _byId(keeper.value);
    final outcomes = <AwardId, String>{};
    void changed() {
      final now = _byId(keeper.value);
      for (final id in held.keys) {
        if (now.containsKey(id)) continue;
        recorder.accept(
          operation: correction,
          result: {"award": id.serial},
          corrects: outcomes[id],
        );
      }
      for (final award in now.values) {
        if (held.containsKey(award.id)) continue;
        final faces = keeper.value.playerOf(award.answer.player)?.faces;
        final earlier = now.values
            .takeWhile((other) => other.id != award.id)
            .where((other) => other.answer.player == award.answer.player)
            .length;
        outcomes[award.id] = recorder.accept(
          operation: TakeScores.award,
          motion: {
            "length": celebrationLength.inMicroseconds,
            if (faces != null && faces.isNotEmpty)
              "face": earlier % faces.length,
          },
          result: {
            "award": award.id.serial,
            "question": award.answer.question,
            "player": award.answer.player,
            "points": award.points,
          },
        );
      }
      held = now;
    }

    final playing = <(ScriptPlayer, String), AwardId>{};
    final stop = presentor?.listen((told) {
      if (told is! PresentationScriptEvent || told.isReview) return;
      final PresentationScriptEvent(:player, :event) = told;
      if (event.isReplay) return;
      final key = (player, event.id);
      if (event is ScriptStarted) {
        final id = celebrationAward(event.key);
        if (id != null && held.containsKey(id)) playing[key] = id;
        return;
      }
      if (event is! ScriptEnded) return;
      final id = playing.remove(key);
      if (id == null || event.status == ScriptStatus.finished) return;
      if (!held.containsKey(id)) return;
      if (outcomes[id] case final outcome?) {
        recorder.cancel(outcome, reason: event.status.name);
      }
    });
    keeper.addListener(changed);
    return () {
      stop?.call();
      keeper.removeListener(changed);
    };
  }

  static Map<AwardId, Award> _byId(Scores scores) => {
    for (final award in scores.awards) award.id: award,
  };

  /// Samples recorded celebrations without accepting an answer or starting
  /// a ticker. A trim can begin partway through several of them at once.
  static List<TakeCelebration> celebrationsAt(
    ResolvedTake take,
    Duration output,
    Scores scores,
  ) {
    final segment = take.segmentAt(output);
    if (segment == null || scores.awards.isEmpty) return const [];
    final source = segment.sourceAt(output);
    final stopped = <String, Duration>{
      for (final stop in take.take.records.whereType<TakeCancel>())
        if (take.take.outcomes[stop.target] case final start?)
          stop.target: stop.at - start.at,
    };
    final held = _byId(scores);
    final shown = <TakeCelebration>[];
    for (final outcome in take.standingAt(output)) {
      final record = outcome.record;
      if (record.operation != award) continue;
      final limit = stopped[outcome.id];
      if (limit != null && source - outcome.source >= limit) continue;
      final serial = record.result["award"];
      final length = record.motion?["length"];
      if (serial is! int || length is! int || length <= 0) continue;
      final accepted = held[AwardId(serial)];
      if (accepted == null) continue;
      final player = scores.playerOf(accepted.answer.player);
      if (player == null) continue;
      final age = _age(
        take.take,
        outcome.source,
        source,
        played: take.take.playedBetween,
      );
      if (age == null || age.isNegative || age.inMicroseconds >= length) {
        continue;
      }
      final face = record.motion?["face"];
      shown.add((
        celebration: Celebration(
          player: player,
          award: accepted.id,
          points: accepted.points,
          face: face is int && face >= 0 && face < player.faces.length
              ? player.faces[face]
              : null,
        ),
        progress: age.inMicroseconds / length,
      ));
    }
    return shown;
  }

  /// The changes of the scores before [output] that a [Scoreboard] still
  /// glides for there, the oldest first.
  ///
  /// A slide shows the scores it comes on with at once, so what changed
  /// before it did moves nothing.
  static List<ScoreChange> changesAt(
    ResolvedTake take,
    Duration output,
    Deck deck,
  ) {
    final segment = take.segmentAt(output);
    if (segment == null) return const [];
    final source = segment.sourceAt(output);
    final cameOn = _cameOn(take.take, segment.visit);
    final changes = <ScoreChange>[];
    var later = Duration.zero;
    for (final outcome in take.happenedBy(output).reversed) {
      final operation = outcome.record.operation;
      if (operation != award && operation != correction) continue;
      if (outcome.source < cameOn) break;
      final ago = _age(
        take.take,
        outcome.source,
        source,
        played: (from, to) => to - from,
      );
      if (ago == null || ago - later >= RecordedScores.glide) break;
      later = ago;
      final before = at(take, outcome.output! - _tick, deck);
      changes.insert(0, (before: before, ago: ago));
    }
    return changes;
  }

  static const _tick = Duration(microseconds: 1);

  /// When the slide that [visit] shows came on, on the clock of [take].
  static Duration _cameOn(PerformanceTake take, TakeVisit visit) {
    var first = visit;
    for (final earlier in take.visits.reversed) {
      if (earlier.at >= first.at) continue;
      if (earlier.slide != visit.slide) break;
      first = earlier;
    }
    return first.at;
  }

  /// How long what started at [from] has gone on at [to], or null when a
  /// review hides it or it was left for good. [played] says how much of a
  /// stretch outside a review counts.
  static Duration? _age(
    PerformanceTake take,
    Duration from,
    Duration to, {
    required Duration Function(Duration from, Duration to) played,
  }) {
    var (elapsed, since) = (Duration.zero, from);
    Duration? parked;
    for (final visit in take.visits) {
      if (visit.at <= from) continue;
      if (visit.at > to) break;
      if (visit.entry == VisitEntry.back && parked == null) {
        parked = visit.at;
        elapsed += played(since, parked);
      }
      if (parked == null) continue;
      if (visit.entry == VisitEntry.jump || visit.entry == VisitEntry.restart) {
        return null;
      }
      if (visit.entry != VisitEntry.resume) continue;
      since = visit.at;
      parked = null;
    }
    return parked == null ? elapsed + played(since, to) : null;
  }

  /// The scores of [deck] at [output] of [take]: those it started with and
  /// the recorded awards that hold by then, for the points they earned.
  static Scores at(ResolvedTake take, Duration output, Deck deck) {
    final before = switch (take.take.manifest.initial[_name]) {
      null => ScoreRecord(),
      final json => _read(json),
    };
    final awards = {for (final award in before.awards) award.id.serial: award};
    final outcomes = take.take.outcomes;
    for (final outcome in take.happenedBy(output)) {
      final result = outcome.record.result;
      switch (outcome.record.operation) {
        case award:
          if (result case {
            "award": final int serial,
            "question": final String question,
            "player": final String player,
            "points": final int points,
          }) {
            awards[serial] = Award(
              id: AwardId(serial),
              answer: Answer(question: question, player: player),
              points: points,
            );
          }
        case correction:
          final target = outcomes[outcome.corrects]?.result ?? result;
          awards.remove(target["award"]);
      }
    }
    return Scores.forDeck(
      players: Quiz.of(deck)?.players ?? const [],
      slides: deck.slides,
      record: ScoreRecord(
        awards: awards.values,
        nextAward: awards.keys.fold(
          before.nextAward,
          (next, serial) => serial < next ? next : serial + 1,
        ),
        unresolved: before.unresolved,
      ),
    );
  }

  static ScoreRecord _read(Object json) {
    try {
      return ScoreRecord.fromJson(json);
    } on FormatException {
      return ScoreRecord();
    }
  }
}
