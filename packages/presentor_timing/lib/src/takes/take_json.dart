/// Reads fields of a take's JSON, saying which one is wrong.
extension type const TakeJson(Map<String, Object?> json) {
  /// The JSON object [value], which [what] names.
  ///
  /// Throws a [FormatException] for anything else.
  factory TakeJson.of(Object? value, String what) => switch (value) {
    final Map<Object?, Object?> map
        when map.keys.every((key) => key is String) =>
      TakeJson(map.cast()),
    _ => throw FormatException("$what is not an object"),
  };

  /// The value of [name].
  ///
  /// Throws a [FormatException] when it is missing or of another type.
  T read<T extends Object>(String name) => switch (json[name]) {
    final T value => value,
    null => throw FormatException('"$name" is missing'),
    _ => throw FormatException('"$name" is not a ${_nameOf<T>()}'),
  };

  /// The value of [name], or null without one.
  ///
  /// Throws a [FormatException] when it is of another type.
  T? maybe<T extends Object>(String name) =>
      json[name] == null ? null : read<T>(name);

  /// The object under [name].
  TakeJson object(String name) => TakeJson.of(json[name], '"$name"');

  /// The strings under [name].
  List<String> strings(String name) => [
    for (final value in read<List<Object?>>(name))
      if (value is String)
        value
      else
        throw FormatException('"$name" holds something that is no text'),
  ];

  /// The time in whole microseconds under [name], never negative.
  Duration time(String name) {
    final value = read<int>(name);
    if (value < 0) throw FormatException('"$name" is negative');
    return Duration(microseconds: value);
  }

  /// The one of [values] that [name] names.
  T choice<T extends Enum>(String name, List<T> values) {
    final text = read<String>(name);
    for (final value in values) {
      if (value.name == text) return value;
    }
    throw FormatException('"$name" cannot be "$text"');
  }

  static String _nameOf<T>() => switch (T) {
    const (int) => "whole number",
    const (String) => "text",
    const (bool) => "yes or no",
    _ => "$T",
  };
}
