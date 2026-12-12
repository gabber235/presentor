import "package:presentor/presentor.dart";

/// Plays a fresh choreographer from [choreographerFactory] [times] times in a row. Usually made with [LoopChoreographerExtension.loop].
class LoopChoreographer extends Choreographer {
  /// Creates a loop of [times] rounds.
  const LoopChoreographer({required this.choreographerFactory, this.times = 1});

  /// Makes the choreographer of each round.
  final Choreographer Function() choreographerFactory;

  /// How many rounds to play.
  final int times;

  @override
  Performer generate(AnimationRef ref) {
    return LoopPerformerFactory(
      performerFactory: () => choreographerFactory().generate(ref),
      times: times,
    );
  }
}

/// Repeats a choreographer.
extension LoopChoreographerExtension on Choreographer {
  /// Repeats this choreographer [times] times, or forever without [times].
  ///
  /// In an animation script, use `ref.loop` instead.
  LoopChoreographer loop({int? times}) {
    return LoopChoreographer(
      choreographerFactory: () => this,
      times: times ?? double.maxFinite.toInt(),
    );
  }
}
