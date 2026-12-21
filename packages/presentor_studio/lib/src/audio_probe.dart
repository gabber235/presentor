import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_studio/src/studio_sound_files.dart";
import "package:presentor_timing/presentor_timing.dart";

/// The shared measurement used by Studio and the command line.
extension AudioProbe on File {
  /// Names the original file by its hash and measures its audible bounds.
  /// Short WAV files use the same local meter as recorded takes. Other
  /// files stream through ffmpeg once, using the decoded sample clock so
  /// container padding does not shift a cut. No source audio is rewritten.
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
    return StudioSound(
      hash: sha256Hex,
      name: name,
      format: format.isEmpty ? "audio" : format,
      length: length,
      start: audible ? from : Duration.zero,
      end: audible ? to : null,
    );
  }
}
