import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";

/// Presses next by itself, so a deck plays on its own: as a film, a kiosk
/// loop or a demo on a screen nobody clicks.
///
/// It paces the deck's play by its [pacing]: next is pressed at the
/// stage's hold in the deck's [Overrides], or without one at the time its
/// script plans with [AnimationRef.plan], a rehearsal budget that autoplay
/// borrows and that is never a hold, and at [step] when it has no plan
/// either. The presentation plays the deck through with that pacing, so
/// next is pressed where each [ScriptStep.length] of its play says, on the
/// same whole frame ([FrameTime.inFrames]), and a film shows every press
/// there. A
/// stage whose animation is still playing at that moment advances as soon
/// as it waits for input. The presenter can still press next and back; the
/// timer then counts from the stage they land on.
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

  /// When next is pressed on each stage: at its hold, its plan or [step].
  StagePacing get pacing => StagePacing.planned(step);
}
