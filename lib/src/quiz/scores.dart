import "dart:math";

import "package:collection/collection.dart";
import "package:flutter/foundation.dart" hide mergeSort;
import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";
import "package:presentor/quiz.dart";

/// Someone who answers the questions of a deck ([Quiz.players]), such as a
/// team or a member of the audience.
@immutable
class Player {
  /// Creates the player called [name], shown in [color], with pictures of
  /// them in [faces]. Without an [id] their name is it.
  const Player(
    this.name, {
    required this.color,
    this.faces = const [],
    String? id,
    this.formerIds = const {},
  }) : id = id ?? name;

  /// What awards remember the player by. It never shows on screen, so an id
  /// of its own lets a [name] change, and lets two players share one.
  final String id;

  /// Ids the player had before, such as an old name, so awards remembered
  /// under them still belong to them.
  final Set<String> formerIds;

  /// What the player is called on screen.
  final String name;

  /// The colour that marks the player, such as on the [Scoreboard].
  final Color color;

  /// Pictures of the player, or none. Their celebrations show them in turn,
  /// and the [Scoreboard] the first.
  final List<ImageProvider> faces;

  @override
  String toString() => "Player($name)";
}

/// A player's total and place in [Scores.ranking].
typedef PlayerScore = ({Player player, int total, int rank});

/// Which answers of a deck were accepted as right, and the totals that
/// follow from them.
///
/// A value: [award], [correct] and [cleared] make new scores. An [Award]
/// keeps what it earned, so a question whose worth, slide or place changes
/// leaves the totals as they are.
@immutable
class Scores {
  /// The scores of [players] on the questions of [slides], with what
  /// [record] remembers.
  ///
  /// Awards remembered under a former id move to the id of today. A mark of
  /// an older file ([ScoreRecord.unresolved]) becomes an award worth what
  /// its question is worth now, or stays unresolved when the deck has no
  /// such question or player.
  ///
  /// Throws an [ArgumentError] when an id is empty or stands for two players
  /// or two questions. Slides may share a [QuizQuestion] worth the same.
  factory Scores.forDeck({
    required List<Player> players,
    required List<Slide> slides,
    ScoreRecord? record,
    int revision = 0,
  }) {
    final questions = {for (final slide in slides) slide.id: ?slide.question};
    final playerIds = _Ids("players");
    for (final player in players) {
      playerIds.add(player.id, former: player.formerIds);
    }
    final questionIds = _Ids("slides");
    final asked = <String, Question>{};
    for (final MapEntry(key: slide, value: question) in questions.entries) {
      final id = _idOf(slide, question);
      final same = asked[id];
      if (same == null) {
        questionIds.add(id, former: _formerIdsOf(question));
      } else if (same is! QuizQuestion ||
          question is! QuizQuestion ||
          same.points != question.points ||
          !setEquals(same.formerIds, question.formerIds)) {
        throw ArgumentError.value(id, "slides", "Two questions share an id");
      }
      asked[id] = question;
    }
    for (final MapEntry(key: slide, value: question) in questions.entries) {
      questionIds.alias(slide, _idOf(slide, question));
    }
    return Scores._(
      players: List.unmodifiable(players),
      questions: Map.unmodifiable(questions),
      record: _resolve(
        record ?? ScoreRecord(),
        players: playerIds,
        questions: questionIds,
        asked: asked,
      ),
      revision: revision,
    );
  }

  const Scores._({
    required this.players,
    required this.questions,
    required this.record,
    required this.revision,
  });

  /// No players and no questions, as outside a deck with players.
  static final none = Scores._(
    players: const [],
    questions: const {},
    record: ScoreRecord(),
    revision: 0,
  );

  /// The scores of the deck around [context], or [none] outside one. The
  /// caller rebuilds when they change.
  static Scores of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ScoresScope>()?.scores ?? none;

  /// The players, in the order the deck gives them.
  final List<Player> players;

  /// The question of every slide that asks one, by slide id.
  final Map<String, Question> questions;

  /// The awards behind these scores, as a [ScoreMemory] keeps them.
  final ScoreRecord record;

  /// How many changes led to these scores. Of two scores of one show the
  /// higher one is the later, which tells a new decision from an old picture
  /// that is shown again. A [ScoreMemory] does not keep it.
  final int revision;

  /// The awards that hold, in the order they were accepted.
  List<Award> get awards => record.awards;

  /// Whether the award [id] holds.
  bool holds(AwardId id) => awards.any((award) => award.id == id);

  /// The ids of the players marked on each slide with a question, by slide
  /// id. A slide where nobody is marked is left out.
  Map<String, Set<String>> get marks => {
    for (final slide in questions.keys)
      if (markedOn(slide) case final marked when marked.isNotEmpty)
        slide: {for (final player in marked) player.id},
  };

  /// The question of the slide [slideId], when it takes answers: it asks a
  /// question and the deck has players.
  Question? questionOf(String slideId) =>
      players.isEmpty ? null : questions[slideId];

  /// The player the digit key [digit] marks: 1 for the first player. The
  /// keys reach the first nine; the presenter view marks every player.
  Player? playerOfDigit(int digit) =>
      digit < 1 || digit > 9 ? null : players.elementAtOrNull(digit - 1);

  /// The player with the id [id], or `null` when the deck has none.
  Player? playerOf(String id) =>
      players.firstWhereOrNull((player) => player.id == id);

  /// Which of the [Player.faces] the celebration of [award] shows: the next
  /// one for each award its player held before it, or `null` for a player
  /// without faces.
  @internal
  int? faceIndexOf(Award award) {
    final faces = playerOf(award.answer.player)?.faces;
    if (faces == null || faces.isEmpty) return null;
    final earlier = awards
        .takeWhile((other) => other.id != award.id)
        .where((other) => other.answer.player == award.answer.player)
        .length;
    return earlier % faces.length;
  }

  /// The answer [player] gives on slide [slideId].
  ///
  /// Throws an [ArgumentError] when the slide takes no answers or [player]
  /// is not one of [players].
  Answer answerOn(String slideId, Player player) {
    final question = questionOf(slideId);
    if (question == null) {
      throw ArgumentError.value(slideId, "slideId", "The slide asks nothing");
    }
    if (playerOf(player.id) == null) {
      throw ArgumentError.value(player, "player", "Not a player of the deck");
    }
    return Answer(question: _idOf(slideId, question), player: player.id);
  }

  /// The question [answer] is for, or `null` when the deck has none.
  Question? questionFor(Answer answer) => questions.entries
      .firstWhereOrNull((e) => _idOf(e.key, e.value) == answer.question)
      ?.value;

  /// The award that holds for [answer], or `null` when there is none.
  Award? awardFor(Answer answer) =>
      awards.firstWhereOrNull((award) => award.answer == answer);

  /// Whether [player] is marked as having answered slide [slideId] right.
  bool isMarked(String slideId, Player player) {
    final question = questions[slideId];
    if (question == null) return false;
    final id = _idOf(slideId, question);
    return awardFor(Answer(question: id, player: player.id)) != null;
  }

  /// The players marked on slide [slideId], in the order of [players].
  List<Player> markedOn(String slideId) => [
    for (final player in players)
      if (isMarked(slideId, player)) player,
  ];

  /// What [player] earned over every award that holds.
  int totalOf(Player player) => awards
      .where((award) => award.answer.player == player.id)
      .map((award) => award.points)
      .sum;

  /// Every player with their total, highest first. Players with the same
  /// total share a rank and keep the order of [players].
  List<PlayerScore> get ranking {
    final totals = [
      for (final player in players) (player: player, total: totalOf(player)),
    ];
    final sorted = [...totals];
    mergeSort(sorted, compare: (a, b) => b.total.compareTo(a.total));
    return [
      for (final score in sorted)
        (
          player: score.player,
          total: score.total,
          rank: 1 + totals.where((other) => other.total > score.total).length,
        ),
    ];
  }

  /// These scores with [answer] accepted as right, for what its question is
  /// worth now. The same scores when an award already holds for it.
  ///
  /// Throws an [ArgumentError] when the deck has no such question or player.
  Scores award(Answer answer) {
    if (awardFor(answer) != null) return this;
    if (playerOf(answer.player) == null) {
      throw ArgumentError.value(answer, "answer", "Not a player of the deck");
    }
    final question = questionFor(answer);
    if (question == null) {
      throw ArgumentError.value(answer, "answer", "Not a question of the deck");
    }
    final award = Award(
      id: AwardId(record.nextAward),
      answer: answer,
      points: question.points,
    );
    return _with(
      ScoreRecord(
        awards: [...awards, award],
        nextAward: record.nextAward + 1,
        unresolved: record.unresolved,
      ),
    );
  }

  /// These scores without the award [id]. The same scores when it does not
  /// hold any more, so a late correction never takes a later award of the
  /// same answer.
  Scores correct(AwardId id) {
    if (!holds(id)) return this;
    return _with(
      ScoreRecord(
        awards: awards.where((award) => award.id != id),
        nextAward: record.nextAward,
        unresolved: record.unresolved,
      ),
    );
  }

  /// These scores with [player] awarded for slide [slideId] when they were
  /// not, and that award corrected when they were.
  ///
  /// Throws an [ArgumentError] as [answerOn] does.
  Scores toggled(String slideId, Player player) {
    final answer = answerOn(slideId, player);
    return switch (awardFor(answer)) {
      final award? => correct(award.id),
      null => award(answer),
    };
  }

  /// These scores with no award and no unresolved mark. Ids given out before
  /// stay used.
  Scores cleared() => _with(ScoreRecord(nextAward: record.nextAward));

  /// These awards for [players] on the questions of [slides], such as after
  /// a hot reload changed the deck.
  Scores forDeck({
    required List<Player> players,
    required List<Slide> slides,
  }) => Scores.forDeck(
    players: players,
    slides: slides,
    record: record,
    revision: revision + 1,
  );

  /// These scores with the awards of [last], an earlier show of the same
  /// deck.
  Scores resumed(Scores last) => holding(last.record);

  /// These scores with the awards of [record], which the same deck gave.
  @internal
  Scores holding(ScoreRecord record) => _with(record);

  /// These scores with the awards another view of the show gave and took back
  /// since both agreed. An answer has one award, and one that comes in under
  /// an id that is in use gets the next.
  @internal
  Scores merged({required List<Award> given, required Set<Answer> takenBack}) {
    final merged = [
      for (final award in awards)
        if (!takenBack.contains(award.answer)) award,
    ];
    var next = record.nextAward;
    for (final award in given) {
      if (merged.any((other) => other.answer == award.answer)) continue;
      final isTaken = merged.any((other) => other.id == award.id);
      final id = isTaken ? AwardId(next) : award.id;
      next = max(next, id.serial + 1);
      merged.add(Award(id: id, answer: award.answer, points: award.points));
    }
    return _with(
      ScoreRecord(
        awards: merged,
        nextAward: next,
        unresolved: record.unresolved,
      ),
    );
  }

  Scores _with(ScoreRecord record) => Scores._(
    players: players,
    questions: questions,
    record: record,
    revision: revision + 1,
  );

  static String _idOf(String slide, Question question) =>
      question is QuizQuestion ? question.id : slide;

  static Set<String> _formerIdsOf(Question question) =>
      question is QuizQuestion ? question.formerIds : const {};

  static ScoreRecord _resolve(
    ScoreRecord record, {
    required _Ids players,
    required _Ids questions,
    required Map<String, Question> asked,
  }) {
    Answer today(Answer answer) => Answer(
      question: questions[answer.question] ?? answer.question,
      player: players[answer.player] ?? answer.player,
    );

    final awards = <Answer, Award>{};
    for (final award in record.awards) {
      final answer = today(award.answer);
      awards.putIfAbsent(
        answer,
        () => Award(id: award.id, answer: answer, points: award.points),
      );
    }
    var next = record.nextAward;
    final unresolved = <Answer>[];
    for (final mark in record.unresolved) {
      final answer = today(mark);
      final question = asked[answer.question];
      if (question == null || players[mark.player] == null) {
        unresolved.add(mark);
        continue;
      }
      awards.putIfAbsent(
        answer,
        () =>
            Award(id: AwardId(next++), answer: answer, points: question.points),
      );
    }
    return ScoreRecord(
      awards: awards.values,
      nextAward: next,
      unresolved: unresolved,
    );
  }
}

/// The ids of today by every id they are or were known by.
class _Ids {
  _Ids(this._argument);

  final String _argument;
  final _today = <String, String>{};

  String? operator [](String id) => _today[id];

  void add(String id, {required Set<String> former}) {
    for (final known in {id, ...former}) {
      if (known.isEmpty) {
        throw ArgumentError.value(known, _argument, "An id is empty");
      }
      if (_today.containsKey(known)) {
        throw ArgumentError.value(known, _argument, "An id is used twice");
      }
      _today[known] = id;
    }
  }

  void alias(String known, String id) => _today.putIfAbsent(known, () => id);
}

/// Keeps the [Scores] of a presentation: the one place that accepts and
/// corrects awards. It remembers every change in [memory] at once, so a
/// restart of the app continues with the same scores.
///
/// A [Quiz] owns one for its deck's players and provides its scores
/// to the slides with a [ScoresScope].
class ScoreKeeper extends ChangeNotifier implements ValueListenable<Scores> {
  /// Keeps the scores of [players] on the questions of [slides]. What
  /// [memory] remembers of the last show is where they [start], or what
  /// [last] offers. Marks of an older file become awards.
  ///
  /// Throws an [ArgumentError] for a deck [Scores.forDeck] refuses.
  ScoreKeeper({
    required List<Player> players,
    required List<Slide> slides,
    this.memory = ScoreMemory.none,
    ScoreStart start = ScoreStart.fresh,
  }) {
    final record = players.isEmpty ? null : memory.read();
    final last = Scores.forDeck(
      players: players,
      slides: slides,
      record: record,
    );
    switch (start) {
      case ScoreStart.fresh:
        _value = Scores.forDeck(players: players, slides: slides);
        _last = last;
      case ScoreStart.lastScores:
        _value = last;
    }
    if (record == null) return;
    if (start == ScoreStart.lastScores) _rememberResolved(record.unresolved);
    if (last.record.unresolved case final left when left.isNotEmpty) {
      debugPrint(
        "Presentor: ${left.length} remembered marks belong to no question or "
        "player of this deck: ${left.join(", ")}. They count for nothing "
        "until a formerIds of a Player or QuizQuestion names them.",
      );
    }
  }

  /// Where the awards are kept between runs.
  final ScoreMemory memory;

  late Scores _value;
  Scores? _last;
  Exception? _saveProblem;
  final _attached = <Signals>{};

  @override
  Scores get value => _value;

  /// The scores of the last show, to go on with instead of these. `null`
  /// once this show gave a point, and when there is nothing to go on with.
  Scores? get last {
    final last = _last;
    if (last == null || last.awards.isEmpty) return null;
    return _value.record.nextAward == 1 ? last : null;
  }

  /// Why [memory] does not have the scores as they are now, or null when it
  /// does. The next change tries again.
  Exception? get saveProblem => _saveProblem;

  /// Lets scripts such as [awardAnswer] change these scores through [signals],
  /// until the function that comes back is called.
  ///
  /// [quizScores] always shows [value] there. An older picture that is put
  /// back, such as by a jump, a review or a seek, takes no award away and
  /// brings no corrected one back.
  VoidCallback attach(Signals signals) {
    _attached.add(signals);
    signals.set(quizScores, _value);
    final subscription = signals.listen(quizScores, (_, scores) {
      if (identical(scores, _value)) return;
      if (scores.revision > _value.revision) return _change(scores);
      signals.set(quizScores, _value);
    });
    return () {
      _attached.remove(signals);
      signals.cancelSubscription(subscription);
    };
  }

  void _publish() {
    for (final signals in _attached.toList()) {
      if (identical(signals.read(quizScores), _value)) continue;
      signals.set(quizScores, _value);
    }
    notifyListeners();
  }

  /// Accepts [answer] as right. Returns the new award, or `null` when one
  /// already holds.
  ///
  /// Throws an [ArgumentError] as [Scores.award] does.
  Award? award(Answer answer) {
    if (_value.awardFor(answer) != null) return null;
    _change(_value.award(answer));
    return _value.awardFor(answer);
  }

  /// Takes back the award [id]. Returns whether it still held.
  bool correct(AwardId id) {
    final corrected = _value.correct(id);
    if (identical(corrected, _value)) return false;
    _change(corrected);
    return true;
  }

  /// Awards [player] for slide [slideId], or corrects the award that holds.
  /// Returns whether [player] is marked now.
  ///
  /// Throws an [ArgumentError] as [Scores.answerOn] does.
  bool toggle(String slideId, Player player) {
    _change(_value.toggled(slideId, player));
    return _value.isMarked(slideId, player);
  }

  /// Forgets every award, here and in [memory].
  void clear() => _change(_value.cleared());

  /// Follows a deck whose [players] or [slides] changed, such as after a
  /// hot reload, keeping the awards.
  void updateDeck({
    required List<Player> players,
    required List<Slide> slides,
  }) {
    final before = _value.record.unresolved;
    _value = _value.forDeck(players: players, slides: slides);
    _last = _last?.forDeck(players: players, slides: slides);
    _rememberResolved(before);
    _publish();
  }

  void _rememberResolved(Set<Answer> before) {
    if (before.length == _value.record.unresolved.length) return;
    _remember();
  }

  void _remember() {
    try {
      memory.write(_value.record);
      _saveProblem = null;
    } on Exception catch (error) {
      debugPrint("Presentor: the scores cannot be saved: $error");
      _saveProblem = error;
    }
  }

  void _change(Scores scores) {
    _value = scores;
    _remember();
    _publish();
  }

  /// The keeper of the presentation around [context], to change its scores,
  /// or `null` outside a presentation, such as in a still of a slide.
  static ScoreKeeper? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<ScoresScope>()?.keeper;
}

/// The scores a take had until [ago].
typedef ScoreChange = ({Scores before, Duration ago});

/// What moves at one moment of a take: the celebrations and the totals that
/// just changed, so a still shows them as far as they were.
@immutable
class RecordedScores {
  /// Creates what moves at one moment.
  const RecordedScores({required this.progress, required this.changes});

  /// How long a [Scoreboard] takes to glide to a new total.
  static final glide = 700.ms;

  /// How far each celebration is, by its award.
  final Map<AwardId, double> progress;

  /// The changes a [Scoreboard] still glides for, the oldest first.
  final List<ScoreChange> changes;

  /// How far [value] of the scores, which are [scores] now, has glided along
  /// [curve] as a live [Scoreboard] glides: from where it is when it changes.
  double glided(
    double Function(Scores scores) value,
    Scores scores, {
    required Curve curve,
  }) {
    if (changes.isEmpty) return value(scores);
    var begin = value(changes.first.before);
    var (end, since) = (begin, Duration.zero);
    double at(Duration ago) {
      final passed = (since - ago).inMicroseconds / glide.inMicroseconds;
      return begin + (end - begin) * curve.transform(passed.clamp(0, 1));
    }

    for (final (index, (before: _, :ago)) in changes.indexed) {
      final isLast = index == changes.length - 1;
      final next = value(isLast ? scores : changes[index + 1].before);
      if (next == end) continue;
      (begin, end, since) = (at(ago), next, ago);
    }
    return at(Duration.zero);
  }
}

/// Provides the [Scores] of a deck to the slides and widgets below it.
///
/// A [Presentation] provides the live scores with their [keeper]; a still
/// of a slide ([Deck.buildSlide]) provides the deck's players with nobody
/// marked, so a [Scoreboard] shows every player at nothing.
class ScoresScope extends InheritedWidget {
  /// Provides [scores], kept by [keeper] when they can change, to [child].
  const ScoresScope({
    required this.scores,
    required super.child,
    this.keeper,
    this.recorded,
    super.key,
  });

  /// The scores below.
  final Scores scores;

  /// What changes [scores], or `null` when they are fixed.
  final ScoreKeeper? keeper;

  /// What moves in a still of a take, or null during a live show.
  final RecordedScores? recorded;

  @override
  bool updateShouldNotify(ScoresScope oldWidget) =>
      !identical(scores, oldWidget.scores) ||
      keeper != oldWidget.keeper ||
      recorded != oldWidget.recorded;
}
