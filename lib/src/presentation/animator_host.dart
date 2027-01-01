import "package:presentor/src/animation/animator.dart";
import "package:presentor/src/script/script_player.dart";
import "package:presentor_timing/presentor_timing.dart";

/// What an [Animator] tells the presentation that plays it, and asks of it.
abstract interface class AnimatorHost {
  /// Whom a script that [animator] plays shares its signals and keys with.
  ScriptPeers peersOf(Animator animator);

  /// Tells of what happens in [player], which plays a script of a slide.
  void follow(ScriptPlayer player);

  /// Tells that [key] started [ago] before the moment the presentation is
  /// playing to. A negative [ago] is a moment still to come, such as the end
  /// of a beat.
  void cue(String key, StudioKind kind, Duration ago);

  /// Takes back the cues of [keys], which [owner] will never reach.
  void withdraw(Animator owner, Set<String> keys);
}
