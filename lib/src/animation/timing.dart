import "package:collection/collection.dart";
import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";

/// Times from outside the code, such as a recorded voice, that retime a
/// deck's stages, beats and marks by their keys.
///
/// Every stage ([StageExtension.stage]), beat ([Beat]) and mark of a beat
/// has a key that names it from its slide down, such as
/// `Launch/liftoff/climb@arrive` ([ScriptStep.key], [ScriptBeat.key]). A
/// key missing here keeps the time the code gives it, so an empty timing,
/// [none], plays the deck as written.
///
/// ```dart
/// const timing = Timing(
///   beats: {"Launch/liftoff/climb": Duration(milliseconds: 1400)},
///   marks: {"Launch/liftoff/climb@arrive": Duration(milliseconds: 500)},
///   holds: {"Launch/liftoff": Duration(seconds: 6)},
/// );
/// ```
///
/// A [Playthrough], [SlideAtStage], [Presentation] and [Deck] take one, and
/// hand it to the [Signals] the deck plays on ([Signals.timing]).
@immutable
class Timing {
  /// Creates a timing of [beats], [marks] and [holds], each by key.
  const Timing({
    this.beats = const {},
    this.marks = const {},
    this.holds = const {},
  });

  /// The timing that changes nothing: every key keeps the time of its code.
  static const none = Timing();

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
  /// they like; [Autoplay] and every play through ([Playthrough],
  /// [Animator.seek]) press next at the hold. It is never read from
  /// [AnimationRef.plan], which stays a rehearsal budget.
  final Map<String, Duration> holds;

  /// Whether this timing changes nothing.
  bool get isEmpty => beats.isEmpty && marks.isEmpty && holds.isEmpty;

  static const _equality = MapEquality<String, Duration>();

  @override
  bool operator ==(Object other) =>
      other is Timing &&
      _equality.equals(other.beats, beats) &&
      _equality.equals(other.marks, marks) &&
      _equality.equals(other.holds, holds);

  @override
  int get hashCode => Object.hash(
    _equality.hash(beats),
    _equality.hash(marks),
    _equality.hash(holds),
  );

  @override
  String toString() => "Timing(beats: $beats, marks: $marks, holds: $holds)";
}
