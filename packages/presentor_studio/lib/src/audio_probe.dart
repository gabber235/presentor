import "dart:io";

import "package:collection/collection.dart";
import "package:path/path.dart" as p;
import "package:presentor_studio/src/studio_sound_files.dart";
import "package:presentor_timing/presentor_timing.dart";

/// The shared measurement used by Studio and the command line.
extension AudioProbe on File {
  /// Names the original file by its hash and measures its audible bounds and
  /// how loud it is there and where it hits. Short WAV files use the same local meter as
  /// recorded takes. Other files stream through ffmpeg, using the decoded
  /// sample clock so container padding does not shift a cut, and are metered
  /// to the same rule: the loudest 3 s, or the whole of a shorter sound. No
  /// source audio is rewritten.
  StudioSound measured({required String name}) {
    final format = p.extension(path).replaceFirst(".", "").toLowerCase();
    final wav = format == "wav";
    if (wav && lengthSync() <= 32 * 1024 * 1024) {
      try {
        return measuredWav(name: name);
      } on FormatException {
        return _decoded(name, format);
      }
    }
    return _decoded(name, format);
  }

  StudioSound _decoded(String name, String format) {
    final ProcessResult result;
    try {
      result = Process.runSync("ffmpeg", [
        "-nostdin",
        "-hide_banner",
        "-nostats",
        "-progress",
        "pipe:1",
        "-protocol_whitelist",
        "file,pipe",
        if (format == "wav") ...["-f", "wav"],
        "-i",
        absolute.path,
        "-map",
        "0:a:0",
        "-af",
        "asetpts=N/SR/TB,silencedetect=noise=-50dB:d=0.01",
        "-f",
        "null",
        "-",
      ]);
    } on ProcessException catch (error) {
      throw FormatException(
        "Cannot run ${error.executable}. Install ffmpeg to import $format audio.",
      );
    }
    final micros = RegExp(
      r"out_time_us=(\d+)",
    ).allMatches(result.stdout as String).lastOrNull;
    final time = micros == null ? 0 : int.parse(micros[1]!);
    if (result.exitCode != 0 || time <= 0) {
      throw FormatException("Cannot decode audio from ${p.basename(path)}");
    }
    final length = (time / 1000).round().clamp(1, 0x7fffffff).ms;
    Iterable<Duration> edges(String field) sync* {
      final pattern = RegExp(
        "silence_$field: "
        r"(-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?)",
      );
      for (final match in pattern.allMatches(result.stderr as String)) {
        yield (double.parse(match[1]!) * 1000).round().ms;
      }
    }

    final starts = edges("start").toList();
    final ends = edges("end").toList();
    final first = starts.firstOrNull;
    final last = starts.lastOrNull;
    final from = first != null && first <= 1.ms && ends.isNotEmpty
        ? ends.first
        : Duration.zero;
    final to =
        last != null &&
            (ends.length < starts.length || ends.last >= length - 1.ms)
        ? last
        : length;
    final audible = from >= Duration.zero && from < to && to <= length;
    final heard = audible ? _metered(from, to) : null;
    return StudioSound(
      hash: sha256Hex,
      name: name,
      format: format.isEmpty ? "audio" : format,
      length: length,
      start: audible ? from : Duration.zero,
      end: audible ? to : null,
      loudness: heard?.loudness,
      peak: heard?.peak,
      hit: heard == null ? null : _hit(from, to),
    );
  }

  /// Where a sound of another format hits, by the rule of a WAV
  /// ([StudioAudioFile.measuredWav]).
  Duration? _hit(Duration from, Duration to) {
    final hit = _rendered(from, to, args: ["-ac", "1", "-ar", "16000"])?.hit;
    return hit == null ? null : from + hit;
  }

  static final _window = 3.seconds;

  ({double loudness, double peak})? _metered(Duration from, Duration to) {
    if (to - from <= _window) return _shortMetered(from, to);
    final result = Process.runSync("ffmpeg", [
      "-nostdin",
      "-hide_banner",
      "-nostats",
      "-protocol_whitelist",
      "file,pipe",
      "-i",
      absolute.path,
      "-map",
      "0:a:0",
      "-af",
      "asetpts=N/SR/TB,atrim=${_seconds(from)}:${_seconds(to)},"
          "asetpts=N/SR/TB,ebur128=peak=sample:dualmono=true",
      "-f",
      "null",
      "-",
    ]);
    final log = result.stderr as String;
    final loudest = [
      for (final match in RegExp(
        r"t:\s*(\d+(?:\.\d+)?)\s.*?\sS:\s*(-?\d+(?:\.\d+)?)",
      ).allMatches(log))
        if (double.parse(match[1]!) >= 3) double.parse(match[2]!),
    ].maxOrNull;
    final peak = RegExp(
      r"Peak:\s*(-?\d+(?:\.\d+)?) dBFS",
    ).allMatches(log).lastOrNull;
    if (result.exitCode != 0 || loudest == null || peak == null) return null;
    return (loudness: loudest, peak: double.parse(peak[1]!));
  }

  /// A sound shorter than the window of a loudness meter, metered whole.
  ({double loudness, double peak})? _shortMetered(Duration from, Duration to) {
    final sound = _rendered(from, to);
    final (loudness, peak) = (sound?.loudness, sound?.peak);
    if (loudness == null || peak == null) return null;
    return (loudness: loudness, peak: peak);
  }

  /// The part between [from] and [to], rendered to WAV with [args] and
  /// measured, or null when ffmpeg cannot render it.
  StudioSound? _rendered(
    Duration from,
    Duration to, {
    List<String> args = const [],
  }) {
    final folder = Directory.systemTemp.createTempSync("presentor_meter_");
    try {
      final wav = File(p.join(folder.path, "sound.wav"));
      final result = Process.runSync("ffmpeg", [
        "-nostdin",
        "-loglevel",
        "error",
        "-protocol_whitelist",
        "file,pipe",
        "-i",
        absolute.path,
        "-map",
        "0:a:0",
        "-af",
        "asetpts=N/SR/TB,atrim=${_seconds(from)}:${_seconds(to)}",
        ...args,
        "-c:a",
        "pcm_f32le",
        wav.path,
      ]);
      if (result.exitCode != 0) return null;
      return wav.measuredWav(name: "sound");
    } on FormatException {
      return null;
    } finally {
      folder.deleteSync(recursive: true);
    }
  }

  static double _seconds(Duration time) => time.inMicroseconds / 1000000;
}
