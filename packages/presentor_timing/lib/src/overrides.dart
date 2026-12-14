import "package:collection/collection.dart";
import "package:meta/meta.dart";
import "package:presentor_timing/src/script_key.dart";

/// Values from outside the code that a deck plays with in place of the
/// values its code gives, each addressed by a key: the values of its knobs
/// by knob name, and the times of its stages, beats and marks by their
/// keys, such as those of a recorded voice.
///
/// Every stage, beat and mark of a beat has a key that names it from its
/// slide down, such as `Launch/liftoff/climb@arrive` ([ScriptKey]). A key
/// missing here keeps the value of its code, so empty overrides, [none],
/// play the deck as written.
///
/// A beat or mark in a named loop has a key per round, such as
/// `Launch/fall/bounce#2/drop`. An entry under the key without its rounds,
/// `Launch/fall/bounce/drop`, sets it in every round, also of a loop
/// without an end; an entry under the key of one round wins over it
/// ([ScriptKey.lookUp]).
///
/// ```dart
/// final overrides = Overrides(
///   knobs: {"shipTurn": 0.8},
///   beats: {"Launch/liftoff/climb": 1400.ms},
///   marks: {"Launch/liftoff/climb@arrive": 500.ms},
///   holds: {"Launch/liftoff": 6.seconds},
/// );
/// ```
///
/// It is one immutable value that the framework's `Deck`, `Presentation`,
/// `SlideAtStage` and `Playthrough` take and hand to the signals the deck
/// plays on, compared by value, so a new kind of entry joins it without new
/// plumbing. It is pure Dart, so the studio file and the command line read
/// and write it too. It keeps unmodifiable copies of the maps it is given.
/// The framework's `unreachedIn` finds the entries no play of the deck
/// reaches, such as a misspelled key.
@immutable
class Overrides {
  /// Creates the overrides of [knobs], [beats], [marks] and [holds].
  Overrides({
    Map<String, Object?> knobs = const {},
    Map<String, Duration> beats = const {},
    Map<String, Duration> marks = const {},
    Map<String, Duration> holds = const {},
  }) : knobs = Map.unmodifiable(knobs),
       beats = Map.unmodifiable(beats),
       marks = Map.unmodifiable(marks),
       holds = Map.unmodifiable(holds);

  const Overrides._()
    : knobs = const {},
      beats = const {},
      marks = const {},
      holds = const {};

  /// The overrides that change nothing: everything keeps the value of its
  /// code.
  static const none = Overrides._();

  /// The value of each knob, by its name, in place of its fallback, such
  /// as a number from JSON.
  final Map<String, Object?> knobs;

  /// How long each beat lasts, by the beat's key, in place of the length
  /// its code gives.
  final Map<String, Duration> beats;

  /// When each mark lies within its beat, from the beat's start, by the
  /// mark's key (`beat@mark`), in place of its share of the beat's length.
  /// A beat with a mark moved here plays its whole body on a bent clock
  /// that lands the mark at this time.
  final Map<String, Duration> marks;

  /// How long each stage stays up when the deck plays it by itself, from
  /// the press that started it to the next press, by the stage's key.
  ///
  /// A stage whose motion takes longer than its hold stays up until the
  /// motion has come to rest. Live, the presenter still presses next when
  /// they like; autoplay and every play through press next at the hold. It
  /// is never read from a stage's rehearsal plan, which stays a budget.
  final Map<String, Duration> holds;

  /// Whether these overrides change nothing.
  bool get isEmpty =>
      knobs.isEmpty && beats.isEmpty && marks.isEmpty && holds.isEmpty;

  /// How long the beat [key] lasts, or null to keep its length in code.
  Duration? beatOf(String key) => ScriptKey.lookUp(beats, key);

  /// When the mark [key] lies within its beat, or null to keep its share.
  Duration? markOf(String key) => ScriptKey.lookUp(marks, key);

  /// How long the stage [key] is held, or null without a hold.
  Duration? holdOf(String key) => ScriptKey.lookUp(holds, key);

  /// These overrides with every entry of [other] added, the entries of
  /// [other] winning where both have one for a key.
  Overrides merge(Overrides other) => other.isEmpty
      ? this
      : Overrides(
          knobs: {...knobs, ...other.knobs},
          beats: {...beats, ...other.beats},
          marks: {...marks, ...other.marks},
          holds: {...holds, ...other.holds},
        );

  static const _values = DeepCollectionEquality();
  static const _times = MapEquality<String, Duration>();

  @override
  bool operator ==(Object other) =>
      other is Overrides &&
      _values.equals(other.knobs, knobs) &&
      _times.equals(other.beats, beats) &&
      _times.equals(other.marks, marks) &&
      _times.equals(other.holds, holds);

  @override
  int get hashCode => Object.hash(
    _values.hash(knobs),
    _times.hash(beats),
    _times.hash(marks),
    _times.hash(holds),
  );

  @override
  String toString() =>
      "Overrides(knobs: $knobs, beats: $beats, marks: $marks, holds: $holds)";
}

/// The entries of an [Overrides] that no play of its deck reaches, by
/// kind, from the framework's `unreachedIn`.
@immutable
class UnreachedKeys {
  /// Creates the report of unreached [knobs], [beats], [marks] and [holds].
  const UnreachedKeys({
    this.knobs = const [],
    this.beats = const [],
    this.marks = const [],
    this.holds = const [],
  });

  /// Knobs that no slide shown read.
  final List<String> knobs;

  /// Beat keys that no beat of the play has.
  final List<String> beats;

  /// Mark keys that no mark of the play has.
  final List<String> marks;

  /// Stage keys that no stage of the play has.
  final List<String> holds;

  /// Whether every entry was reached.
  bool get isEmpty =>
      knobs.isEmpty && beats.isEmpty && marks.isEmpty && holds.isEmpty;

  /// The unreached entries as lines for a report, one per kind that has
  /// any, such as `no stage has the hold Launch/lifoff`.
  List<String> describe() => [
    if (knobs.isNotEmpty) "no slide shown reads the knob ${knobs.join(", ")}",
    if (beats.isNotEmpty) "no beat has the length ${beats.join(", ")}",
    if (marks.isNotEmpty) "no mark has the time ${marks.join(", ")}",
    if (holds.isNotEmpty) "no stage has the hold ${holds.join(", ")}",
  ];
}
