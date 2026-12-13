import "package:presentor/presentor.dart";

/// Repeats a choreographer or a script from an animation script.
extension LoopPerformerExtension on AnimationRef {
  /// The loop [name]: plays the choreographer [build] returns, [times]
  /// times, or forever without [times].
  ///
  /// ```dart
  /// yield ref.loop("pulse", () => Beat("beat", 400.ms, (time) => glow(1.0, time)));
  /// ```
  ///
  /// [build] runs again before every round, so each round can differ, for
  /// example with a new random value. Each round plays in a scope of its
  /// own, the loop's name and the round counted from 1, such as
  /// `Launch/liftoff/pulse#3`, so a [Beat] in it has a key per round
  /// ([Timing]) and the rounds are not duplicates of one another.
  LoopPerformerFactory loop(
    String name,
    Choreographer Function() build, {
    int? times,
  }) => _loop(name, times, () => build().generate(this));

  /// The loop [name]: plays the animation script [script] returns, [times]
  /// times, or forever without [times].
  ///
  /// [script] runs again before every round, like a slide's animation, and
  /// plays as one: a factory it yields, such as another loop, starts its
  /// own thread and the round plays on. Cancelling the loop stops its
  /// rounds; what they started plays on to its end. Each round plays in a
  /// scope of its own, as in [loop].
  LoopPerformerFactory loopScript(
    String name,
    Iterable<Performer> Function() script, {
    int? times,
  }) => _loop(name, times, () => _ScriptRound(script()));

  LoopPerformerFactory _loop(
    String name,
    int? times,
    Performer Function() round,
  ) {
    final parent = animator.scope;
    var count = 0;
    return LoopPerformerFactory(
      performerFactory: () {
        count++;
        final scope = parent == null
            ? null
            : Animator.scopedName(parent, "$name#$count");
        return _ScopedRound(animator, scope, animator.inScope(scope, round));
      },
      times: times ?? _forever,
    );
  }
}

/// A round of a named loop, whose every step plays in its [scope].
class _ScopedRound extends PerformerFactory {
  const _ScopedRound(this.animator, this.scope, this.round);

  final Animator animator;
  final String? scope;
  final Performer round;

  @override
  Iterator<Performer> get iterator =>
      _ScopedSteps(animator, scope, round.performers.iterator);
}

class _ScopedSteps implements TimedPerformer {
  _ScopedSteps(this.animator, this.scope, this.steps);

  final Animator animator;
  final String? scope;
  final Iterator<Performer> steps;

  @override
  Performer get current => steps.current;

  @override
  Duration? get finishedAt {
    final steps = this.steps;
    return steps is TimedPerformer ? steps.finishedAt : null;
  }

  @override
  void startAt(Duration start) {
    final steps = this.steps;
    if (steps is TimedPerformer) steps.startAt(start);
  }

  @override
  bool moveNext() => animator.inScope(scope, steps.moveNext);
}

/// One round of a [LoopPerformerExtension.loopScript]: the performers of
/// its script as they are, so the animator starts the factories among them
/// as threads of their own, as it does for a slide's animation.
class _ScriptRound extends PerformerFactory {
  const _ScriptRound(this.script);

  final Iterable<Performer> script;

  @override
  Iterator<Performer> get iterator => script.iterator;
}

/// The number of rounds of a loop without an end.
final _forever = double.maxFinite.toInt();

/// Plays a fresh performer from [performerFactory] [times] times in a row. Made by [LoopPerformerExtension.loop].
class LoopPerformerFactory extends PerformerFactory {
  /// Creates a loop of [times] rounds.
  const LoopPerformerFactory({required this.performerFactory, this.times = 1});

  /// Makes the performer of each round.
  final Performer Function() performerFactory;

  /// How many rounds to play.
  final int times;

  @override
  Iterator<Performer> get iterator =>
      LoopPerformer(performerFactory: performerFactory, times: times);
}

/// The running state of a [LoopPerformerFactory].
class LoopPerformer implements TimedPerformer {
  /// Creates the running state of a loop of [times] rounds.
  LoopPerformer({required this.performerFactory, required this.times});

  /// Makes the performer of each round.
  final Performer Function() performerFactory;
  Iterator<Performer>? _iteration;

  /// How many rounds are left.
  int times;

  bool _started = false;
  bool _idle = false;
  Duration? _handoff;
  Duration? _finishedAt;

  @override
  Performer get current => _idle ? const EmptyPerformer() : _iteration!.current;

  @override
  Duration? get finishedAt => _finishedAt;

  @override
  void startAt(Duration start) {
    if (_started) return;
    _handoff = start;
  }

  @override
  bool moveNext() {
    _started = true;

    final iteration = _iteration;
    if (iteration != null && !_idle) {
      if (iteration.moveNext()) return true;
      _handoff = iteration is TimedPerformer ? iteration.finishedAt : null;
    }
    _idle = false;

    if (times <= 0) {
      _finishedAt = _handoff;
      return false;
    }
    times--;

    final next = SequencePerformer([performerFactory().performers]);
    final handoff = _handoff;
    if (handoff != null) next.startAt(handoff);
    _iteration = next;
    if (next.moveNext()) return true;

    _idle = true;
    _handoff = null;
    return true;
  }
}
