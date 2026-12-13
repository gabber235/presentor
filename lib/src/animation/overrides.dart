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
/// `Launch/liftoff/climb@arrive` ([ScriptStep.key], [ScriptBeat.key]). A
/// key missing here keeps the value of its code, so empty overrides,
/// [none], play the deck as written.
///
/// ```dart
/// const overrides = Overrides(
///   knobs: {"shipTurn": 0.8},
///   beats: {"Launch/liftoff/climb": Duration(milliseconds: 1400)},
///   marks: {"Launch/liftoff/climb@arrive": Duration(milliseconds: 500)},
///   holds: {"Launch/liftoff": Duration(seconds: 6)},
/// );
/// ```
///
/// It is one immutable value that a [Deck], [Presentation], [SlideAtStage]
/// and [Playthrough] take and hand to the [Signals] the deck plays on
/// ([Signals.overrides]), compared by value, so a new kind of entry joins
/// it without new plumbing.
@immutable
class Overrides {
  /// Creates the overrides of [knobs], [beats], [marks] and [holds].
  const Overrides({
    this.knobs = const {},
    this.beats = const {},
    this.marks = const {},
    this.holds = const {},
  });

  /// The overrides that change nothing: everything keeps the value of its
  /// code.
  static const none = Overrides();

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
  /// ([Animator.pressAt]). It is never read from [AnimationRef.plan], which
  /// stays a rehearsal budget.
  final Map<String, Duration> holds;

  /// Whether these overrides change nothing.
  bool get isEmpty =>
      knobs.isEmpty && beats.isEmpty && marks.isEmpty && holds.isEmpty;

  /// These overrides with every entry of [other] added, the entries of
  /// [other] winning where both have one for a key.
  Overrides merge(Overrides other) => Overrides(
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
