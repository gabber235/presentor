import "package:flutter/animation.dart";
import "package:flutter/foundation.dart" show internal;
import "package:presentor/src/animation/animator.dart";
import "package:presentor/src/animation/flow.dart";
import "package:presentor/src/core/signal.dart";
import "package:presentor/src/script/tween.dart";

part "slide_steps.dart";

/// Chooses what happens next from the values it reads through [ScriptTransaction].
typedef ScriptDecision = Script Function(ScriptTransaction tx);

/// Whether the values it reads are the ones a script waits for.
typedef ScriptCondition = bool Function(SignalReader read);

/// The script that does nothing and takes no time.
const Script nothing = EmptyScript();

/// Waits for [duration].
Script wait(Duration duration) => WaitScript(duration);

/// Waits until [condition] holds for the current values, or for [timeout]
/// when that is shorter.
///
/// The condition is looked at when it is reached and whenever a signal is
/// written after that. A signal that a tween is moving is only looked at when
/// the player advances, so attach a script to the tween with [Script.at] when
/// the exact moment matters.
Script waitUntil(ScriptCondition condition, {Duration? timeout}) =>
    ConditionScript(condition, timeout: timeout);

/// Decides what happens when the script gets here.
///
/// [decide] runs once, when it is reached. It reads the current values,
/// stages its writes on the transaction and returns the script to go on
/// with. The writes are published together, then the returned script starts.
/// When [decide] throws, nothing it staged is published.
///
/// ```dart
/// Script award() => act((tx) {
///   final after = tx.read(score) + 1;
///   tx.set(score, after);
///   return after >= 10 ? fanfare() : nothing;
/// });
/// ```
///
/// Building an `act` has no effects, and seeking never decides again: the
/// player remembers what was chosen. Keep network and file calls outside.
Script act(ScriptDecision decide) => DecisionScript(decide);

/// Tells whoever listens to the player that this moment was reached, once for
/// every time playback crosses it and never on a seek.
///
/// The [payload] says what to do there, such as which sound to play. Two
/// equal cues are two occurrences.
Script cue(Object payload) => CueScript(payload);

/// A description of what to do over time.
///
/// A script is immutable and has no effects until a player plays it. It can
/// be played any number of times, also beside itself.
sealed class Script {
  /// Lets subclasses be constant.
  const Script();

  /// How long this script takes, or null when that is only known once it
  /// plays: it holds a decision, a wait for a condition or an endless loop.
  Duration? get duration;

  /// Starts [script] when this script is at [progress], from 0 to 1.
  ///
  /// The position belongs to this script, so [lasting] moves it along. The
  /// [name] is what an editor and the player call the position; it can stand
  /// alone, with [nothing] attached to it. This script counts as finished
  /// once everything attached to it has finished too, and cancelling it
  /// cancels what is attached and has not finished.
  ///
  /// Calling this again on the result adds another position on the same
  /// script. A script without a known [duration] can only be attached to at
  /// 0 and 1, its start and its completion.
  Script at(double progress, Script script, {String? name}) =>
      AttachedScript(this, [ScriptPoint(progress, script, name: name)]);

  /// This script, made to take [duration].
  ///
  /// Everything in it keeps its place relative to the whole. A script
  /// attached directly with [at] keeps its own pace: only its position moves.
  Script lasting(Duration duration) {
    if (duration.isNegative) {
      throw ArgumentError.value(duration, "duration", "Must not be negative");
    }
    final known = this.duration;
    if (known == null) {
      throw StateError(
        "Only a script with a known duration can be made to last $duration",
      );
    }
    return _fit(known, duration);
  }

  /// This script, with [binding] holding for as long as it plays.
  Script withBinding(Binding<Object?> binding) => BoundScript(binding, this);

  /// This script under [key]: starting it cuts short whatever still plays
  /// under an equal key in the same player.
  ///
  /// What stood around the script that was cut goes on without it, such as
  /// the next step of a sequence. A [loop] it was cut in plays its round out
  /// and ends there, so it never claims the key back.
  Script keyed(Object key) => KeyedScript(key, this);

  /// This script again and again: [times] times, until it is cancelled, or
  /// until a script from outside the loop takes the key of one in it.
  Script loop({int? times}) => LoopScript(this, times: times);

  /// This script when all of it, which takes [from], is scaled to take [to].
  Script _fit(Duration from, Duration to) {
    if (from == to) return this;
    if (from == Duration.zero) {
      throw StateError("A script that takes no time cannot last $to");
    }
    return _scaled(_Scale(from, to));
  }

  /// This script with every length in it scaled by [scale].
  Script _scaled(_Scale scale);
}

class _Scale {
  const _Scale(this.from, this.to);

  final Duration from;
  final Duration to;

  Duration call(Duration time) => Duration(
    microseconds:
        (time.inMicroseconds * to.inMicroseconds / from.inMicroseconds).round(),
  );
}

Duration? _total(Iterable<Script> scripts) {
  var total = Duration.zero;
  for (final script in scripts) {
    final duration = script.duration;
    if (duration == null) return null;
    total += duration;
  }
  return total;
}

/// The moment at [progress] of [duration].
Duration momentAt(Duration duration, double progress) =>
    Duration(microseconds: (duration.inMicroseconds * progress).round());

Duration _longer(Duration a, Duration b) => a > b ? a : b;

/// The script behind [nothing].
final class EmptyScript extends Script {
  /// Creates a script that finishes at once.
  const EmptyScript();

  @override
  Duration get duration => Duration.zero;

  @override
  Script _scaled(_Scale scale) => this;
}

/// Plays its [steps] in order; see [ScriptGroup.sequence].
final class SequenceScript extends Script {
  /// Creates a script that plays [steps] in order.
  SequenceScript(Iterable<Script> steps) : steps = List.unmodifiable(steps);

  /// What to play, first to last.
  final List<Script> steps;

  @override
  Duration? get duration => _total(steps);

  @override
  Script _scaled(_Scale scale) {
    var start = Duration.zero;
    final scaled = <Script>[];
    for (final step in steps) {
      final length = step.duration!;
      final end = start + length;
      scaled.add(step._fit(length, scale(end) - scale(start)));
      start = end;
    }
    return SequenceScript(scaled);
  }
}

/// Plays its [branches] together; see [ScriptGroup.all].
final class ParallelScript extends Script {
  /// Creates a script that plays [branches] together.
  ParallelScript(Iterable<Script> branches)
    : branches = List.unmodifiable(branches);

  /// What to play side by side, started in this order.
  final List<Script> branches;

  @override
  Duration? get duration {
    var longest = Duration.zero;
    for (final branch in branches) {
      final duration = branch.duration;
      if (duration == null) return null;
      longest = _longer(longest, duration);
    }
    return longest;
  }

  @override
  Script _scaled(_Scale scale) => ParallelScript([
    for (final branch in branches)
      branch._fit(branch.duration!, scale(branch.duration!)),
  ]);
}

/// Lets time pass; see [wait].
final class WaitScript extends Script {
  /// Creates a wait of [duration].
  WaitScript(this.duration) {
    if (duration.isNegative) {
      throw ArgumentError.value(duration, "duration", "Must not be negative");
    }
  }

  @override
  final Duration duration;

  @override
  Script _scaled(_Scale scale) => WaitScript(scale(duration));
}

/// Waits for a [condition]; see [waitUntil].
final class ConditionScript extends Script {
  /// Creates a wait for [condition], for at most [timeout].
  ConditionScript(this.condition, {this.timeout}) {
    if (timeout case final timeout? when timeout.isNegative) {
      throw ArgumentError.value(timeout, "timeout", "Must not be negative");
    }
  }

  /// Ends the wait when it holds.
  final ScriptCondition condition;

  /// Ends the wait when the condition never holds, or null to keep waiting.
  final Duration? timeout;

  @override
  Duration? get duration => null;

  @override
  Script _scaled(_Scale scale) => this;
}

/// Decides what to play when it is reached; see [act].
final class DecisionScript extends Script {
  /// Creates a decision made by [decide].
  const DecisionScript(this.decide);

  /// Stages the writes and returns what to play next.
  final ScriptDecision decide;

  @override
  Duration? get duration => null;

  @override
  Script _scaled(_Scale scale) => this;
}

/// Marks a moment for whoever listens to the player; see [cue].
final class CueScript extends Script {
  /// Creates a cue that carries [payload].
  const CueScript(this.payload);

  /// What to do at this moment, for whoever listens.
  final Object payload;

  @override
  Duration get duration => Duration.zero;

  @override
  Script _scaled(_Scale scale) => this;
}

/// A move that is under way when something else takes its signal over, and how
/// it would have gone on. All times are of the talk.
@internal
class MoveInAir {
  const MoveInAir({
    required this.script,
    required this.left,
    required this.end,
    required this.valueAfter,
  });

  /// The move.
  final TweenScript<Object?> script;

  /// How long it would have taken yet.
  final Duration left;

  /// Where it was going.
  final Object? end;

  /// What it would show some time from the moment it was taken over.
  final Object? Function(Duration time) valueAfter;
}

/// A move of [signal] to [end] over [duration].
///
/// Calling a signal makes one between fixed values, such as
/// `height(1, 400.ms)` ([Signal.call]).
final class TweenScript<T> extends Script with TweenChain<T> {
  /// Creates a move whose ends follow the signals they read. Once the move
  /// finishes, the signal continues to follow [end] until another write.
  TweenScript.derived({
    required this.signal,
    required this.end,
    required this.duration,
    this.begin,
    this.curve = Curves.easeInOutCubic,
    TweenBuilder<T>? builder,
    this.flows = false,
    @internal this.over,
  }) : builder = builder ?? (defaultTween<T>) {
    if (duration.isNegative) {
      throw ArgumentError.value(duration, "duration", "Must not be negative");
    }
  }

  @override
  final Signal<T> signal;

  /// Where it goes.
  final SignalValueBuilder<T> end;

  /// Where it starts, or null for wherever it is when the move starts.
  final SignalValueBuilder<T>? begin;

  /// How the progress runs over time.
  final Curve curve;

  /// Makes the tween between the two ends, unless the move takes no time.
  final TweenBuilder<T> builder;

  /// Whether it takes over from a move of its signal that is still under way
  /// without a jump in speed, and flows on into the next stage when next is
  /// pressed early; see [Signal.flow].
  final bool flows;

  /// The move it takes over from, or null for the one that moves its signal
  /// when it starts.
  @internal
  final MoveInAir? over;

  @override
  final Duration duration;

  @override
  List<TweenScript<T>> get tweens => [this];

  /// Starts a track in [signals], taking the implicit start from [current].
  /// Each sample holds its own progress so snapshots keep following the
  /// endpoints at the moment they captured. With [below], what the move it takes
  /// over from shows at each sample, it starts from there. The track
  /// `isFixed` when no signal changes its ends on the way.
  @internal
  ({T begin, bool isFixed, SignalData<T> Function(double) sample}) track(
    Signals signals,
    Object? Function() current, {
    Object? Function()? below,
  }) {
    final inputs = DerivedSignals(signals: signals);
    final start = begin;
    final from = start == null ? current() as T : start(inputs);
    final to = end(inputs);
    if (inputs.dependencies.isEmpty) {
      final isInstant = duration == Duration.zero;
      final tween = isInstant ? null : builder(from, to);
      if (below != null) {
        return (
          begin: from,
          isFixed: true,
          sample: (progress) => signal.dataOf(
            progress >= 1
                ? to
                : builder(
                    below() as T,
                    to,
                  ).transform(curve.transform(progress)),
          ),
        );
      }
      return (
        begin: from,
        isFixed: true,
        sample: (progress) => signal.dataOf(
          progress >= 1 || tween == null
              ? to
              : tween.transform(curve.transform(progress)),
        ),
      );
    }

    SignalData<T> sample(double progress) {
      if (progress >= 1) {
        return DerivedSignalData<T>(end, to, debugLabel: signal.debugLabel);
      }
      final eased = curve.transform(progress);
      return DerivedSignalData<T>(
        (read) {
          final a = start == null ? from : start(read);
          return builder(a, end(read)).transform(eased);
        },
        from,
        debugLabel: signal.debugLabel,
      );
    }

    return (begin: from, isFixed: false, sample: sample);
  }

  /// The rest of this move after next was pressed, out of [move] to what the
  /// signal holds in [signals] once the stage has ended.
  @internal
  TweenScript<T> landing(MoveInAir move, Signals signals) {
    final to = signals.read(signal);
    const least = Duration(milliseconds: 600);
    final goesElsewhere = to != move.end && move.left < least;
    return TweenScript<T>.derived(
      signal: signal,
      end: (_) => to,
      duration: goesElsewhere ? least : move.left,
      curve: const FlowCurve(),
      builder: builder,
      flows: flows,
      over: move,
    );
  }

  /// A copy of this move with the given fields replaced.
  TweenScript<T> copyWith({
    Signal<T>? signal,
    SignalValueBuilder<T>? begin,
    SignalValueBuilder<T>? end,
    Duration? duration,
    Curve? curve,
    TweenBuilder<T>? builder,
  }) => TweenScript<T>.derived(
    signal: signal ?? this.signal,
    flows: flows,
    over: over,
    begin: begin ?? this.begin,
    end: end ?? this.end,
    duration: duration ?? this.duration,
    curve: curve ?? this.curve,
    builder: builder ?? this.builder,
  );

  @override
  Script _scaled(_Scale scale) => copyWith(duration: scale(duration));
}

/// Chains moves of one signal into an ordinary sequence of scripts.
mixin TweenChain<T> {
  /// The signal every move animates.
  Signal<T> get signal;

  /// The moves in playback order.
  List<TweenScript<T>> get tweens;

  /// Continues to [value], keeping the last move's duration and curve
  /// unless given new ones.
  TweenSequenceScript<T> to(T value, {Duration? duration, Curve? curve}) =>
      next((_) => value, duration: duration, curve: curve);

  /// Continues from the previous endpoint to the value [target] computes.
  TweenSequenceScript<T> next(
    SignalValueBuilder<T> target, {
    Duration? duration,
    Curve? curve,
  }) {
    final last = tweens.lastOrNull;
    return extend(
      TweenScript<T>.derived(
        signal: signal,
        begin: last?.end,
        end: target,
        duration: duration ?? last?.duration ?? Duration.zero,
        curve: curve ?? last?.curve ?? Curves.easeInOutCubic,
        builder: last?.builder,
      ),
    );
  }

  /// Plays [move] next. It must move the same signal.
  TweenSequenceScript<T> extend(TweenScript<T> move) =>
      TweenSequenceScript<T>(signal: signal, tweens: [...tweens, move]);
}

/// A sequence of moves of one signal. See [TweenChain.to].
final class TweenSequenceScript<T> extends SequenceScript with TweenChain<T> {
  /// Plays [tweens] in order, all on [signal].
  TweenSequenceScript({
    required this.signal,
    required Iterable<TweenScript<T>> tweens,
  }) : super(tweens) {
    if (this.tweens.any((step) => step.signal != signal)) {
      throw ArgumentError("Every tween in a chain must move the same signal");
    }
  }

  @override
  final Signal<T> signal;

  @override
  List<TweenScript<T>> get tweens => this.steps.cast<TweenScript<T>>();
}

/// Plays [body] while [binding] holds; see [Script.withBinding].
final class BoundScript extends Script {
  /// Creates a scope in which [binding] holds.
  const BoundScript(this.binding, this.body);

  /// What holds while [body] plays.
  final Binding<Object?> binding;

  /// What plays in the scope.
  final Script body;

  @override
  Duration? get duration => body.duration;

  @override
  Script _scaled(_Scale scale) => BoundScript(binding, body._scaled(scale));
}

/// Plays [body] as the only script under [key]; see [Script.keyed].
final class KeyedScript extends Script {
  /// Creates a script that replaces whatever plays under [key].
  const KeyedScript(this.key, this.body);

  /// What the script is known by, compared with `==`.
  final Object key;

  /// What plays under the key.
  final Script body;

  @override
  Duration? get duration => body.duration;

  @override
  Script _scaled(_Scale scale) => KeyedScript(key, body._scaled(scale));
}

/// Plays [body] over and over; see [Script.loop].
final class LoopScript extends Script {
  /// Creates a loop of [times] rounds, or an endless one.
  LoopScript(this.body, {this.times}) {
    if (times case final times? when times < 0) {
      throw ArgumentError.value(times, "times", "Must not be negative");
    }
  }

  /// What one round plays.
  final Script body;

  /// How many rounds there are, or null for no end.
  final int? times;

  @override
  Duration? get duration {
    final times = this.times;
    final round = body.duration;
    if (times == null || round == null) return null;
    return round * times;
  }

  @override
  Script _scaled(_Scale scale) {
    final times = this.times!;
    if (times == 0) return this;
    final total = scale(duration!);
    final round = total ~/ times;
    return SequenceScript([
      LoopScript(body._fit(body.duration!, round), times: times),
      WaitScript(total - round * times),
    ]);
  }
}

/// A position on a script and what starts there; see [Script.at].
final class ScriptPoint {
  /// Creates a point at [progress] that starts [script].
  ScriptPoint(this.progress, this.script, {this.name}) {
    if (progress >= 0 && progress <= 1) return;
    throw ArgumentError.value(progress, "progress", "Must be from 0 to 1");
  }

  /// How far along the script it is attached to, from 0 to 1.
  final double progress;

  /// What starts there.
  final Script script;

  /// What an editor calls this point, or null when it has no name.
  final String? name;
}

/// Plays [host] and starts a script at each of its [points]; see [Script.at].
final class AttachedScript extends Script {
  /// Creates a script with [points] on [host].
  AttachedScript(this.host, Iterable<ScriptPoint> points)
    : points = List.unmodifiable(points) {
    final names = <String>{};
    for (final ScriptPoint(:name, :progress) in this.points) {
      if (name != null && !names.add(name)) {
        throw ArgumentError.value(name, "name", "Used twice on one script");
      }
      if (progress > 0 && progress < 1 && host.duration == null) {
        throw ArgumentError.value(
          progress,
          "progress",
          "This script has no known duration, so only its start (0) and "
              "completion (1) are known positions",
        );
      }
    }
  }

  /// The script the points are positions of.
  final Script host;

  /// What starts along the way.
  final List<ScriptPoint> points;

  @override
  Duration? get duration {
    final span = host.duration;
    if (span == null) return null;
    var total = span;
    for (final point in points) {
      final length = point.script.duration;
      if (length == null) return null;
      total = _longer(total, momentAt(span, point.progress) + length);
    }
    return total;
  }

  @override
  Script at(double progress, Script script, {String? name}) => AttachedScript(
    host,
    [...points, ScriptPoint(progress, script, name: name)],
  );

  @override
  Script lasting(Duration duration) =>
      AttachedScript(host.lasting(duration), points);

  @override
  Script _scaled(_Scale scale) {
    final span = host.duration!;
    final scaledSpan = scale(span);
    return AttachedScript(host._fit(span, scaledSpan), [
      for (final ScriptPoint(:progress, :script, :name) in points)
        ScriptPoint(
          progress,
          script._fit(
            script.duration!,
            _longer(
              scale(momentAt(span, progress) + script.duration!) -
                  momentAt(scaledSpan, progress),
              Duration.zero,
            ),
          ),
          name: name,
        ),
    ]);
  }
}

/// What a decision reads and writes the signals through; see [act].
///
/// It is only open while the decision runs.
abstract interface class ScriptTransaction {
  /// The value of [signal] as it was when the decision started, whatever was
  /// staged since.
  T read<T>(Signal<T> signal);

  /// Stages [value] for [signal]. The last value staged for a signal counts.
  void set<T>(Signal<T> signal, T value);

  /// Stages what [change] makes of the value staged for [signal] before, or
  /// of the value it holds itself, without the bindings on it.
  void update<T>(Signal<T> signal, T Function(T value) change);
}
