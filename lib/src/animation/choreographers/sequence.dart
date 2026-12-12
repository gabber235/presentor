import "package:presentor/presentor.dart";

/// Plays [choreographers] one after another. Usually made with [SequenceChoreographerExtension.sequence].
class SequenceChoreographer extends Choreographer {
  /// Creates a sequence of [choreographers].
  const SequenceChoreographer({this.choreographers = const []});

  /// The choreographers, in the order they play.
  final List<Choreographer> choreographers;

  @override
  Performer generate(AnimationRef ref) {
    return SequenceChoreographerPerformerFactory(
      choreographers: choreographers,
      animationRef: ref,
    );
  }
}

/// Chains choreographers so they play one after another.
extension SequenceChoreographerExtension on Iterable<Choreographer> {
  /// Runs these choreographers one after another. Each one is generated when
  /// the one before it has ended, so it starts from the state it left.
  ///
  /// In an animation script, use `ref.sequence`, or `yield*` each step.
  SequenceChoreographer sequence() {
    return SequenceChoreographer(choreographers: toList());
  }
}
