import "package:material_ui/material_ui.dart";
import "package:matrix4_transform/matrix4_transform.dart";
import "package:presentor/presentor.dart";

/// The identity transform, the default value of a [Matrix4Signal].
Matrix4 defaultMatrix4() => Matrix4.identity();

/// A signal that holds a transform, such as a move, scale or rotation of a widget, with helpers to animate it.
class Matrix4Signal extends Signal<Matrix4> {
  /// Creates a transform signal, the identity unless [defaultValue] says otherwise.
  factory Matrix4Signal({
    ValueFetcher<Matrix4>? defaultValue,
    String? debugLabel,
  }) => Matrix4Signal.internal(
    () => ConstantSignalData<Matrix4>(
      (defaultValue ?? defaultMatrix4)(),
      debugLabel: debugLabel,
    ),
    debugLabel: debugLabel,
  );

  /// Creates a transform signal from a factory of its data.
  Matrix4Signal.internal(super.dataFactory, {super.debugLabel, super.origin})
    : super.internal();

  /// Creates a transform signal that starts at [value].
  factory Matrix4Signal.constant(Matrix4 value, {String? debugLabel}) =>
      Matrix4Signal(defaultValue: () => value, debugLabel: debugLabel);

  /// Creates a transform signal that starts moved by [x] and [y] and scaled by [scale].
  factory Matrix4Signal.transformed({
    double x = 0.0,
    double y = 0.0,
    double scale = 1.0,
  }) => Matrix4Signal(
    defaultValue: () =>
        Matrix4.translationValues(x, y, 0.0).scaledByDouble(scale, scale, 1, 1),
  );

  /// Creates [count] identity transforms labelled `"${label}_$index"`.
  static List<Matrix4Signal> list(int count, {String? label}) => labeledList(
    count,
    (_, label) => Matrix4Signal(debugLabel: label),
    label: label,
  );

  @override
  Matrix4Signal fillinDebugLabel(String? label, {bool force = false}) {
    if (label == null || (debugLabel != null && !force)) return this;
    return Matrix4Signal.internal(
      dataFactory,
      debugLabel: label,
      origin: identity,
    );
  }

  @override
  SignalTweenChoreographer<Matrix4> call(
    Matrix4 to,
    Duration duration, {
    Matrix4? from,
    Curve curve = Curves.easeInOutCubic,
    Tween<Matrix4> Function(Matrix4, Matrix4)? builder,
  }) => SignalTweenChoreographer.constant(
    signal: this,
    begin: from,
    end: to,
    duration: duration,
    curve: curve,
    builder: builder ?? (from, to) => Matrix4Tween(begin: from, end: to),
  );

  /// Transforms the current matrix4 to the given matrix4
  SignalTweenChoreographer<Matrix4> transform(
    Matrix4Transform to,
    Duration duration, {
    Curve curve = Curves.easeInOutCubic,
    Matrix4Transform? from,
  }) => call(to.matrix4, duration, from: from?.matrix4, curve: curve);

  /// Translates the current matrix4 to it's original position.
  /// Repeating the same translation will have no effect.
  SignalTweenChoreographer<Matrix4> translate(
    Duration duration, {
    double x = 0.0,
    double y = 0.0,
    Curve curve = Curves.easeInOutCubic,
    double? fromX,
    double? fromY,
  }) {
    return transform(
      Matrix4Transform().translate(x: x, y: y),
      duration,
      curve: curve,
      from: fromX != null || fromY != null
          ? Matrix4Transform().translate(x: fromX ?? x, y: fromY ?? y)
          : null,
    );
  }

  /// Scales the current matrix4 to its absolute scale.
  /// Repeating the same scale will have no effect.
  SignalTweenChoreographer<Matrix4> scale(
    double scale,
    Duration duration, {
    Curve curve = Curves.easeInOutCubic,
    double? from,
  }) => transform(
    Matrix4Transform().scale(scale),
    duration,
    curve: curve,
    from: from != null ? Matrix4Transform().scale(from) : null,
  );

  /// Rotates the current matrix4 to its absolute rotation.
  /// Repeating the same rotation will have no effect.
  /// The rotation is in radians.
  SignalTweenChoreographer<Matrix4> rotate(
    double angle,
    Duration duration, {
    Curve curve = Curves.easeInOutCubic,
    double? from,
  }) => transform(
    Matrix4Transform().rotate(angle),
    duration,
    curve: curve,
    from: from != null ? Matrix4Transform().rotate(from) : null,
  );
}

/// Chains transform moves after a single tween of a transform signal.
extension Matrix4SignalTweenChoreographerExtension
    on SignalTweenChoreographer<Matrix4> {
  /// Continues the transform from the ending value of the previous transform.
  /// If duration or curve is not specified, it will use the previous values.
  SignalMultiTweenChoreographer<Matrix4> transformTo(
    Matrix4Transform to, {
    Duration? duration,
    Curve? curve,
  }) {
    return SignalMultiTweenChoreographer<Matrix4>(
      signal: signal,
      choreographers: [
        this,
        SignalTweenChoreographer<Matrix4>(
          signal: signal,
          begin: end,
          end: (_) => to.matrix4,
          duration: duration ?? this.duration,
          curve: curve ?? this.curve,
          builder: builder,
        ),
      ],
    );
  }

  /// Continues the transform from the ending value of the previous transform.
  /// If duration or curve is not specified, it will use the previous values.
  SignalMultiTweenChoreographer<Matrix4> translateTo({
    double x = 0.0,
    double y = 0.0,
    Duration? duration,
    Curve? curve,
  }) => transformTo(
    Matrix4Transform().translate(x: x, y: y),
    duration: duration,
    curve: curve,
  );

  /// Continues the transform from the ending value of the previous transform.
  /// If duration or curve is not specified, it will use the previous values.
  SignalMultiTweenChoreographer<Matrix4> scaleTo(
    double scale, {
    Duration? duration,
    Curve? curve,
  }) => transformTo(
    Matrix4Transform().scale(scale),
    duration: duration,
    curve: curve,
  );

  /// Continues the transform from the ending value of the previous transform.
  /// If duration or curve is not specified, it will use the previous values.
  /// The rotation is in radians.
  SignalMultiTweenChoreographer<Matrix4> rotateTo(
    double angle, {
    Duration? duration,
    Curve? curve,
  }) => transformTo(
    Matrix4Transform().rotate(angle),
    duration: duration,
    curve: curve,
  );
}

/// Chains transform moves after several tweens of a transform signal.
extension Matrix4SignalMultiTweenChoreographerExtension
    on SignalMultiTweenChoreographer<Matrix4> {
  /// Continues the transform from the ending value of the previous transform.
  /// If duration or curve is not specified, it will use the previous values.
  SignalMultiTweenChoreographer<Matrix4> transformTo(
    Matrix4Transform to, {
    Duration? duration,
    Curve? curve,
  }) {
    final last = choreographers.lastOrNull;
    return SignalMultiTweenChoreographer<Matrix4>(
      signal: signal,
      choreographers: [
        ...choreographers,
        SignalTweenChoreographer<Matrix4>(
          signal: signal,
          begin: last?.end,
          end: (_) => to.matrix4,
          duration: duration ?? last?.duration ?? Duration.zero,
          curve: curve ?? last?.curve ?? Curves.easeInOutCubic,
          builder: last?.builder ?? (a, b) => Matrix4Tween(begin: a, end: b),
        ),
      ],
    );
  }

  /// Continues the transform from the ending value of the previous transform.
  /// If duration or curve is not specified, it will use the previous values.
  SignalMultiTweenChoreographer<Matrix4> translateTo({
    double x = 0.0,
    double y = 0.0,
    Duration? duration,
    Curve? curve,
  }) => transformTo(
    Matrix4Transform().translate(x: x, y: y),
    duration: duration,
    curve: curve,
  );

  /// Continues the transform from the ending value of the previous transform.
  /// If duration or curve is not specified, it will use the previous values.
  SignalMultiTweenChoreographer<Matrix4> scaleTo(
    double scale, {
    Duration? duration,
    Curve? curve,
  }) => transformTo(
    Matrix4Transform().scale(scale),
    duration: duration,
    curve: curve,
  );

  /// Continues the transform from the ending value of the previous transform.
  /// If duration or curve is not specified, it will use the previous values.
  /// The rotation is in radians.
  SignalMultiTweenChoreographer<Matrix4> rotateTo(
    double angle, {
    Duration? duration,
    Curve? curve,
  }) => transformTo(
    Matrix4Transform().rotate(angle),
    duration: duration,
    curve: curve,
  );
}
