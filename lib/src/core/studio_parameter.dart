import "package:presentor/presentor.dart";

/// A knob the author exposes in Studio through [PresenterInterface.parameters].
/// Read it as a signal, including in an action or a script decision.
sealed class StudioParameter<T extends Object> extends Knob<T> {
  StudioParameter._(
    super.name,
    this.label,
    super.fallback, {
    required super.decode,
  }) {
    StudioSetting.knob.check(name);
    if (label.trim().isEmpty) throw ArgumentError.value(label, "label");
    if (problem(fallback) case final message?) {
      throw ArgumentError.value(fallback, "fallback", message);
    }
  }

  /// A choice between stable ids with presenter facing labels.
  static StudioChoice choice(
    String name,
    String label, {
    required String fallback,
    required Map<String, String> choices,
  }) => StudioChoice._(name, label, fallback, Map.unmodifiable(choices));

  /// A whole number with inclusive limits.
  static StudioInteger integer(
    String name,
    String label, {
    required int fallback,
    required int min,
    int? max,
  }) => StudioInteger._(name, label, fallback, min, max);

  /// The name shown beside the control.
  final String label;

  /// Why a value cannot be saved, or null when it fits.
  String? problem(Object? value);

  /// Uses the authored default when an older file names a retired choice
  /// or holds a number outside the current limits.
  @override
  SignalData<T> startIn(Signals signals) {
    final value = signals.overrides.valueOf(StudioSetting.knob, name);
    if (problem(value) == null) return super.startIn(signals);
    return ConstantSignalData<T>(fallback, debugLabel: name);
  }
}

/// A parameter whose saved value is an id, independent of order and wording.
final class StudioChoice extends StudioParameter<String> {
  StudioChoice._(super.name, super.label, super.fallback, this.choices)
    : super._(
        decode: (value) =>
            value is String && choices.containsKey(value) ? value : null,
      ) {
    if (choices.entries.any(
      (e) => e.key.trim().isEmpty || e.value.trim().isEmpty,
    )) {
      throw ArgumentError.value(choices, "choices");
    }
  }

  /// The label of each allowed id.
  final Map<String, String> choices;

  @override
  String? problem(Object? value) =>
      choices.containsKey(value) ? null : "Choose an available option.";
}

/// A whole number parameter.
final class StudioInteger extends StudioParameter<int> {
  StudioInteger._(super.name, super.label, super.fallback, this.min, this.max)
    : super._(
        decode: (value) =>
            value is int && value >= min && (max == null || value <= max)
            ? value
            : null,
      );

  /// Smallest permitted value.
  final int min;

  /// Largest permitted value, or null for no upper bound.
  final int? max;

  @override
  String? problem(Object? value) =>
      value is int && value >= min && (max == null || value <= max!)
      ? null
      : max == null
      ? "Enter a whole number of at least $min."
      : "Enter a whole number from $min to $max.";
}
