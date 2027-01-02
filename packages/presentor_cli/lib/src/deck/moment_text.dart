/// A moment such as `250ms`, `1.5s` or `2` (seconds).
///
/// Throws a [FormatException] for anything else.
Duration parseMoment(String text) {
  final match = RegExp(r"^([0-9.]+)(ms|s)?$").firstMatch(text.trim());
  final number = match == null ? null : num.tryParse(match[1]!);
  if (number == null) {
    throw FormatException('"$text" is not a moment like 250ms or 1.5s');
  }
  final ms = match![2] == "ms" ? number : number * 1000;
  return Duration(microseconds: (ms * 1000).round());
}
