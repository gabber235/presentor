import "package:flutter/foundation.dart";
import "package:presentor/src/quiz/question.dart";

/// A question with an [id] of its own, for one whose slide may be renamed
/// or that several slides ask together, such as a photo and its answer.
///
/// A plain [Question] is known by the id of its slide.
class QuizQuestion extends Question {
  /// Creates the question [id], worth [points].
  const QuizQuestion(
    this.id, {
    super.points,
    super.accepting,
    super.landing,
    this.formerIds = const {},
  });

  /// What awards remember the question by. It never shows on screen.
  final String id;

  /// Ids the question had before, such as that of its old slide, so awards
  /// remembered under them still belong to it.
  final Set<String> formerIds;
}

/// One player's answer to one question, by ids that hold when a name, a
/// slide or their order changes.
@immutable
class Answer {
  /// The answer of player [player] to question [question].
  const Answer({required this.question, required this.player});

  /// The id of the question.
  final String question;

  /// The id of the player.
  final String player;

  @override
  bool operator ==(Object other) =>
      other is Answer && other.question == question && other.player == player;

  @override
  int get hashCode => Object.hash(question, player);

  @override
  String toString() => "Answer($question, $player)";
}

/// Identifies one accepted award. The same answer awarded again after a
/// correction gets a new id, and an id is never used twice in one show.
extension type const AwardId(int serial) {}

/// The fact that an answer was accepted as right and what it earned then.
/// Changing what the question is worth later leaves it as it is.
@immutable
class Award {
  /// The award [id] of [points] for [answer].
  const Award({required this.id, required this.answer, required this.points});

  /// Which award this is.
  final AwardId id;

  /// Who answered what.
  final Answer answer;

  /// What the answer earned when it was accepted.
  final int points;

  @override
  bool operator ==(Object other) =>
      other is Award &&
      other.id == id &&
      other.answer == answer &&
      other.points == points;

  @override
  int get hashCode => Object.hash(id, answer, points);

  @override
  String toString() => "Award(${id.serial}, $answer, $points)";
}

/// What a [ScoreMemory] keeps of a show.
@immutable
class ScoreRecord {
  /// The accepted [awards], the serial the [nextAward] gets, and the
  /// [unresolved] marks of an older file.
  ScoreRecord({
    Iterable<Award> awards = const [],
    this.nextAward = 1,
    Iterable<Answer> unresolved = const [],
  }) : awards = List.unmodifiable(awards),
       unresolved = Set.unmodifiable(unresolved);

  /// The marks of a file from before awards had ids: the names of the
  /// players marked on each slide, by slide id. They hold no points, so all
  /// of them are unresolved until a deck says what they were worth.
  ScoreRecord.fromMarks(Map<String, Iterable<String>> marks)
    : this(
        unresolved: [
          for (final MapEntry(key: slide, value: names) in marks.entries)
            for (final name in names) Answer(question: slide, player: name),
        ],
      );

  /// Reads what [toJson] gave, or the marks of an older file.
  ///
  /// Throws a [FormatException] for anything else.
  factory ScoreRecord.fromJson(Object? json) => switch (json) {
    {
      "version": 2,
      "nextAward": final int next,
      "awards": final List<Object?> awards,
      "unresolved": final List<Object?> unresolved,
    } =>
      ScoreRecord(
        nextAward: next,
        awards: awards.map(_award),
        unresolved: unresolved.map(_answer),
      ).._check(),
    {"marks": final Map<String, Object?> marks}
        when !json.containsKey("version") =>
      ScoreRecord.fromMarks(marks.map(_marks)),
    _ => throw const FormatException("Not a scores file this version reads"),
  };

  /// The awards that hold, in the order they were accepted.
  final List<Award> awards;

  /// The serial of the next award, past every one given out before.
  final int nextAward;

  /// Marks of an older file whose slide or player the deck does not know.
  /// They count for nothing and are kept, so none is lost unseen.
  final Set<Answer> unresolved;

  /// This record as JSON, for [ScoreRecord.fromJson].
  Map<String, Object?> toJson() => {
    "version": 2,
    "nextAward": nextAward,
    "awards": [
      for (final award in awards)
        {
          "id": award.id.serial,
          "question": award.answer.question,
          "player": award.answer.player,
          "points": award.points,
        },
    ],
    "unresolved": [
      for (final answer in unresolved)
        {"question": answer.question, "player": answer.player},
    ],
  };

  void _check() {
    if (nextAward < 1) throw const FormatException("The next id is below 1");
    final ids = awards.map((award) => award.id.serial).toSet();
    final answers = awards.map((award) => award.answer).toSet();
    if (ids.length != awards.length || answers.length != awards.length) {
      throw const FormatException("An award is there twice");
    }
    if (ids.any((id) => id < 1 || id >= nextAward)) {
      throw const FormatException("An award has an id not given out yet");
    }
  }

  static Award _award(Object? json) => switch (json) {
    {"id": final int id, "points": final int points} => Award(
      id: AwardId(id),
      answer: _answer(json),
      points: points,
    ),
    _ => throw const FormatException("Not an award"),
  };

  static Answer _answer(Object? json) => switch (json) {
    {"question": final String question, "player": final String player} =>
      Answer(question: question, player: player),
    _ => throw const FormatException("Not an answer"),
  };

  static MapEntry<String, List<String>> _marks(String slide, Object? names) =>
      switch (names) {
        final List<Object?> names when names.every((name) => name is String) =>
          MapEntry(slide, names.cast()),
        _ => throw const FormatException("Not a list of players"),
      };
}
