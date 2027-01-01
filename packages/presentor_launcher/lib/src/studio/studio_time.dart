import "package:presentor/presentor.dart";

/// A shared clock for the timeline, placement menu and source fields.
String studioTime(Duration value) {
  final time = value.abs();
  String pad(int n, int digits) => n.toString().padLeft(digits, "0");
  final minutes = pad(time.inMinutes, 2);
  final seconds = pad(time.inSeconds % 60, 2);
  final ms = pad(time.inMilliseconds % 1000, 3);
  return "${value.isNegative ? "-" : ""}$minutes:$seconds.$ms";
}

/// The time typed as [text] in a field of Studio, a [StudioValue.duration] or a
/// [StudioValue.offset]: the displayed clock, seconds or milliseconds.
///
/// Throws a [FormatException] with a time to try when it is none. The field
/// shows the text itself.
Duration studioTimeInput(
  String text, [
  StudioValue kind = StudioValue.duration,
]) {
  final time = text.contains(":") ? _clockInput(text) : text;
  try {
    return kind.parse(time) as Duration;
  } on FormatException {
    throw FormatException(
      kind == StudioValue.offset ? "Try 1.5s or -0.2s." : "Try 1.5s or 250ms.",
    );
  }
}

/// [studioTimeInput], where a bare number means seconds.
Duration studioSecondsInput(String raw) {
  final text = raw.trim();
  final isBare = RegExp(r"^\d+(?:\.\d+)?$").hasMatch(text);
  return studioTimeInput(isBare ? "${text}s" : text);
}

/// How the fields of Studio write a length.
extension StudioSeconds on Duration {
  /// This length in seconds with [digits] decimals, such as `1.50 s`.
  String secondsText(int digits) =>
      "${(inMilliseconds / 1000).toStringAsFixed(digits)} s";
}

String _clockInput(String text) {
  final match = RegExp(
    r"^([+-]?)([0-9]+):([0-5]?[0-9](?:\.[0-9]{1,3})?)$",
  ).firstMatch(text);
  if (match == null) {
    throw const FormatException("Try 01:30.500 or 90.5s.");
  }
  final minutes = int.tryParse(match[2]!);
  if (minutes == null || minutes > 153722867279) {
    throw const FormatException("Enter a shorter time.");
  }
  final time = minutes.minutes + double.parse(match[3]!).seconds;
  return "${match[1] == "-" ? "-" : ""}${time.inMilliseconds}ms";
}

/// How Studio writes a moment something was made.
extension StudioStamp on DateTime {
  /// This moment on the clock of this computer, such as `2026-03-04 15:06`.
  String get stamp {
    final at = toLocal();
    String two(int number) => "$number".padLeft(2, "0");
    return "${at.year}-${two(at.month)}-${two(at.day)} "
        "${two(at.hour)}:${two(at.minute)}";
  }
}

/// How the browser writes the length of a sound.
extension BrowserLength on Duration {
  /// This length to compare down a list, in seconds under a minute: `0.2s`,
  /// `1.5s`, `1:05`.
  String get listLabel {
    if (this >= 1.minutes) return browserLabel;
    if (this < 100.ms) return "0.1s";
    return "${(inMilliseconds / 1000).toStringAsFixed(1)}s";
  }

  /// This length in the shortest unit that reads: `200ms`, `1.5s`, `1:05`.
  String get browserLabel {
    if (this < 1.seconds) return "${inMilliseconds}ms";
    if (this < 1.minutes) {
      final tenths = (inMilliseconds / 100).round();
      return tenths % 10 == 0 ? "${tenths ~/ 10}s" : "${tenths / 10}s";
    }
    final seconds = inSeconds % 60;
    return "$inMinutes:${seconds.toString().padLeft(2, "0")}";
  }
}

final _audioFormat = RegExp(
  r"\s*\.(wav|mp3|flac|ogg|aiff?|m4a|aac)$",
  caseSensitive: false,
);

/// The name to show for a sound called [name]: without the format of its
/// file, with spaces for underscores and a capital first letter.
String audioTitle(String name) {
  final bare = name.replaceFirst(_audioFormat, "");
  if (bare.trim().isEmpty) return name;
  final words = bare.replaceAll(RegExp("[_ ]+"), " ").trim();
  if (words.isEmpty) return name;
  return words.replaceFirstMapped(RegExp("^[a-z]"), (m) => m[0]!.toUpperCase());
}

/// A speed as the studio writes it, such as "1.40×".
String speedText(double speed) => "${speed.toStringAsFixed(2)}×";
