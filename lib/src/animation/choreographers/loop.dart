import "package:presentor/presentor.dart";

/// Plays a fresh choreographer from [choreographerFactory] [times] times in
/// a row, each round in a scope of its own. Usually made with
/// [LoopChoreographerExtension.loop].
class LoopChoreographer extends Choreographer {
  /// Creates the loop [name] of [times] rounds, or rounds without an end
  /// when [times] is null.
  LoopChoreographer({
    required this.name,
    required this.choreographerFactory,
    this.times,
  }) {
    Animator.checkName(name, "loop name");
  }

  /// The name of the loop in its scope; its rounds are scopes of their own,
  /// such as `bounce#2`.
  final String name;

  /// Makes the choreographer of each round.
  final Choreographer Function() choreographerFactory;

  /// How many rounds to play, or null for rounds without an end.
  final int? times;

  @override
  Performer generate(AnimationRef ref) => LoopPerformerFactory.named(
    ref,
    name,
    (round) => choreographerFactory().generate(round),
    times: times,
  );
}

/// Repeats a choreographer.
extension LoopChoreographerExtension on Choreographer {
  /// The loop [name]: this choreographer [times] times, or forever without
  /// [times].
  ///
  /// Each round plays in a scope of its own, the loop's name and the round
  /// counted from 1, as in `ref.loop`, so a [Beat] in it has a key per
  /// round, such as `Launch/fall/bounce#2/drop`:
  ///
  /// ```dart
  /// yield* ref(Beat("drop", 300.ms, (time) => ball.y(floor, time)).loop("bounce", times: 3));
  /// ```
  ///
  /// In an animation script, `ref.loop` does the same.
  LoopChoreographer loop(String name, {int? times}) => LoopChoreographer(
    name: name,
    choreographerFactory: () => this,
    times: times,
  );
}
