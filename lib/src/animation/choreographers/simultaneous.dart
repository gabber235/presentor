import "package:presentor/presentor.dart";

/// Plays choreographers at the same time.
extension AllChoreographerExtension on Iterable<Choreographer> {
  /// Runs these choreographers at the same time, until the last one ends.
  ///
  /// In an animation script, use `ref.all` instead.
  SimultaneousChoreographer all() {
    return SimultaneousChoreographer(choreographers: toList());
  }
}

/// Plays [choreographers] at the same time, until the last one ends. Usually made with [AllChoreographerExtension.all].
class SimultaneousChoreographer extends Choreographer {
  /// Creates a group of [choreographers] that play together.
  const SimultaneousChoreographer({this.choreographers = const []});

  /// The choreographers that play together.
  final List<Choreographer> choreographers;

  @override
  Performer generate(AnimationRef ref) {
    final performers = choreographers.map((e) => e.generate(ref)).toList();
    return SimultaneousPerformerFactory(
      animatorTime: ref.animator.animatorTime,
      performers: performers,
    );
  }
}
