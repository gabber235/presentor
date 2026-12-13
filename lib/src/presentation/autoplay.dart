import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";

/// Presses next by itself, so a deck plays on its own: as a film, a kiosk
/// loop or a demo on a screen nobody clicks.
///
/// Every stage stays up for its hold in the deck's [Timing], or else for
/// the time its script plans with [AnimationRef.plan], counted from the
/// press that started it as the plan is, and for [step] when it has
/// neither. Next is pressed on the frame grid ([Animator.onFrame]), the
/// frame a play through presses it on. A stage whose animation is still
/// playing at that moment advances as soon as it waits for input. The
/// presenter can still press next and back; the timer then counts from the
/// stage they land on.
///
/// ```dart
/// Deck(title: "Tour", autoplay: const Autoplay(), slides: [...]);
/// ```
@immutable
class Autoplay {
  /// Plays the deck on by itself, [step] per stage without a plan, and
  /// from the start again after the last stage when [loop] is set.
  const Autoplay({this.step = const Duration(seconds: 4), this.loop = true});

  /// How long a stage without a plan stays up.
  final Duration step;

  /// Whether the deck starts over at its first slide after its last stage,
  /// as it starts when opened. Without it the deck stays on its last stage.
  final bool loop;

  /// How long [planned] keeps a stage up: the plan itself, or [step].
  Duration durationOf(Duration? planned) => planned ?? step;
}
