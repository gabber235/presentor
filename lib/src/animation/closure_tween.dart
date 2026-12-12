import "package:material_ui/material_ui.dart";

/// A tween that works out each value with [closure], for types that need their own interpolation.
class ClosureTween<T> extends Tween<T> {
  /// Creates a tween from [begin] to [end] that interpolates with [closure].
  ClosureTween({
    required this.closure,
    required super.begin,
    required super.end,
  });

  /// Returns the value at progress `t`, from 0 at the start to 1 at the end.
  final T Function(double t) closure;

  @override
  T lerp(double t) => closure(t);
}
