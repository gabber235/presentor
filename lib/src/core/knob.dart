import "package:presentor/presentor.dart";

/// A named value a slide is tuned with, such as how far a ship turns or how
/// long a pour takes, that can be set from outside the code.
///
/// A knob is a [Signal]: read it with `ref.read` in an animation script or
/// `ref.watch` in a widget, like any other signal. It has its [fallback]
/// until the [Overrides] of the [Signals] it is read from give a value for
/// its [name], for example a tool that draws a slide with several values
/// side by side to pick the best one. Its value is fixed from where the
/// slide starts;
/// an animation may still set or animate it like any signal, and going back
/// a stage starts it from that value again.
///
/// ```dart
/// final shipTurn = Knob.number("shipTurn", 0.6);
/// final pour = Knob.duration("pour", 800.ms);
///
/// yield* ref.waitFor(ref.read(pour));
/// ```
class Knob<T> extends Signal<T> {
  /// A knob called [name] with [fallback] as its value until it is set,
  /// that turns a value from outside, such as a number from JSON, into its
  /// type with [decode], which returns `null` for a value that does not fit.
  Knob(this.name, this.fallback, {required T? Function(Object? value) decode})
    : _decode = decode,
      super.internal(
        () => ConstantSignalData<T>(fallback, debugLabel: name),
        debugLabel: name,
      );

  /// A knob of a number, set from any number or numeric string.
  static Knob<double> number(String name, double fallback) =>
      Knob(name, fallback, decode: _number);

  /// A knob of a whole number, set from a whole number or numeric string.
  static Knob<int> integer(String name, int fallback) =>
      Knob(name, fallback, decode: _integer);

  /// A knob of a duration, set from milliseconds or a written duration such
  /// as `"250ms"` or `"1.5s"`.
  static Knob<Duration> duration(String name, Duration fallback) =>
      Knob(name, fallback, decode: _duration);

  /// A knob that is on or off, set from `true` or `false`.
  static Knob<bool> toggle(String name, {required bool fallback}) =>
      Knob(name, fallback, decode: (value) => value is bool ? value : null);

  /// What the knob is called where it is set.
  final String name;

  /// The value of the knob until it is set.
  final T fallback;

  final T? Function(Object? value) _decode;

  /// Starts with the value the [Overrides] of [signals] give for [name], if
  /// any.
  @override
  SignalData<T> startIn(Signals signals) {
    final value = signals.overrides.valueOf(StudioSetting.knob, name);
    if (value == null) return super.startIn(signals);
    return ConstantSignalData<T>(decode(value), debugLabel: name);
  }

  /// The value [value], given from outside, means for this knob.
  ///
  /// Throws an [ArgumentError] naming the knob when it does not fit.
  T decode(Object? value) =>
      _decode(value) ??
      (throw ArgumentError(
        '$value does not fit the knob "$name", whose value is like '
        "$fallback",
      ));

  static double? _number(Object? value) => switch (value) {
    final num number => number.toDouble(),
    final String text => double.tryParse(text),
    _ => null,
  };

  static int? _integer(Object? value) => switch (value) {
    final int number => number,
    final double number when number == number.roundToDouble() => number.toInt(),
    final String text => int.tryParse(text),
    _ => null,
  };

  static Duration? _duration(Object? value) {
    Duration milliseconds(num count) =>
        Duration(microseconds: (count * 1000).round());
    return switch (value) {
      final num count => milliseconds(count),
      final String text => switch (RegExp(
        r"^\s*([0-9.]+)\s*(ms|s)\s*$",
      ).firstMatch(text)) {
        final match? => switch (double.tryParse(match[1]!)) {
          final count? => milliseconds(match[2] == "s" ? count * 1000 : count),
          null => null,
        },
        null => null,
      },
      _ => null,
    };
  }
}

/// The value of one knob that a slide read: what it is set to and what it
/// would be otherwise.
class KnobSetting {
  /// Creates the setting of the knob [name] at [value], which would be [fallback] otherwise.
  const KnobSetting(this.name, this.value, this.fallback);

  /// The name of the knob.
  final String name;

  /// The value the knob is set to.
  final Object? value;

  /// The value the knob has when it is not set.
  final Object? fallback;

  /// The setting as JSON, for the `deck` command's report.
  Map<String, Object?> toJson() => {
    "name": name,
    "value": _json(value),
    "fallback": _json(fallback),
  };

  static Object? _json(Object? value) => switch (value) {
    final Duration duration => "${duration.inMilliseconds}ms",
    null || num() || bool() || String() => value,
    _ => value.toString(),
  };

  @override
  String toString() =>
      "$name = ${_json(value)}${value == fallback ? "" : " (fallback ${_json(fallback)})"}";
}
