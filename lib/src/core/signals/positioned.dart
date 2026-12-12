import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// The origin, the default value of a [PositionedSignal].
Offset defaultPosition() => Offset.zero;

/// A signal that holds a position on the slide, with helpers to animate it.
class PositionedSignal extends Signal<Offset> {
  /// Creates a position signal, at the origin unless [defaultValue] says otherwise.
  factory PositionedSignal([
    ValueFetcher<Offset>? defaultValue,
    String? debugLabel,
  ]) => PositionedSignal.internal(
    () => ConstantSignalData<Offset>(
      (defaultValue ?? defaultPosition)(),
      debugLabel: debugLabel,
    ),
    debugLabel: debugLabel,
  );

  /// Creates a position signal from a factory of its data.
  PositionedSignal.internal(super.dataFactory, {super.debugLabel, super.origin})
    : super.internal();

  /// Creates a position signal that starts at [value].
  factory PositionedSignal.constant(Offset value, {String? debugLabel}) =>
      PositionedSignal(() => value, debugLabel);

  @override
  PositionedSignal fillinDebugLabel(String? label, {bool force = false}) {
    if (label == null || (debugLabel != null && !force)) return this;
    return PositionedSignal.internal(
      dataFactory,
      debugLabel: label,
      origin: identity,
    );
  }

  /// Moves to [to] along an arc over [duration], instead of in a straight line.
  SignalTweenChoreographer<Offset> arc(
    Offset to,
    Duration duration, {
    Curve curve = Curves.linear,
  }) => SignalTweenChoreographer.constant(
    signal: this,
    end: to,
    duration: duration,
    curve: curve,
    builder: (begin, end) => MaterialPointArcTween(begin: begin, end: end),
  );
}
