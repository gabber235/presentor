import "dart:io";
import "dart:math";
import "dart:typed_data";

import "package:crypto/crypto.dart";
import "package:presentor_studio/src/studio_store.dart";
import "package:presentor_timing/presentor_timing.dart";

/// The sha256 that names an audio file, and what Dart can measure of a WAV
/// file without any tool, as the launcher's studio does for a recorded
/// take.
extension StudioAudioFile on File {
  /// The sha256 of its bytes, in lowercase hex: the id of its sound
  /// ([StudioSound.hash]), and the id Git LFS keeps it by.
  String get sha256Hex => sha256.convert(readAsBytesSync()).toString();

  /// The sound of this WAV file, measured in Dart: its [sha256Hex], its
  /// length, and where it is louder than [StudioSounding.threshold], in
  /// whole milliseconds as the studio file keeps them, called [name].
  ///
  /// Reads integer PCM of 8, 16, 24 or 32 bits and 32 bit float. Throws a
  /// [FormatException] for anything else, and for bytes that are no WAV.
  StudioSound measuredWav({required String name}) {
    final bytes = readAsBytesSync();
    final wav = _Wav.parse(bytes);
    final sounding = wav.sounding();
    return StudioSound(
      hash: sha256.convert(bytes).toString(),
      name: name,
      format: "wav",
      length: wav.length,
      start: sounding?.start ?? Duration.zero,
      end: sounding?.end,
    );
  }
}

/// Where a sound counts as sounding.
abstract final class StudioSounding {
  /// The level below which audio counts as silent: -50 dB of full scale,
  /// as the command line's measure through ffmpeg.
  static final threshold = pow(10, -50 / 20).toDouble();
}

/// Writes the studio's audio into a talk's folder and places it.
extension StudioClipAdding on StudioStore {
  /// Places [clip], in place of a clip of its id, with its sound, and
  /// copies [source], the audio of that sound, into [folder], the talk's
  /// own folder, as [StudioSound.file] (`audio/<sha256>.<format>`) when no
  /// file is there yet: the same audio is one file. Audio copied for a
  /// clip that could not be written is removed again.
  ///
  /// Throws what [putClips] throws, such as a [StudioFileException] when
  /// the studio file is gone, since a write never makes one.
  void addClip(
    StudioClip clip, {
    required File source,
    required String folder,
  }) {
    final target = File("$folder/${clip.sound.file}");
    final copied = !target.existsSync();
    if (copied) {
      target.parent.createSync(recursive: true);
      source.copySync(target.path);
    }
    try {
      putClips([clip], sounds: [clip.sound]);
    } on Object {
      if (copied && target.existsSync()) target.deleteSync();
      rethrow;
    }
  }
}

/// A mono or interleaved 16 bit PCM WAV file of [samples] at [rate].
Uint8List wavOf(List<int> samples, {required int rate, int channels = 1}) {
  final data = ByteData(samples.length * 2);
  for (final (index, sample) in samples.indexed) {
    data.setInt16(index * 2, sample.clamp(-32768, 32767), Endian.little);
  }
  final header = ByteData(44)
    ..setUint32(0, 0x46464952, Endian.little)
    ..setUint32(4, 36 + data.lengthInBytes, Endian.little)
    ..setUint32(8, 0x45564157, Endian.little)
    ..setUint32(12, 0x20746d66, Endian.little)
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, 1, Endian.little)
    ..setUint16(22, channels, Endian.little)
    ..setUint32(24, rate, Endian.little)
    ..setUint32(28, rate * channels * 2, Endian.little)
    ..setUint16(32, channels * 2, Endian.little)
    ..setUint16(34, 16, Endian.little)
    ..setUint32(36, 0x61746164, Endian.little)
    ..setUint32(40, data.lengthInBytes, Endian.little);
  return Uint8List.fromList([
    ...header.buffer.asUint8List(),
    ...data.buffer.asUint8List(),
  ]);
}

class _Wav {
  _Wav(this.data, this.rate, this.channels, this.bits, {required this.float});

  factory _Wav.parse(Uint8List bytes) {
    final view = ByteData.sublistView(bytes);
    String tag(int at) => String.fromCharCodes(bytes.sublist(at, at + 4));
    if (bytes.length < 12 || tag(0) != "RIFF" || tag(8) != "WAVE") {
      throw const FormatException("The file is no WAV: no RIFF WAVE header");
    }
    int? format;
    int? channels;
    int? rate;
    int? bits;
    var at = 12;
    while (at + 8 <= bytes.length) {
      final name = tag(at);
      final size = view.getUint32(at + 4, Endian.little);
      final body = at + 8;
      if (name == "fmt " && body + 16 <= bytes.length) {
        format = view.getUint16(body, Endian.little);
        channels = view.getUint16(body + 2, Endian.little);
        rate = view.getUint32(body + 4, Endian.little);
        bits = view.getUint16(body + 14, Endian.little);
        if (format == 0xFFFE && size >= 26 && body + 26 <= bytes.length) {
          format = view.getUint16(body + 24, Endian.little);
        }
      }
      if (name == "data") {
        if (format == null || channels == null || rate == null) break;
        final end = min(body + size, bytes.length);
        final float = format == 3;
        if ((format != 1 && !float) ||
            (float && bits != 32) ||
            !const {8, 16, 24, 32}.contains(bits) ||
            channels < 1 ||
            rate < 1) {
          throw FormatException(
            "The WAV holds format $format with $bits bits, not integer PCM "
            "or 32 bit float",
          );
        }
        return _Wav(
          ByteData.sublistView(bytes, body, end),
          rate,
          channels,
          bits!,
          float: float,
        );
      }
      at = body + size + size % 2;
    }
    throw const FormatException("The WAV has no fmt and data chunks");
  }

  final ByteData data;
  final int rate;
  final int channels;
  final int bits;
  final bool float;

  int get _frameBytes => channels * bits ~/ 8;

  int get frames => data.lengthInBytes ~/ _frameBytes;

  Duration get length => (frames * 1000 / rate).round().ms;

  double _level(int frame) {
    var peak = 0.0;
    for (var channel = 0; channel < channels; channel++) {
      final at = frame * _frameBytes + channel * bits ~/ 8;
      final value = switch (bits) {
        _ when float => data.getFloat32(at, Endian.little),
        8 => (data.getUint8(at) - 128) / 128,
        16 => data.getInt16(at, Endian.little) / 32768,
        24 =>
          ((data.getUint8(at) |
                  data.getUint8(at + 1) << 8 |
                  data.getInt8(at + 2) << 16)) /
              8388608,
        _ => data.getInt32(at, Endian.little) / 2147483648,
      };
      peak = max(peak, value.abs());
    }
    return peak;
  }

  ({Duration start, Duration end})? sounding() {
    final threshold = StudioSounding.threshold;
    int? first;
    var last = -1;
    for (var frame = 0; frame < frames; frame++) {
      if (_level(frame) <= threshold) continue;
      first ??= frame;
      last = frame;
    }
    if (first == null) return null;
    final start = (first * 1000 ~/ rate).ms;
    final end = min((last + 1) * 1000 / rate, length.inMilliseconds).ceil().ms;
    return (start: start, end: end);
  }
}
