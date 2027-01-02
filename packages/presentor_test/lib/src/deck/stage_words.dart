import "dart:io";

import "package:presentor/presentor.dart";
import "package:presentor_test/src/deck/deck_places.dart";
import "package:presentor_test/src/deck/deck_session.dart";
import "package:presentor_test/src/moment.dart";

/// What is said on a stage and how long that, its motion and its rehearsals
/// take.
class StageWords {
  /// The words [says] of a stage with the key [key], with its times.
  const StageWords({
    required this.key,
    required this.says,
    required this.aloud,
    required this.moves,
    required this.planned,
    required this.usually,
    required this.what,
  });

  /// The key of the stage.
  final String key;

  /// Its notes, in one line.
  final String says;

  /// How long they take to read aloud.
  final Duration aloud;

  /// How long it moves.
  final Duration moves;

  /// The time planned for it, or null without a plan.
  final Duration? planned;

  /// The time it usually takes in rehearsals, or null without any.
  final Duration? usually;

  /// What moves in it, by name.
  final List<String> what;

  /// Every time in one line, where the stage stays [up] because of its [hold].
  String times({required Duration up, required String? hold}) => [
    "moves ${formatSeconds(moves)}",
    "up ${formatSeconds(up)}${hold == null ? "" : " (hold, $hold)"}",
    if (planned case final planned?) "plan ${planned.clock}" else "no plan",
    if (aloud > Duration.zero) "read aloud ${aloud.clock}",
    if (usually case final usually?) "usually ${usually.clock}",
  ].join(", ");

  /// The words and times as JSON.
  Map<String, Object?> toJson() => {
    "key": key,
    "says": says,
    "readAloudMs": aloud.inMilliseconds,
    "movesMs": moves.inMilliseconds,
    "moves": what,
    "plannedMs": ?planned?.inMilliseconds,
    "rehearsedMs": ?usually?.inMilliseconds,
  };
}

/// Reads what is said on the stages of a talk.
extension SessionWords on DeckSession {
  /// Gives the words of every stage, with the rehearsals of the talk.
  Future<StageWords Function(AskedStage)> stageWords() async {
    final history = switch (request.rehearsals) {
      final path? when File(path).existsSync() => await tester.runAsync(
        () => RehearsalFile(path).load(),
      ),
      _ => null,
    };
    return (asked) {
      final step = play.steps(asked.slide)[asked.stage];
      final key = play.stageKey(asked.slide, asked.stage);
      return StageWords(
        key: key,
        says: [
          for (final note in step.notes)
            (request.reveal ? note : note.covered).text,
        ].join(" ").replaceAll(RegExp(r"\s+"), " "),
        aloud: step.notes.readAloud,
        moves: step.duration,
        planned: step.planned,
        usually: history?.usually(key),
        what: step.moves,
      );
    };
  }
}

/// The words a minute a calm speaker says.
const _wordsAMinute = 150;

/// The notes of a step.
extension NotesAloud on List<ScriptNote> {
  /// About how long it takes to say them word for word, which tells notes
  /// that do not fit their plan before a rehearsal does.
  Duration get readAloud {
    final words = fold(0, (sum, note) => sum + note.text.words);
    return Duration(seconds: (words * 60 / _wordsAMinute).ceil());
  }
}

/// Text a person reads.
extension Words on String {
  /// How many words it has.
  int get words =>
      RegExp(r"\S*[\p{L}\p{N}]\S*", unicode: true).allMatches(this).length;

  /// At most [length] letters of it, with dots where the rest was.
  String shortTo(int length) =>
      this.length <= length ? this : "${substring(0, length - 3)}...";
}

/// A time a person reads.
extension Clock on Duration {
  /// Minutes and seconds, such as `1:05`.
  String get clock => "$inMinutes:${"${inSeconds % 60}".padLeft(2, "0")}";
}
