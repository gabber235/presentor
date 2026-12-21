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

/// Accepts the displayed clock as well as Studio's seconds and milliseconds.
String studioTimeInput(String text) {
  if (!text.contains(":")) return text;
  final match = RegExp(
    r"^([+-]?)([0-9]+):([0-5]?[0-9](?:\.[0-9]{1,3})?)$",
  ).firstMatch(text);
  if (match == null) {
    throw const FormatException("Use mm:ss.sss, seconds or ms");
  }
  final minutes = int.tryParse(match[2]!);
  if (minutes == null || minutes > 153722867279) {
    throw const FormatException("Time is too large");
  }
  final time = minutes.minutes + double.parse(match[3]!).seconds;
  return "${match[1] == "-" ? "-" : ""}${time.inMilliseconds}ms";
}
