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
  /// ([Overrides]) and the rounds are not duplicates of one another. [name]
  /// must be a valid name ([ScriptKey.check]).
  LoopPerformerFactory loop(
    String name,
    Choreographer Function() build, {
    int? times,
  }) => _loop(name, times, (round) => build().generate(round));

  /// The loop [name]: plays the animation script [script] returns, [times]
  /// times, or forever without [times].
  ///
  /// [script] runs again before every round, like a slide's animation, and
  /// plays as one: a factory it yields, such as another loop, starts its
  /// own thread and the round plays on. Cancelling the loop stops its
  /// rounds; what they started plays on to its end. Each round plays in a
  /// scope of its own, as in [loop]: [script] gets a ref in it.
  ///
  /// ```dart
  /// yield ref.loopScript("orbit", (ref) sync* {
  ///   yield* ref.beat("lap", 2.seconds, (time) => ship.circle(time));
  /// });
  /// ```
  LoopPerformerFactory loopScript(
    String name,
    AnimationGenerator script, {
    int? times,
  }) => _loop(name, times, (round) => _ScriptRound(script(round)));

  LoopPerformerFactory _loop(
    String name,
    int? times,
    Performer Function(AnimationRef round) round,
  ) => LoopPerformerFactory.named(this, name, round, times: times);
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

  /// The loop [name] in the scope of [ref]: [times] rounds, or forever
  /// without [times], each made by [round], given a ref in the round's own
  /// scope, the loop's name and the round counted from 1, such as
  /// `Launch/liftoff/pulse#3` ([AnimationRef.scope]).
  ///
  /// Throws an [ArgumentError] when [name] cannot be part of a key
  /// ([ScriptKey.check]).
  factory LoopPerformerFactory.named(
    AnimationRef ref,
    String name,
    Performer Function(AnimationRef round) round, {
    int? times,
  }) {
    ScriptKey.check(name, "loop name");
    var count = 0;
    return LoopPerformerFactory(
      performerFactory: () {
        count++;
        return round(ref.inScope(ref.keyOf(ScriptKey.round(name, count))));
      },
      times: times ?? _forever,
    );
  }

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
