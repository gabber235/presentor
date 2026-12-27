import "package:material_ui/material_ui.dart";
import "package:presentor/src/animation/closure_tween.dart";
import "package:presentor/src/core/signal.dart";

/// Makes the tween that moves a signal from [begin] to [end].
typedef TweenBuilder<T> = Tween<T> Function(T begin, T end);

/// Works out a value for a signal from other signals, which it may read through [DerivedSignals].
typedef SignalValueBuilder<T> = T Function(DerivedSignals signals);

/// Creates the tween used when an animation does not pass its own builder.
///
/// Values with a dedicated Flutter interpolation use it: [int] values are
/// rounded to whole numbers (a [double] never is, also in a browser, where
/// 1.0 is an [int] too), and [Color], [Offset], [Size], [Rect],
/// [Alignment], [EdgeInsets], [BorderRadius], [TextStyle] and [Matrix4] use
/// their own `lerp`. Any other value falls back to a plain [Tween], which
/// requires the type to support `+`, `-` and `*` with a [double].
Tween<T> defaultTween<T>(T begin, T end) {
  final lerp = <T>[] is List<double?> ? null : _lerpFor(begin, end);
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
