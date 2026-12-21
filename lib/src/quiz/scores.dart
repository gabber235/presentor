import "dart:convert";

import "package:collection/collection.dart";
import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";
import "package:presentor/src/platform/files.dart";
import "package:presentor/src/platform/settings_folder.dart";

/// Someone who answers the questions of a deck ([Deck.players]), such as a
/// team or a member of the audience.
@immutable
class Player {
  /// Creates the player called [name], shown in [color], with pictures of
  /// them in [faces].
  const Player(this.name, {required this.color, this.faces = const []});

  /// What the player is called on screen. Every player of a deck has a
  /// name of their own, which the deck's remembered scores are kept by.
  final String name;

  /// The colour that marks the player, such as on the [Scoreboard].
  final Color color;

  /// Pictures of the player, or none. A celebration shows one picked at
  /// random, and the [Scoreboard] the first.
  final List<ImageProvider> faces;

  @override
  String toString() => "Player($name)";
}

/// The most players a deck can have: one per digit key, 1 to 9.
const maxPlayers = 9;

/// A player's total and place in [Scores.ranking].
typedef PlayerScore = ({Player player, int total, int rank});

/// Who answered which question of a deck right, and the totals that follow
/// from it.
///
/// A value: [toggled] and [cleared] make new scores. What is kept is only
/// who was marked on which slide, by slide id ([Slide.id]) and player name;
/// the points and totals follow from the deck's questions, so changing what
/// a question is worth changes the totals too. Marks on a slide that asks
/// nothing (any more) count for nothing.
@immutable
class Scores {
  /// The scores of [players] on the questions of [slides], with [marks]:
  /// the names of the players marked on each slide, by slide id.
  ///
  /// Throws an [ArgumentError] when a name is empty or taken twice, or when
  /// there are more than [maxPlayers] players.
  factory Scores.forDeck({
    required List<Player> players,
    required List<Slide> slides,
    Map<String, Set<String>> marks = const {},
  }) {
    if (players.length > maxPlayers) {
      throw ArgumentError.value(
        players.length,
        "players",
        "A deck has at most $maxPlayers players, one per digit key",
      );
    }
    final names = <String>{};
    for (final player in players) {
      if (player.name.isEmpty) {
        throw ArgumentError.value(player.name, "players", "A name is empty");
      }
      if (!names.add(player.name)) {
        throw ArgumentError.value(
          player.name,
          "players",
          "Two players are called the same",
        );
      }
    }
    return Scores._(
      players: List.unmodifiable(players),
      questions: Map.unmodifiable({
        for (final slide in slides) slide.id: ?slide.question,
      }),
      marks: Map.unmodifiable({
        for (final MapEntry(:key, :value) in marks.entries)
          if (value.isNotEmpty) key: Set<String>.unmodifiable(value),
      }),
    );
  }

  const Scores._({
    required this.players,
    required this.questions,
    required this.marks,
  });

  /// No players and no questions, as outside a deck with players.
  static const none = Scores._(players: [], questions: {}, marks: {});

  /// The scores of the deck around [context], or [none] outside one. The
  /// caller rebuilds when they change.
  static Scores of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ScoresScope>()?.scores ?? none;

  /// The players, in the order of their digit keys from 1.
  final List<Player> players;

  /// The question of every slide that asks one, by slide id.
  final Map<String, Question> questions;

  /// The names of the players marked on each slide, by slide id.
  final Map<String, Set<String>> marks;

  /// The question of the slide [slideId], when it takes answers: it asks a
  /// question and the deck has players.
  Question? questionOf(String slideId) =>
      players.isEmpty ? null : questions[slideId];

  /// The player the digit key [digit] marks: 1 for the first player.
  Player? playerOfDigit(int digit) =>
      digit < 1 || digit > players.length ? null : players[digit - 1];

  /// Whether [player] is marked as having answered slide [slideId] right.
  bool isMarked(String slideId, Player player) =>
      marks[slideId]?.contains(player.name) ?? false;

  /// The players marked on slide [slideId], in the order of [players].
  List<Player> markedOn(String slideId) => [
    for (final player in players)
      if (isMarked(slideId, player)) player,
  ];

  /// What [player] scored over every question of the deck.
  int totalOf(Player player) => questions.entries
      .where((entry) => isMarked(entry.key, player))
      .map((entry) => entry.value.points)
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

  /// These scores with [player] marked on slide [slideId] when they were
  /// not, and unmarked when they were.
  ///
  /// Throws an [ArgumentError] when the slide takes no answers or [player]
  /// is not one of [players].
  Scores toggled(String slideId, Player player) {
    if (questionOf(slideId) == null) {
      throw ArgumentError.value(slideId, "slideId", "The slide asks nothing");
    }
    if (!players.any((each) => each.name == player.name)) {
      throw ArgumentError.value(player, "player", "Not a player of the deck");
    }
    final marked = {...?marks[slideId]};
    if (!marked.remove(player.name)) marked.add(player.name);
    return Scores._(
      players: players,
      questions: questions,
      marks: Map.unmodifiable(
        {...marks, slideId: Set<String>.unmodifiable(marked)}
          ..removeWhere((_, names) => names.isEmpty),
      ),
    );
  }

  /// These scores with nobody marked anywhere.
  Scores cleared() =>
      Scores._(players: players, questions: questions, marks: const {});

  /// These marks for [players] on the questions of [slides], such as after
  /// a hot reload changed the deck.
  Scores forDeck({
    required List<Player> players,
    required List<Slide> slides,
  }) => Scores.forDeck(players: players, slides: slides, marks: marks);
}

/// Keeps the [Scores] of a presentation: marks and unmarks players, and
/// remembers every change in [memory] at once, so a restart of the app
/// continues with the same scores.
///
/// A [Presentation] owns one for its deck's players and provides its scores
/// to the slides with a [ScoresScope].
class ScoreKeeper extends ValueNotifier<Scores> {
  /// Keeps the scores of [players] on the questions of [slides], starting
  /// from what [memory] remembers.
  ///
  /// Throws an [ArgumentError] for players [Scores.forDeck] refuses.
  ScoreKeeper({
    required List<Player> players,
    required List<Slide> slides,
    this.memory = ScoreMemory.none,
  }) : super(
         Scores.forDeck(
           players: players,
           slides: slides,
           marks: players.isEmpty ? const {} : memory.read() ?? const {},
         ),
       );

  /// Where the marks are kept between runs.
  final ScoreMemory memory;

  /// Marks [player] on slide [slideId], or unmarks them when they were
  /// marked, and remembers it. Returns whether [player] is marked now.
  ///
  /// Throws an [ArgumentError] as [Scores.toggled] does.
  bool toggle(String slideId, Player player) {
    _change(value.toggled(slideId, player));
    return value.isMarked(slideId, player);
  }

  /// Forgets every mark, here and in [memory].
  void clear() => _change(value.cleared());

  /// Follows a deck whose [players] or [slides] changed, such as after a
  /// hot reload, keeping the marks.
  void updateDeck({
    required List<Player> players,
    required List<Slide> slides,
  }) {
    value = value.forDeck(players: players, slides: slides);
  }

  void _change(Scores scores) {
    value = scores;
    memory.write(scores.marks);
  }

  /// The keeper of the presentation around [context], to change its scores,
  /// or `null` outside a presentation, such as in a still of a slide.
  static ScoreKeeper? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<ScoresScope>()?.keeper;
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
    super.key,
  });

  /// The scores below.
  final Scores scores;

  /// What changes [scores], or `null` when they are fixed.
  final ScoreKeeper? keeper;

  @override
  bool updateShouldNotify(ScoresScope oldWidget) =>
      !identical(scores, oldWidget.scores) || keeper != oldWidget.keeper;
}

/// Remembers who answered which question right, so the scores of a deck
/// survive a crash or a restart of the app in the middle of a show.
abstract class ScoreMemory {
  /// Creates a score memory.
  const ScoreMemory();

  /// Remembers the marks in a file named after [name] in the settings
  /// folder of the user, in debug and release builds alike.
  ///
  /// Use a different [name] for every deck; [Deck] uses its title. Reading
  /// and writing never fail: a missing or broken file reads as no marks.
  /// The memory is not used on the web or under `flutter test`.
  const factory ScoreMemory.userFile(String name) = _UserFileScoreMemory;

  /// Remembers the marks in the file at [path], such as one a test makes.
  const factory ScoreMemory.file(String path) = _FileScoreMemory;

  /// Does not remember anything.
  static const ScoreMemory none = _NoScoreMemory();

  /// The remembered marks, the names of the players marked on each slide by
  /// slide id, or `null` when there are none.
  Map<String, Set<String>>? read();

  /// Remembers [marks], replacing what was remembered before.
  void write(Map<String, Set<String>> marks);
}

class _NoScoreMemory extends ScoreMemory {
  const _NoScoreMemory();

  @override
  Map<String, Set<String>>? read() => null;

  @override
  void write(Map<String, Set<String>> marks) {}
}

/// Marks kept as JSON in the file at [_path]:
/// `{"marks": {"slide id": ["player", ...]}}`.
abstract class _JsonScoreMemory extends ScoreMemory {
  const _JsonScoreMemory();

  String? get _path;

  @override
  Map<String, Set<String>>? read() {
    final path = _path;
    if (path == null) return null;
    final text = readTextSync(path);
    if (text == null) return null;
    try {
      return switch (jsonDecode(text)) {
        {"marks": final Map<String, Object?> marks} => {
          for (final MapEntry(:key, :value) in marks.entries)
            if (value is List) key: value.whereType<String>().toSet(),
        },
        _ => null,
      };
    } on FormatException {
      return null;
    }
  }

  @override
  void write(Map<String, Set<String>> marks) {
    final path = _path;
    if (path == null) return;
    final json = {
      "marks": {
        for (final MapEntry(:key, :value) in marks.entries)
          key: value.toList()..sort(),
      },
    };
    writeTextSync(path, const JsonEncoder.withIndent("  ").convert(json));
  }
}

class _FileScoreMemory extends _JsonScoreMemory {
  const _FileScoreMemory(this._file);

  final String _file;

  @override
  String get _path => _file;
}

class _UserFileScoreMemory extends _JsonScoreMemory {
  const _UserFileScoreMemory(this.name);

  final String name;

  @override
  String? get _path {
    final folder = userSettingsFolder;
    if (folder == null) return null;
    final file = name.replaceAll(RegExp("[^A-Za-z0-9._-]+"), "_");
    return "$folder/scores/$file.json";
  }
}
