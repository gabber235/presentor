import "package:collection/collection.dart";
import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";

/// Values from outside the code that a deck plays with in place of the
/// values its code gives, each addressed by a key: the values of its
/// [Knob]s by knob name, and the times of its stages, beats and marks by
/// their keys, such as those of a recorded voice.
///
/// Every stage ([StageExtension.stage]), beat ([Beat]) and mark of a beat
/// has a key that names it from its slide down, such as
/// `Launch/liftoff/climb@arrive` ([ScriptStep.key], [ScriptBeat.key],
/// [ScriptKey]). A key missing here keeps the value of its code, so empty
/// overrides, [none], play the deck as written.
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
/// It is one immutable value that a [Deck], [Presentation], [SlideAtStage]
/// and [Playthrough] take and hand to the [Signals] the deck plays on
/// ([Signals.overrides]), compared by value, so a new kind of entry joins
/// it without new plumbing. It keeps unmodifiable copies of the maps it is
/// given. [unreachedIn] finds the entries no play of the deck reaches,
/// such as a misspelled key.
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

  /// The value of each [Knob], by its name, in place of its fallback, such
  /// as a number from JSON ([Knob.decode]).
  final Map<String, Object?> knobs;

  /// How long each beat lasts, by the beat's key, in place of the length
  /// its code gives.
  final Map<String, Duration> beats;

  /// When each mark lies within its beat, from the beat's start, by the
  /// mark's key (`beat@mark`), in place of its share of the beat's length.
  /// A beat with a mark moved here plays its whole body on a bent clock
  /// that lands the mark at this time ([Beat.marks]).
  final Map<String, Duration> marks;

  /// How long each stage stays up when the deck plays it by itself, from
  /// the press that started it to the next press, by the stage's key.
  ///
  /// A stage whose motion takes longer than its hold stays up until the
  /// motion has come to rest. Live, the presenter still presses next when
  /// they like; [Autoplay] and every play through press next at the hold
  /// ([StagePacing.pressAt]). It is never read from [AnimationRef.plan], which
  /// stays a rehearsal budget.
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

  /// The entries of these overrides that [play], a play of the deck with
  /// them, never reaches: a hold of no stage, a length of no beat, a time
  /// of no mark, such as a key misspelled or left behind by a rename.
  ///
  /// Knobs are read by what the slides draw, not by the play, so they are
  /// checked only against [knobsRead], the names of the knobs the slides
  /// shown read, when it is given.
  UnreachedKeys unreachedIn(Playthrough play, {Set<String>? knobsRead}) {
    final stages = <String>{};
    final beatKeys = <String>{};
    final markKeys = <String>{};
    final times = beats.isNotEmpty || marks.isNotEmpty || holds.isNotEmpty;
    for (var chapter = 0; times && chapter < play.slides.length; chapter++) {
      for (final step in play.steps(chapter)) {
        if (step.key case final key?) stages.add(key);
        for (final beat in step.beats) {
          beatKeys.add(beat.key);
          markKeys.addAll(beat.marks.keys);
        }
      }
    }
    List<String> missing(Map<String, Object?> entries, Set<String> reached) => [
      for (final entry in entries.keys)
        if (!reached.any((key) => ScriptKey.covers(entry, key))) entry,
    ];
    return UnreachedKeys(
      knobs: [
        if (knobsRead != null)
          for (final knob in knobs.keys)
            if (!knobsRead.contains(knob)) knob,
      ],
      beats: missing(beats, beatKeys),
      marks: missing(marks, markKeys),
      holds: missing(holds, stages),
    );
  }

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
/// kind, from [Overrides.unreachedIn].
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
