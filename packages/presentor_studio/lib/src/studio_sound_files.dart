import "dart:io";
import "dart:math";
import "dart:typed_data";

import "package:crypto/crypto.dart";
import "package:presentor_timing/host.dart";
import "package:presentor_timing/presentor_timing.dart";

class _FileDigest implements Sink<Digest> {
  late final Digest value;
  @override
  void add(Digest data) => value = data;
  @override
  void close() {}
}

/// The sha256 that names an audio file, and what Dart can measure of a WAV
/// file without any tool, as the launcher's studio does for a recorded
/// take.
extension StudioAudioFile on File {
  /// The sha256 of its bytes, in lowercase hex: the id of its sound
  /// ([StudioSound.hash]), and the id Git LFS keeps it by.
  String get sha256Hex {
    final result = _FileDigest();
    final sink = sha256.startChunkedConversion(result);
    final file = openSync();
    try {
      final bytes = Uint8List(256 * 1024);
      while (true) {
        final count = file.readIntoSync(bytes);
        if (count == 0) break;
        sink.addSlice(bytes, 0, count, false);
      }
      sink.close();
      return result.value.toString();
    } finally {
      file.closeSync();
    }
  }

  /// The sound of this WAV file, measured in Dart: its [sha256Hex], its
  /// length, where it sounds, in whole milliseconds as the studio file
  /// keeps them, and how loud it is there, called [name]. It sounds from
  /// its first frame louder than -50 dB of full scale to its last; silence
  /// of less than 10 ms before or after counts as sound, the rule ffmpeg's
  /// `silencedetect` gives the command line for audio of other formats.
  ///
  /// Its loudness is short term loudness (ITU-R BS.1770, K weighted, in
  /// LUFS) over the part where it sounds, once its silent edges are
  /// trimmed: the loudest 3 s of it, or the whole of a shorter sound, so a
  /// short hit is measured over itself and silence never makes a sound
  /// measure quieter.
  ///
  /// It hits ([StudioSound.hit]) at the first moment within 1 dB of its
  /// loudest, over windows of 10 ms weighted the same way: where the ear
  /// places it, however long it swells before or rings after.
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
      loudness: sounding == null ? null : wav.loudness(sounding),
      peak: sounding == null ? null : wav.peak(sounding),
      hit: sounding == null ? null : wav.hit(sounding),
    );
  }
}

/// The WAV files of pitch shifts and stretches: a sound shifted by some
/// cents or made longer or shorter, rendered once in Dart so the studio and
/// the film play the same samples at their own speed.
extension StudioPitchFile on File {
  /// Its samples, from -1 to 1, by channel, and its sample rate.
  ///
  /// Throws a [FormatException] for a file that is no WAV this reads.
  ({int rate, List<Float64List> channels}) wavSamples() {
    final wav = _Wav.parse(readAsBytesSync());
    return (
      rate: wav.rate,
      channels: [
        for (var channel = 0; channel < wav.channels; channel++)
          Float64List.fromList([
            for (var frame = 0; frame < wav.frames; frame++)
              wav._sample(frame, channel),
          ]),
      ],
    );
  }

  /// Writes it shifted by [cents] ([pitchShifted]) and played [stretch]
  /// times as fast at its own pitch ([timeStretched]) to [target], as 32 bit
  /// float WAV of its rate and channels, through a file beside [target] that
  /// takes its place once whole, so no reader finds half of it.
  ///
  /// Throws a [FormatException] for a file that is no WAV this reads.
  void pitchedTo(File target, int cents, {double stretch = 1}) {
    final (:rate, :channels) = wavSamples();
    final speed = pow(2, cents / 1200).toDouble();
    final shifted = timeStretched(
      cents == 0
          ? channels
          : [for (final samples in channels) pitchShifted(samples, speed)],
      stretch,
      rate: rate,
    );
    target.replaceWithBytes(_floatWav(shifted, rate));
  }
}

/// The audio of a placed clip, made ready to play.
extension StudioReadyAudio on AudioFolders {
  /// The path of the audio [placed] plays ([AudioFolders.pathOf]), with its
  /// pitch shift and stretch rendered there first when they are not yet. A
  /// source that is no WAV Dart reads, such as an MP3 or a compressed WAV, is
  /// decoded with ffmpeg for it.
  ///
  /// Throws a [FormatException] for a source that is no audio this reads,
  /// and a [FileSystemException] for one that is not there.
  String readyPathOf(PlacedClip placed) {
    final path = pathOf(placed);
    if (!placed.rendered || File(path).existsSync()) return path;
    void render(File wav) =>
        wav.pitchedTo(File(path), placed.cents, stretch: placed.stretch);
    final source = File(sourceOf(placed));
    if (placed.sound.format != "wav") {
      source._decodedBeside(path, render);
      return path;
    }
    try {
      render(source);
    } on FormatException {
      source._decodedBeside(path, render, format: "wav");
    }
    return path;
  }
}

extension on File {
  /// Gives [use] its audio as a WAV that Dart reads, which ffmpeg writes
  /// beside [path] for as long as that takes. It is read as [format], or as
  /// what ffmpeg takes it for without one.
  ///
  /// Throws a [FormatException] when ffmpeg cannot decode it or is not there.
  void _decodedBeside(
    String path,
    void Function(File wav) use, {
    String? format,
  }) {
    final decoded = File(path).partBeside();
    try {
      final result = Process.runSync("ffmpeg", [
        ...["-nostdin", "-loglevel", "error", "-y"],
        ...["-protocol_whitelist", "file,pipe"],
        if (format != null) ...["-f", format],
        ...["-i", this.path, "-map", "0:a:0"],
        ...["-c:a", "pcm_s16le", "-f", "wav", decoded.path],
      ]);
      if (result.exitCode != 0) {
        throw FormatException("Cannot decode ${this.path}: ${result.stderr}");
      }
      use(decoded);
    } on ProcessException catch (error) {
      throw FormatException(
        "Cannot run ${error.executable}. Install ffmpeg to change how "
        "${this.path} plays.",
      );
    } finally {
      if (decoded.existsSync()) decoded.deleteSync();
    }
  }
}

/// [channels] played [speed] times as fast at their own pitch, as many
/// samples as they have over [speed], rounded: overlapping pieces of about
/// 40 ms are laid closer together or further apart, each moved by a few
/// milliseconds to where its wave goes on best from the piece before it.
/// The channels move together, so a stereo sound keeps its sides.
List<Float64List> timeStretched(
  List<Float64List> channels,
  double speed, {
  required int rate,
}) {
  if (speed == 1 || channels.isEmpty || channels.first.isEmpty) return channels;
  final length = channels.first.length;
  final total = max(1, (length / speed).round());
  final half = max(8, (rate * 0.02).round());
  final reach = half ~/ 2;
  double mono(int at) {
    if (at < 0 || at >= length) return 0;
    var sum = 0.0;
    for (final samples in channels) {
      sum += samples[at];
    }
    return sum;
  }

  int bestNear(int wanted, int follows) {
    var best = wanted;
    var most = double.negativeInfinity;
    for (var shift = -reach; shift <= reach; shift += 2) {
      final from = wanted + shift;
      if (from < 0 || from + half > length) continue;
      var match = 0.0;
      var power = 1e-9;
      for (var index = 0; index < half; index += 4) {
        final sample = mono(from + index);
        match += sample * mono(follows + index);
        power += sample * sample;
      }
      final score = match / sqrt(power);
      if (score <= most) continue;
      most = score;
      best = from;
    }
    return best;
  }

  final stretched = [for (final _ in channels) Float64List(total)];
  var piece = 0;
  for (var start = 0; start < total; start += half) {
    final before = piece + half;
    if (start > 0) piece = bestNear((start * speed).round(), before);
    for (var index = 0; index < half && start + index < total; index++) {
      final rise = start == 0
          ? 1.0
          : 0.5 - 0.5 * cos(pi * (index + 0.5) / half);
      for (final (channel, samples) in channels.indexed) {
        double at(int index) =>
            index >= 0 && index < length ? samples[index] : 0;
        stretched[channel][start + index] =
            at(piece + index) * rise +
            (rise == 1 ? 0 : at(before + index) * (1 - rise));
      }
    }
  }
  return stretched;
}

/// [samples] played [speed] times as fast, by linear interpolation: as
/// many samples as [samples] over [speed], rounded, starting on its first
/// sample. A sample is never further from the one before than [speed]
/// times the largest step of [samples], so a shift adds no click; past its
/// last sample it holds that sample.
Float64List pitchShifted(List<double> samples, double speed) {
  final length = (samples.length / speed).round();
  final shifted = Float64List(length);
  final last = samples.length - 1;
  for (var index = 0; index < length; index++) {
    final at = index * speed;
    final before = at.floor();
    if (before >= last) {
      shifted[index] = samples[last];
      continue;
    }
    final past = at - before;
    shifted[index] = samples[before] * (1 - past) + samples[before + 1] * past;
  }
  return shifted;
}

/// The bytes of a 32 bit float WAV of [channels] at [rate].
Uint8List _floatWav(List<Float64List> channels, int rate) {
  final frames = channels.isEmpty ? 0 : channels.first.length;
  final count = channels.length;
  final data = frames * count * 4;
  final bytes = ByteData(44 + data);
  void tag(int at, String text) {
    for (var index = 0; index < 4; index++) {
      bytes.setUint8(at + index, text.codeUnitAt(index));
    }
  }

  tag(0, "RIFF");
  bytes.setUint32(4, 36 + data, Endian.little);
  tag(8, "WAVE");
  tag(12, "fmt ");
  bytes
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, 3, Endian.little)
    ..setUint16(22, count, Endian.little)
    ..setUint32(24, rate, Endian.little)
    ..setUint32(28, rate * count * 4, Endian.little)
    ..setUint16(32, count * 4, Endian.little)
    ..setUint16(34, 32, Endian.little);
  tag(36, "data");
  bytes.setUint32(40, data, Endian.little);
  var at = 44;
  for (var frame = 0; frame < frames; frame++) {
    for (final samples in channels) {
      bytes.setFloat32(at, samples[frame], Endian.little);
      at += 4;
    }
  }
  return bytes.buffer.asUint8List();
}

/// The window of short term loudness: 3 s.
final _shortTerm = 3.seconds;

/// The window a sound's hit is found over: 10 ms.
final _hitWindow = 10.ms;

/// How much of the power of the loudest window a hit has: within 1 dB.
final _hitShare = pow(10, -1 / 10).toDouble();

/// The K weighting of ITU-R BS.1770 at a sample rate: a high shelf that
/// models the head, then a high pass, as two biquad filters.
class _KWeighting {
  factory _KWeighting(int rate) {
    final shelf = tan(pi * 1681.974450955533 / rate);
    const shelfQ = 0.7071752369554196;
    final vh = pow(10, 3.999843853973347 / 20).toDouble();
    final vb = pow(vh, 0.4996667741545416).toDouble();
    final a0 = 1 + shelf / shelfQ + shelf * shelf;
    final pass = tan(pi * 38.13547087602444 / rate);
    const passQ = 0.5003270373238773;
    final p0 = 1 + pass / passQ + pass * pass;
    return _KWeighting._(
      _Biquad(
        (vh + vb * shelf / shelfQ + shelf * shelf) / a0,
        2 * (shelf * shelf - vh) / a0,
        (vh - vb * shelf / shelfQ + shelf * shelf) / a0,
        2 * (shelf * shelf - 1) / a0,
        (1 - shelf / shelfQ + shelf * shelf) / a0,
      ),
      _Biquad(
        1,
        -2,
        1,
        2 * (pass * pass - 1) / p0,
        (1 - pass / passQ + pass * pass) / p0,
      ),
    );
  }

  _KWeighting._(this._shelf, this._pass);

  final _Biquad _shelf;
  final _Biquad _pass;

  double call(double sample) => _pass(_shelf(sample));
}

/// A biquad filter in direct form I.
class _Biquad {
  _Biquad(this.b0, this.b1, this.b2, this.a1, this.a2);

  final double b0;
  final double b1;
  final double b2;
  final double a1;
  final double a2;
  double _x1 = 0;
  double _x2 = 0;
  double _y1 = 0;
  double _y2 = 0;

  double call(double x) {
    final y = b0 * x + b1 * _x1 + b2 * _x2 - a1 * _y1 - a2 * _y2;
    _x2 = _x1;
    _x1 = x;
    _y2 = _y1;
    _y1 = y;
    return y;
  }
}

/// The level below which audio counts as silent: -50 dB of full scale.
final _silence = pow(10, -50 / 20).toDouble();

/// The shortest stretch below [_silence] that counts as silence: 10 ms,
/// as ffmpeg's `silencedetect` measures audio that is no WAV.
final _shortestSilence = 10.ms;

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
      peak = max(peak, _sample(frame, channel).abs());
    }
    return peak;
  }

  double _sample(int frame, int channel) {
    final at = frame * _frameBytes + channel * bits ~/ 8;
    return switch (bits) {
      _ when float => data.getFloat32(at, Endian.little),
      8 => (data.getUint8(at) - 128) / 128,
      16 => data.getInt16(at, Endian.little) / 32768,
      24 =>
        (data.getUint8(at) |
                data.getUint8(at + 1) << 8 |
                data.getInt8(at + 2) << 16) /
            8388608,
      _ => data.getInt32(at, Endian.little) / 2147483648,
    };
  }

  /// The highest sample of [part], of any channel, in dB of full scale.
  double peak(({Duration start, Duration end}) part) {
    final first = (part.start.inMicroseconds * rate / 1000000).floor();
    final last = min(frames, (part.end.inMicroseconds * rate / 1000000).ceil());
    var highest = 0.0;
    for (var frame = first; frame < last; frame++) {
      highest = max(highest, _level(frame));
    }
    return 20 * log(max(highest, 1e-9)) / ln10;
  }

  /// The short term loudness of [part], in LUFS: the loudest window of
  /// [_shortTerm] in it, stepped by a tenth of that, or the whole of a
  /// shorter part; null for a part with no power. A mono file plays whole
  /// on both sides, in the studio and the film alike, so it is summed as
  /// those two channels (ITU-R BS.1770 dual mono), 3 dB over one.
  double? loudness(({Duration start, Duration end}) part) {
    final power = _power(part);
    if (power.isEmpty) return null;
    final window = min(power.length, rate * _shortTerm.inMilliseconds ~/ 1000);
    final step = max(1, window ~/ 10);
    var sum = 0.0;
    for (var index = 0; index < window; index++) {
      sum += power[index];
    }
    var loudest = sum;
    for (var from = step; from + window <= power.length; from += step) {
      for (var index = from - step; index < from; index++) {
        sum -= power[index];
      }
      for (var index = from + window - step; index < from + window; index++) {
        sum += power[index];
      }
      loudest = max(loudest, sum);
    }
    if (loudest <= 0) return null;
    final sides = channels == 1 ? 2 : 1;
    return -0.691 + 10 * log(sides * loudest / window) / ln10;
  }

  /// The K weighted power of each frame of [part], its channels summed.
  Float64List _power(({Duration start, Duration end}) part) {
    final first = (part.start.inMicroseconds * rate / 1000000).floor();
    final last = min(frames, (part.end.inMicroseconds * rate / 1000000).ceil());
    if (last <= first) return Float64List(0);
    final power = Float64List(last - first);
    for (var channel = 0; channel < channels; channel++) {
      final weigh = _KWeighting(rate);
      for (var frame = 0; frame < last; frame++) {
        final weighed = weigh(_sample(frame, channel));
        if (frame >= first) power[frame - first] += weighed * weighed;
      }
    }
    return power;
  }

  /// Where [part] hits, from the start of the file: the middle of the first
  /// window of [_hitWindow] with [_hitShare] of the power of the loudest,
  /// or null for a part with no power.
  Duration? hit(({Duration start, Duration end}) part) {
    final power = _power(part);
    if (power.isEmpty) return null;
    final window = min(
      power.length,
      max(1, rate * _hitWindow.inMicroseconds ~/ 1000000),
    );
    final sums = Float64List(power.length - window + 1);
    var sum = 0.0;
    for (var index = 0; index < power.length; index++) {
      sum += power[index];
      if (index >= window) sum -= power[index - window];
      if (index >= window - 1) sums[index - window + 1] = sum;
    }
    final loudest = sums.reduce(max);
    if (loudest <= 0) return null;
    final from = sums.indexWhere((sum) => sum >= loudest * _hitShare);
    final at = part.start + ((from + window / 2) * 1000 / rate).round().ms;
    return at > length ? length : at;
  }

  ({Duration start, Duration end})? sounding() {
    int? first;
    var last = -1;
    for (var frame = 0; frame < frames; frame++) {
      if (_level(frame) <= _silence) continue;
      first ??= frame;
      last = frame;
    }
    if (first == null) return null;
    final shortest = rate * _shortestSilence.inMicroseconds ~/ 1000000;
    final start = first < shortest ? Duration.zero : (first * 1000 ~/ rate).ms;
    final end = frames - 1 - last < shortest
        ? length
        : min((last + 1) * 1000 / rate, length.inMilliseconds).ceil().ms;
    return (start: start, end: end);
  }
}
