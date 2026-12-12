import "package:presentor/presentor.dart";

/// Does nothing for [duration]. Usually made with [Choreographer.wait].
class WaitForChoreographer extends Choreographer {
  /// Creates a pause of [duration].
  const WaitForChoreographer({required this.duration});

  /// How long the pause lasts.
  final Duration duration;

  @override
  Performer generate(AnimationRef ref) {
    return WaitPerformerFactory(
      animatorTime: ref.animator.animatorTime,
      duration: duration,
    );
  }
}
