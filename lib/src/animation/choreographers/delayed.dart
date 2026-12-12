import "package:presentor/presentor.dart";

/// Plays [choreographer] after waiting [delay]. Usually made with [DelayedChoreographerExtension.delayed].
class DelayedChoreographer extends Choreographer {
  /// Creates a choreographer that plays [choreographer] after [delay].
  const DelayedChoreographer({
    required this.delay,
    required this.choreographer,
  });

  /// How long to wait before starting.
  final Duration delay;

  /// What plays once the delay has passed.
  final Choreographer choreographer;

  @override
  Performer generate(AnimationRef ref) {
    return DelayedPerformerFactory(
      animatorTime: ref.animator.animatorTime,
      delay: delay,
      performer: LazyPerformerFactory(() => choreographer.generate(ref)),
    );
  }
}

/// Adds a delay in front of a choreographer.
extension DelayedChoreographerExtension on Choreographer {
  /// Adds a delay before executing this choreographer.
  ///
  /// The choreographer will wait for the specified [delay] duration before
  /// starting its animation sequence.
  DelayedChoreographer delayed(Duration delay) {
    return DelayedChoreographer(delay: delay, choreographer: this);
  }
}
