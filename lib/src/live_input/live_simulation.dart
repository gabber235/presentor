import "package:flutter/foundation.dart";

/// Plays [state] on by [elapsed], which is never longer than the step of
/// its [LiveSimulation].
typedef SimulationAdvance<S> = S Function(S state, Duration elapsed);

/// Changes [state] by [input], at the moment the input took effect.
typedef SimulationApply<S, I> = S Function(S state, I input);

/// An [input] of a [LiveSimulation] and the moment [at] it took effect.
@immutable
class SimulationInput<I> {
  /// Creates the input [input] that took effect at [at].
  const SimulationInput(this.at, this.input);

  /// When the input took effect, on the clock of the simulation.
  final Duration at;

  /// What changed.
  final I input;

  @override
  bool operator ==(Object other) =>
      other is SimulationInput<I> && other.at == at && other.input == input;

  @override
  int get hashCode => Object.hash(at, input);

  @override
  String toString() => "SimulationInput($at, $input)";
}

/// A state that evolves over time and depends on every input it was given,
/// such as the bytes a link delivered while its bandwidth was changed.
///
/// A simulation is a value: the state it started with and the ordered
/// [inputs] since. [stateAt] works the state out from those alone, so
/// drawing it twice, dropping frames or looking back at an earlier moment
/// gives the same answer and never plays it on. Keep it in a signal and
/// replace it with what [record] returns.
///
/// Between inputs the state advances in whole steps of [step], counted from
/// the last input, and one shorter step to the moment asked for. How often
/// the state is read makes no difference.
///
/// ```dart
/// final link = LiveSimulation<Transfer, double>(
///   initial: const Transfer(rate: 100, delivered: 0),
///   advance: (state, elapsed) => state.after(elapsed),
///   apply: (state, rate) => state.at(rate),
/// );
/// final slowed = link.record(5.seconds, 10);
/// slowed.stateAt(10.seconds).delivered; // 550, not 100 or 1000
/// ```
@immutable
class LiveSimulation<S, I> {
  /// Creates a simulation that holds [initial] at [start], without inputs.
  ///
  /// [advance] and [apply] must be pure: they return a new state and change
  /// nothing else. Throws an [ArgumentError] when [step] is not positive.
  factory LiveSimulation({
    required S initial,
    required SimulationAdvance<S> advance,
    required SimulationApply<S, I> apply,
    Duration start = Duration.zero,
    Duration step = const Duration(milliseconds: 20),
  }) {
    if (step <= Duration.zero) {
      throw ArgumentError.value(step, "step", "must be longer than zero");
    }
    return LiveSimulation._(advance, apply, step, [
      _Span(start, initial),
    ], const []);
  }

  LiveSimulation._(
    this._advance,
    this._apply,
    this.step,
    this._spans,
    List<SimulationInput<I>> inputs,
  ) : inputs = List.unmodifiable(inputs);

  final SimulationAdvance<S> _advance;
  final SimulationApply<S, I> _apply;
  final List<_Span<S>> _spans;

  /// The longest time the state advances at once.
  final Duration step;

  /// Every input recorded so far, in the order they took effect.
  final List<SimulationInput<I>> inputs;

  /// When the simulation started.
  Duration get start => _spans.first.start;

  /// This simulation with [input] taking effect at [at], after every input
  /// it already has. Inputs at the same moment apply in the order they were
  /// recorded.
  ///
  /// Throws an [ArgumentError] when [at] lies before the start or before an
  /// input recorded earlier, since what happened since would change.
  LiveSimulation<S, I> record(Duration at, I input) {
    final last = _spans.last;
    if (at < last.start) {
      throw ArgumentError.value(
        at,
        "at",
        "must not lie before ${last.start}, the last moment recorded",
      );
    }
    return LiveSimulation._(
      _advance,
      _apply,
      step,
      [..._spans, _Span(at, _apply(stateAt(at), input))],
      [...inputs, SimulationInput(at, input)],
    );
  }

  /// The state at [time], with every input up to and including that moment
  /// applied. Before the [start] it is the state it starts with.
  S stateAt(Duration time) {
    final span = _spanAt(time);
    final elapsed = time - span.start;
    if (elapsed <= Duration.zero) return span.initial;
    final whole = elapsed.inMicroseconds ~/ step.inMicroseconds;
    final state = span.after(whole, step, _advance);
    final rest = elapsed - step * whole;
    return rest == Duration.zero ? state : _advance(state, rest);
  }

  _Span<S> _spanAt(Duration time) {
    var low = 0;
    var high = _spans.length;
    while (high - low > 1) {
      final middle = (low + high) ~/ 2;
      if (_spans[middle].start <= time) {
        low = middle;
      } else {
        high = middle;
      }
    }
    return _spans[low];
  }
}

/// The time from one input to the next. The states of its whole steps are
/// kept once worked out, so drawing a graph costs each step once.
class _Span<S> {
  _Span(this.start, S initial) : _states = [initial];

  final Duration start;
  final List<S> _states;

  S get initial => _states.first;

  S after(int steps, Duration step, SimulationAdvance<S> advance) {
    while (_states.length <= steps) {
      _states.add(advance(_states.last, step));
    }
    return _states[steps];
  }
}
