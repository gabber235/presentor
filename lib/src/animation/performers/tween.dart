import "package:material_ui/material_ui.dart";
import "package:presentor/src/animation/animator.dart";
import "package:presentor/src/animation/performers/signal.dart";
import "package:presentor/src/core/signal.dart";

/// Moves [signal] along [tween] over [duration] with fixed ends. [SignalTweenChoreographer] makes one when neither end depends on other signals.
class TweenPerformerFactory<T> extends PerformerFactory {
  /// Creates a tween of [signal] along [tween].
  TweenPerformerFactory({
    required this.animatorTime,
    required this.signal,
    required this.tween,
    required this.duration,
    this.curve = Curves.easeInOutCubic,
  });

  /// The clock the tween plays against.
  final AnimatorTime animatorTime;

  /// The signal that moves.
  final Signal<T> signal;

  /// Gives the value at each point of the move.
  final Tween<T> tween;

  /// How long the move takes.
  final Duration duration;

  /// The easing of the move.
  final Curve curve;

  @override
  Iterator<Performer> get iterator => TweenPerformer(
    animatorTime: animatorTime,
    signal: signal,
    tween: tween,
    duration: duration,
    curve: curve,
  );
}

/// The running state of a [TweenPerformerFactory].
class TweenPerformer<T> implements TimedPerformer {
  /// Creates the running state of a tween of [signal] along [tween].
  TweenPerformer({
    required this.animatorTime,
    required this.signal,
    required this.tween,
    required this.duration,
    this.curve = Curves.easeInOutCubic,
  });

  /// The clock the tween plays against.
  final AnimatorTime animatorTime;

  /// The signal that moves.
  final Signal<T> signal;

  /// Gives the value at each point of the move.
  final Tween<T> tween;

  /// How long the move takes.
  final Duration duration;

  /// The easing of the move.
  final Curve curve;

  Duration? _start;
  Duration _elapsed = Duration.zero;
  Duration? _finishedAt;
  bool get _finished => _finishedAt != null;

  @override
  Duration? get finishedAt => _finishedAt;

  @override
  void startAt(Duration start) => _start ??= start;

  @override
  Performer get current => SignalFrame.constant(
    signal,
    tween.transform(curve.transform(_tweenProgress(_elapsed, duration))),
    at: _finishedAt,
  );

  @override
  bool moveNext() {
    if (_finished) return false;

    final start = _start ??= animatorTime.nextStart;
    _elapsed = animatorTime.elapsed - start;
    _finishedAt = animatorTime.endedAt(start + duration);
    return true;
  }
}

/// A performer factory that creates tweens with dynamically computed begin/end values.
///
/// Unlike [TweenPerformerFactory] which computes tween endpoints once at generation time,
/// this factory recomputes the begin and end values on every frame by evaluating the
/// provided builder functions. This allows animations to reactively respond to changes
/// in dependent signals.
///
/// This is particularly useful when animating values that depend on other signals,
/// such as positions that depend on sizes. When those size signals change, the
/// position animation automatically adjusts its target without needing to be regenerated.
///
/// Example:
/// ```dart
/// DerivedTweenPerformerFactory<Offset>(
///   animatorTime: animatorTime,
///   signals: signals,
///   signal: positionSignal,
///   beginBuilder: (signals) => signals.read(startPositionSignal),
///   endBuilder: (signals) {
///     final size = signals.read(sizeSignal);
///     return Offset(size.width / 2, size.height / 2);
///   },
///   tweenBuilder: (begin, end) => Tween(begin: begin, end: end),
///   duration: 500.milliseconds,
/// )
/// ```
class DerivedTweenPerformerFactory<T> extends PerformerFactory {
  /// Creates a tween of [signal] whose ends follow other signals.
  DerivedTweenPerformerFactory({
    required this.animatorTime,
    required this.signals,
    required this.signal,
    required this.beginBuilder,
    required this.endBuilder,
    required this.tweenBuilder,
    required this.duration,
    this.curve = Curves.easeInOutCubic,
  });

  /// The clock the tween plays against.
  final AnimatorTime animatorTime;

  /// The signals the ends are worked out from.
  final Signals signals;

  /// The signal that moves.
  final Signal<T> signal;

  /// Works out where the move starts.
  final T Function(DerivedSignals) beginBuilder;

  /// Works out where the move ends.
  final T Function(DerivedSignals) endBuilder;

  /// Makes the tween between the two ends.
  final Tween<T> Function(T begin, T end) tweenBuilder;

  /// How long the move takes.
  final Duration duration;

  /// The easing of the move.
  final Curve curve;

  @override
  Iterator<Performer> get iterator => DerivedTweenPerformer(
    animatorTime: animatorTime,
    signals: signals,
    signal: signal,
    beginBuilder: beginBuilder,
    endBuilder: endBuilder,
    tweenBuilder: tweenBuilder,
    duration: duration,
    curve: curve,
  );
}

/// Iterator implementation for [DerivedTweenPerformerFactory].
///
/// This performer recomputes the tween's begin and end values on every frame
/// by calling the builder functions. The resulting [SignalFrame] contains a
/// [DerivedSignalData] that will be evaluated whenever the signal is read,
/// ensuring the animated value stays in sync with its dependencies.
class DerivedTweenPerformer<T> implements TimedPerformer {
  /// Creates the running state of a tween whose ends follow other signals.
  DerivedTweenPerformer({
    required this.animatorTime,
    required this.signals,
    required this.signal,
    required this.beginBuilder,
    required this.endBuilder,
    required this.tweenBuilder,
    required this.duration,
    this.curve = Curves.easeInOutCubic,
  });

  /// The clock the tween plays against.
  final AnimatorTime animatorTime;

  /// The signals the ends are worked out from.
  final Signals signals;

  /// The signal that moves.
  final Signal<T> signal;

  /// Works out where the move starts.
  final T Function(DerivedSignals) beginBuilder;

  /// Works out where the move ends.
  final T Function(DerivedSignals) endBuilder;

  /// Makes the tween between the two ends.
  final Tween<T> Function(T begin, T end) tweenBuilder;

  /// How long the move takes.
  final Duration duration;

  /// The easing of the move.
  final Curve curve;

  Duration? _start;
  Duration _elapsed = Duration.zero;
  Duration? _finishedAt;
  bool get _finished => _finishedAt != null;

  @override
  Duration? get finishedAt => _finishedAt;

  @override
  void startAt(Duration start) => _start ??= start;

  @override
  Performer get current {
    final progress = _tweenProgress(_elapsed, duration);
    final curvedProgress = curve.transform(progress);

    return SignalFrame(
      signal,
      DerivedSignalData<T>((derivedSignals) {
        final begin = beginBuilder(derivedSignals);
        final end = endBuilder(derivedSignals);
        final tween = tweenBuilder(begin, end);
        return tween.transform(curvedProgress);
      }, signals.read(signal)),
      at: _finishedAt,
    );
  }

  @override
  bool moveNext() {
    if (_finished) return false;

    final start = _start ??= animatorTime.nextStart;
    _elapsed = animatorTime.elapsed - start;
    _finishedAt = animatorTime.endedAt(start + duration);
    return true;
  }
}

double _tweenProgress(Duration elapsed, Duration duration) {
  if (duration <= Duration.zero) return 1.0;
  return (elapsed.inMicroseconds / duration.inMicroseconds).clamp(0.0, 1.0);
}
