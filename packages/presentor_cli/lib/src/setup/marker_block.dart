/// The line that opens the part of a file Presentor writes.
const blockBegin = "<!-- presentor:begin -->";

/// The line that closes the part of a file Presentor writes.
const blockEnd = "<!-- presentor:end -->";

/// [body] between [blockBegin] and [blockEnd], as it stands in a file.
String markedBlock(String body) => "$blockBegin\n${body.trim()}\n$blockEnd";

/// [existing] with its marked block replaced by one holding [body], or with
/// such a block added at the end when it has none. Everything outside the
/// markers stays as it was.
///
/// Throws a [FormatException] when the markers are broken (one without the
/// other, or the end before the begin), so a person's text is never lost.
String upsertMarkedBlock(String? existing, String body) {
  final block = markedBlock(body);
  if (existing == null || existing.trim().isEmpty) return "$block\n";
  final range = _blockRange(existing);
  if (range == null) return "${existing.trimRight()}\n\n$block\n";
  return existing.replaceRange(range.$1, range.$2, block);
}

/// The body of the marked block in [text], trimmed, or `null` without one.
/// Throws a [FormatException] when the markers are broken.
String? readMarkedBlock(String text) {
  final range = _blockRange(text);
  if (range == null) return null;
  return text
      .substring(range.$1 + blockBegin.length, range.$2 - blockEnd.length)
      .trim();
}

(int, int)? _blockRange(String text) {
  final begin = text.indexOf(blockBegin);
  final end = text.indexOf(blockEnd);
  if (begin < 0 && end < 0) return null;
  if (begin < 0 || end < 0 || end < begin) {
    throw const FormatException(
      "The Presentor block is broken: keep one $blockBegin line and one "
      "$blockEnd line after it.",
    );
  }
  if (text.indexOf(blockBegin, begin + 1) >= 0) {
    throw const FormatException(
      "Two Presentor blocks: keep one $blockBegin ... $blockEnd.",
    );
  }
  return (begin, end + blockEnd.length);
}
