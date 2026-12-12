import "package:presentor/presentor.dart";

/// Starts [choreographers] one after another, [stagger] apart, so they overlap. Usually made with [StaggeredChoreographerExtension.stagger].
class StaggeredChoreographer extends Choreographer {
  /// Creates a stagger of [choreographers].
  const StaggeredChoreographer({
    required this.choreographers,
    this.stagger = const Duration(milliseconds: 100),
  });

  /// The choreographers, in the order they start.
  final List<Choreographer> choreographers;

  /// How long after one starts the next one starts.
  final Duration stagger;

  @override
  Performer generate(AnimationRef ref) {
    return StaggeredPerformerFactory(
      animatorTime: ref.animator.animatorTime,
      performers: choreographers
          .map((e) => LazyPerformerFactory(() => e.generate(ref)))
          .toList(),
      stagger: stagger,
    );
  }
}

/// Starts choreographers one after another with a fixed gap.
extension StaggeredChoreographerExtension on Iterable<Choreographer> {
  /// Starts these choreographers one after another, [stagger] apart.
  ///
  /// In an animation script, use `ref.stagger` instead.
  StaggeredChoreographer stagger({
    Duration stagger = const Duration(milliseconds: 100),
  }) {
    return StaggeredChoreographer(choreographers: toList(), stagger: stagger);
  }
}
