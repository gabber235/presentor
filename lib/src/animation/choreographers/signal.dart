import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// Makes the tween that moves a signal from [begin] to [end].
typedef TweenBuilder<T> = Tween<T> Function(T begin, T end);

/// Works out a value for a signal from other signals, which it may read through [DerivedSignals].
typedef SignalValueBuilder<T> = T Function(DerivedSignals signals);

/// Creates the tween used when an animation does not pass its own builder.
///
/// Values with a dedicated Flutter interpolation use it: [int] values are
/// rounded to whole numbers, and [Color], [Offset], [Size], [Rect],
/// [Alignment], [EdgeInsets], [BorderRadius], [TextStyle] and [Matrix4] use
/// their own `lerp`. Any other value falls back to a plain [Tween], which
/// requires the type to support `+`, `-` and `*` with a [double].
Tween<T> defaultTween<T>(T begin, T end) {
  final lerp = _lerpFor(begin, end);
  if (lerp == null) return Tween<T>(begin: begin, end: end);
  return ClosureTween<T>(begin: begin, end: end, closure: (t) => lerp(t) as T);
}

Object? Function(double t)? _lerpFor(Object? begin, Object? end) {
  return switch ((begin, end)) {
    (final int a, final int b) => IntTween(begin: a, end: b).lerp,
    (final Color a, final Color b) => (t) => Color.lerp(a, b, t),
    (final Offset a, final Offset b) => (t) => Offset.lerp(a, b, t),
    (final Size a, final Size b) => (t) => Size.lerp(a, b, t),
    (final Rect a, final Rect b) => (t) => Rect.lerp(a, b, t),
    (final Alignment a, final Alignment b) => (t) => Alignment.lerp(a, b, t),
    (final EdgeInsets a, final EdgeInsets b) => (t) => EdgeInsets.lerp(a, b, t),
    (final BorderRadius a, final BorderRadius b) => (t) => BorderRadius.lerp(
      a,
      b,
      t,
    ),
    (final TextStyle a, final TextStyle b) => (t) => TextStyle.lerp(a, b, t),
    (final Matrix4 a, final Matrix4 b) => Matrix4Tween(begin: a, end: b).lerp,
    _ => null,
  };
}

/// Animates [signal] from [begin] to [end] over [duration].
/// | This is what most slide animations are built from. Chain more moves of the same signal with [SignalTweenChoreographerExtension.to].
class SignalTweenChoreographer<T> extends Choreographer {
  /// Creates a tween whose ends may depend on other signals.
  SignalTweenChoreographer({
    required this.signal,
    required this.end,
    required this.duration,
    TweenBuilder<T>? builder,
    this.begin,
    this.curve = Curves.easeInOutCubic,
  }) : builder = builder ?? defaultTween<T>;

  /// Creates a tween between fixed values; without [begin] it starts from the signal's value at that moment.
  factory SignalTweenChoreographer.constant({
    required Signal<T> signal,
    required T end,
    required Duration duration,
    TweenBuilder<T>? builder,
    T? begin,
    Curve curve = Curves.easeInOutCubic,
  }) {
    return SignalTweenChoreographer(
      signal: signal,
      begin: begin != null ? (_) => begin : null,
      end: (_) => end,
      duration: duration,
      builder: builder,
      curve: curve,
    );
  }

  /// The signal that moves.
  final Signal<T> signal;

  /// Works out where the move starts, or `null` to start from the signal's value when the move begins.
  final SignalValueBuilder<T>? begin;

  /// Works out where the move ends.
  final SignalValueBuilder<T> end;

  /// How long the move takes.
  final Duration duration;

  /// The easing of the move.
  final Curve curve;

  /// Makes the tween between the two ends; [defaultTween] when none is given.
  final TweenBuilder<T> builder;

  /// Creates the tween performer.
  ///
  /// The begin and end values are read when the tween first ticks, not when
  /// it is generated, so a tween that starts later (after a delay, a stagger
  /// offset or another animation of the same signal) continues from the value
  /// the signal has at that moment.
  @override
  Performer generate(AnimationRef ref) =>
      LazyPerformerFactory(() => _generateNow(ref));

  Performer _generateNow(AnimationRef ref) {
    final currentValue = ref.signals.read(signal);
    final derivedSignalsForBegin = DerivedSignals(signals: ref.signals);
    final derivedSignalsForEnd = DerivedSignals(signals: ref.signals);

    final beginValue = begin?.call(derivedSignalsForBegin) ?? currentValue;
    final endValue = end(derivedSignalsForEnd);

    final hasDependencies =
        derivedSignalsForBegin.dependencies.isNotEmpty ||
        derivedSignalsForEnd.dependencies.isNotEmpty;

    if (!hasDependencies) {
      final tween = builder(beginValue, endValue);
      return TweenPerformerFactory(
        animatorTime: ref.animator.animatorTime,
        signal: signal,
        tween: tween,
        duration: duration,
        curve: curve,
      );
    }

    return DerivedTweenPerformerFactory<T>(
      animatorTime: ref.animator.animatorTime,
      signals: ref.signals,
      signal: signal,
      beginBuilder: (signals) {
        final beginResult = begin?.call(signals);
        return beginResult ?? currentValue;
      },
      endBuilder: end,
      tweenBuilder: builder,
      duration: duration,
      curve: curve,
    );
  }

  /// A copy of this tween with the given fields replaced.
  SignalTweenChoreographer<T> copyWith({
    Signal<T>? signal,
    SignalValueBuilder<T>? begin,
    SignalValueBuilder<T>? end,
    Duration? duration,
    Curve? curve,
    TweenBuilder<T>? builder,
  }) {
    return SignalTweenChoreographer<T>(
      signal: signal ?? this.signal,
      begin: begin ?? this.begin,
      end: end ?? this.end,
      duration: duration ?? this.duration,
      curve: curve ?? this.curve,
      builder: builder ?? this.builder,
    );
  }
}

/// Chains further moves of the same signal after a tween.
extension SignalTweenChoreographerExtension<T> on SignalTweenChoreographer<T> {
  /// Continues the tween from the ending value of the previous tween.
  /// If duration or curve is not specified, it will use the previous values.
  SignalMultiTweenChoreographer<T> to(
    T to, {
    Duration? duration,
    Curve? curve,
  }) => next((_) => to, duration: duration, curve: curve);

  /// Continues the tween from the ending value of the previous tween.
  /// If duration or curve is not specified, it will use the previous values.
  SignalMultiTweenChoreographer<T> next(
    SignalValueBuilder<T> to, {
    Duration? duration,
    Curve? curve,
  }) {
    return SignalMultiTweenChoreographer<T>(
      signal: signal,
      choreographers: [
        this,
        SignalTweenChoreographer(
          signal: signal,
          begin: end,
          end: to,
          duration: duration ?? this.duration,
          curve: curve ?? this.curve,
          builder: builder,
        ),
      ],
    );
  }
}

/// Several moves of one signal played one after another, each starting where the one before ended. Made by chaining [SignalTweenChoreographerExtension.to].
class SignalMultiTweenChoreographer<T> extends Choreographer {
  /// Creates a chain of [choreographers] that all move [signal].
  const SignalMultiTweenChoreographer({
    required this.signal,
    required this.choreographers,
  });

  /// The signal every move animates.
  final Signal<T> signal;

  /// The moves, in the order they play.
  final List<SignalTweenChoreographer<T>> choreographers;

  @override
  Performer generate(AnimationRef ref) {
    final performers = choreographers.map((e) => e.generate(ref)).toList();
    return SequencePerformerFactory(performers: performers);
  }

  /// Adds a move to [to]; [duration] and [curve] default to those of the last move.
  SignalMultiTweenChoreographer<T> to(
    T to, {
    Duration? duration,
    Curve? curve,
  }) => next((_) => to, duration: duration, curve: curve);

  /// Adds a move to the value [to] works out; [duration] and [curve] default to those of the last move.
  SignalMultiTweenChoreographer<T> next(
    SignalValueBuilder<T> to, {
    Duration? duration,
    Curve? curve,
  }) {
    final last = choreographers.lastOrNull;
    return SignalMultiTweenChoreographer<T>(
      signal: signal,
      choreographers: [
        ...choreographers,
        SignalTweenChoreographer(
          signal: signal,
          begin: last?.end,
          end: to,
          duration: duration ?? last?.duration ?? Duration.zero,
          curve: curve ?? last?.curve ?? Curves.easeInOutCubic,
          builder: last?.builder,
        ),
      ],
    );
  }

  /// Adds [choreographer], which must move the same [signal], to the end of the chain.
  SignalMultiTweenChoreographer<T> extend(
    SignalTweenChoreographer<T> choreographer,
  ) {
    if (choreographer.signal != signal) {
      throw ArgumentError(
        "Signal must be the same as the original tween signal",
      );
    }

    return SignalMultiTweenChoreographer<T>(
      signal: signal,
      choreographers: [...choreographers, choreographer],
    );
  }
}
