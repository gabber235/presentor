import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";

/// When next is pressed on a stage that plays by itself: the one rule a
/// play of a deck ([Playthrough]) follows, and with it every [ScriptStep],
/// jump, seek, thumbnail and film of that play.
///
/// A stage with a hold in the [Overrides] is always pressed at its hold. A
/// stage without one is pressed as the pacing says:
///
/// - [StagePacing.afterRest] presses [past] after the stage came to rest, by
///   default at the rest itself, as thumbnails and jumps see a deck;
/// - [StagePacing.planned] presses at the time the stage's script plans with
///   [AnimationRef.plan], a rehearsal budget it borrows, or at [step]
///   without one, as [Autoplay] plays a deck.
///
/// Next is pressed a whole number of frames after the stage began
/// ([Animator.frameOf]), where a presentation and a film press it, and
/// never before the frame the stage comes to rest on, so a stage whose
/// motion takes longer stays up until it rests.
@immutable
class StagePacing {
  /// Presses next [past] after each stage without a hold came to rest.
  const StagePacing.afterRest([this.past = Duration.zero]) : step = null;

  /// Presses next on each stage without a hold at its plan, or [step]
  /// after its press without one.
  const StagePacing.planned(Duration this.step) : past = Duration.zero;

  /// How long past its rest a stage without a hold stays up, for
  /// [StagePacing.afterRest].
  final Duration past;

  /// How long a stage without a hold or a plan stays up, for
  /// [StagePacing.planned], or null for [StagePacing.afterRest].
  final Duration? step;

  /// How many frames after the press that started it next is pressed on a
  /// stage that came to rest [rest] frames after that press, with its
  /// [hold] from the [Overrides] and its [planned] time, either of them
  /// null without one: the frame nearest to the time it stays up
  /// ([Animator.frameOf]), and never before [rest].
  int pressAt({required int rest, Duration? hold, Duration? planned}) {
    final step = this.step;
    final wanted = hold ?? (step == null ? null : planned ?? step);
    final press = wanted == null
        ? rest + Animator.frameOf(past)
        : Animator.frameOf(wanted);
    return press < rest ? rest : press;
  }

  @override
  bool operator ==(Object other) =>
      other is StagePacing && other.past == past && other.step == step;

  @override
  int get hashCode => Object.hash(past, step);

  @override
  String toString() => step == null
      ? "StagePacing.afterRest($past)"
      : "StagePacing.planned($step)";
}
