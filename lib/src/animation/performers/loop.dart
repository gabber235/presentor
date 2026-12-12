import "package:presentor/presentor.dart";

/// Repeats a choreographer or a script from an animation script.
extension LoopPerformerExtension on AnimationRef {
  /// Plays the choreographer [build] returns, [times] times, or forever
  /// without [times].
  ///
  /// [build] runs again before every round, so each round can differ, for
  /// example with a new random value.
  LoopPerformerFactory loop(Choreographer Function() build, {int? times}) {
    return LoopPerformerFactory(
      performerFactory: () => build().generate(this),
      times: times ?? _forever,
    );
  }

  /// Plays the animation script [script] returns, [times] times, or forever
  /// without [times].
  ///
  /// [script] runs again before every round, like a slide's animation, and
  /// plays as one: a factory it yields, such as another loop, starts its
  /// own thread and the round plays on. Cancelling the loop stops its
  /// rounds; what they started plays on to its end.
  LoopPerformerFactory loopScript(
    Iterable<Performer> Function() script, {
    int? times,
  }) {
    return LoopPerformerFactory(
      performerFactory: () => _ScriptRound(script()),
      times: times ?? _forever,
    );
  }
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
