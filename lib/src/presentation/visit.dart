import "dart:math";

import "package:presentor/presentor.dart";
import "package:presentor/src/animation/animator.dart";

/// A cue told while the presentation rested, with how long before the moment
/// it plays to it started.
typedef RestingCue = (String key, StudioKind kind, Duration ago);

/// One stay at a place in the talk, set aside while the presenter reviews
/// something earlier: the picture as it stood and everything that was still
/// playing in it.
///
/// It owns the live animations themselves, so what was under way goes on
/// from the exact step it had reached. Nothing may play them until the visit
/// is taken up again; a review plays copies ([Animator.again]).
class ParkedVisit {
  /// Sets aside the visit at [position], where the audience has seen the
  /// world [signals] hold.
  ParkedVisit({
    required this.position,
    required this.time,
    required this.partFrame,
    required this.animators,
    required this.random,
    required this.restingCues,
    required ScriptPlayer? scripts,
    required Signals signals,
  }) : _world = signals.clone() {
    signals.batch(() {
      _live = scripts?.park();
      _stages = [
        for (final animator in animators.values) ...animator.parkScripts(),
      ];
    });
  }

  /// Where the visit is in the talk.
  final PresentationPosition position;

  /// The visit's own time when it was set aside ([Presentor.visitTime]).
  Duration time;

  /// The time ticked in the visit that no whole frame had played yet, as the
  /// presentor counts it.
  final int partFrame;

  /// The animations of the visit, by the index of their slide.
  final Map<int, Animator> animators;

  /// The random choices of the chapter, as far as the visit had made them.
  final Random random;

  /// The cues the visit still had to tell.
  final List<RestingCue> restingCues;

  final Map<Signal, SignalData> _world;
  late final ScriptParking? _live;
  late final List<ScriptParking> _stages;

  /// Shows the picture the visit was left with in [signals], and lets its
  /// scripts go on from the phase they were in.
  void restore(Signals signals) => signals.batch(() {
    for (final parking in [?_live, ..._stages]) {
      parking.resume();
    }
    signals.patchAll(_world);
  });

  /// Gives up on coming back: cancels the scripts of the stages, and lets
  /// what the presenter started play on, as it does through a jump.
  void abandon() {
    _live?.resume();
    for (final parking in _stages) {
      parking.discard();
    }
    for (final animator in animators.values) {
      animator.releaseScripts();
    }
  }
}

/// The order of places in a talk.
extension PresentationPositionOrder on PresentationPosition {
  /// Whether this comes before [other] when the talk is played.
  bool isBefore(PresentationPosition other) =>
      slide != other.slide ? slide < other.slide : stage < other.stage;
}
