import "package:presentor/src/core/signal.dart";

/// Turns a value into what JSON can hold and back.
class SavedCodec<T> {
  /// Creates a codec that writes values in the shape numbered [version].
  ///
  /// Raise [version] when the shape changes. [decode] is given the version
  /// that was saved, which is [version] or an older one, and throws when it
  /// cannot make a value of it. A newer version never reaches it.
  const SavedCodec({
    required this.encode,
    required this.decode,
    this.version = 1,
  }) : assert(version > 0, "Versions count from 1");

  /// The number of the shape [encode] writes.
  final int version;

  /// Makes something JSON can hold of a value.
  final Object? Function(T value) encode;

  /// Makes a value of what [encode] gave in the given version.
  final T Function(Object? json, int version) decode;

  Object? _encode(Object? value) => encode(value as T);

  T _decode(Object? json, int version) => decode(json, version);
}

/// A signal whose value is saved, and the name it is saved under.
class SavedSignal<T> {
  /// Saves [signal] under [key], which has to stay the same between releases
  /// of the talk.
  ///
  /// Without a [codec] the value has to be a bool, a number, a string or
  /// null.
  const SavedSignal(this.key, this.signal, {this.codec});

  /// What the value is called among those of its deck.
  final String key;

  /// The signal that holds the value.
  final Signal<T> signal;

  /// How the value is written, or null for a plain value.
  final SavedCodec<T>? codec;

  /// The entry for the value [signals] hold, without the bindings on it.
  Map<String, Object?> save(Signals signals) {
    final value = signals.signalData(signal).value;
    return _entry(value);
  }

  /// Captures the displayed value, including any binding active during a
  /// recorded performance. Recovery uses [save] for the underlying value.
  Map<String, Object?> capture(Signals signals) => _entry(signals.read(signal));

  Map<String, Object?> _entry(T value) {
    return {
      "version": codec?.version ?? 1,
      "value": codec == null ? _plain(value) : codec!._encode(value),
    };
  }

  /// The data for the saved [entry]. Throws when it does not fit.
  SignalData<T> load(Object? entry) {
    if (entry case {
      "version": final int version,
      "value": final Object? json,
    }) {
      final codec = this.codec;
      final newest = codec?.version ?? 1;
      if (version < 1 || version > newest) {
        throw FormatException(
          "has version $version, and this talk knows up to $newest",
        );
      }
      if (codec != null) return signal.dataOf(codec._decode(json, version));
      if (json is T) return signal.dataOf(json);
      throw FormatException("holds a ${json.runtimeType} instead of a $T");
    }
    throw const FormatException("has no version and value");
  }

  Object? _plain(T value) {
    if (value is bool? || value is num? || value is String?) return value;
    throw UnsupportedError("A $T needs a codec to be saved");
  }
}
