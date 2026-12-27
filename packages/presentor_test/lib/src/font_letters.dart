import "dart:typed_data";

/// The letters a font file has a shape for, read from the table in which it
/// maps letters to shapes (`cmap`).
class FontLetters {
  FontLetters._(this._ranges);

  /// Reads which letters [font] has: a TrueType or OpenType file, or the
  /// first font of a collection. Returns `null` for a file it cannot read,
  /// so nothing is said about a font that is not understood.
  static FontLetters? of(ByteData font) {
    try {
      final table = font.cmap;
      if (table == null) return null;
      final ranges = <(int, int)>[];
      final count = font.getUint16(table + 2);
      for (var index = 0; index < count; index++) {
        final record = table + 4 + index * 8;
        final platform = font.getUint16(record);
        final encoding = font.getUint16(record + 2);
        final unicode =
            (platform == 0 && encoding != 5) ||
            (platform == 3 && (encoding == 1 || encoding == 10));
        if (!unicode) continue;
        ranges.addAll(font.mapped(table + font.getUint32(record + 4)));
      }
      if (ranges.isEmpty) return null;
      ranges.sort((a, b) => a.$1.compareTo(b.$1));
      final merged = <(int, int)>[];
      for (final (first, last) in ranges) {
        if (merged.isNotEmpty && first <= merged.last.$2 + 1) {
          if (last > merged.last.$2) merged.last = (merged.last.$1, last);
          continue;
        }
        merged.add((first, last));
      }
      return FontLetters._(merged);
    } on RangeError {
      return null;
    }
  }

  /// The runs of letters the font has, each from its first to its last, in
  /// order and apart.
  final List<(int, int)> _ranges;

  /// Whether the font has a shape for the letter [rune].
  bool has(int rune) {
    var low = 0;
    var high = _ranges.length - 1;
    while (low <= high) {
      final middle = (low + high) ~/ 2;
      final (first, last) = _ranges[middle];
      if (rune < first) {
        high = middle - 1;
      } else if (rune > last) {
        low = middle + 1;
      } else {
        return true;
      }
    }
    return false;
  }
}

extension on ByteData {
  static const _collection = 0x74746366;
  static const _cmap = 0x636D6170;

  /// Where the table that maps letters to shapes starts, or `null` when
  /// this font has none.
  int? get cmap {
    final font = getUint32(0) == _collection ? getUint32(12) : 0;
    final tables = getUint16(font + 4);
    for (var index = 0; index < tables; index++) {
      final record = font + 12 + index * 16;
      if (getUint32(record) == _cmap) return getUint32(record + 8);
    }
    return null;
  }

  /// The runs of letters that the map at [at] gives a shape, in any of the
  /// forms fonts write it in. A letter that maps to shape 0 has none: that
  /// is the empty box.
  Iterable<(int, int)> mapped(int at) sync* {
    switch (getUint16(at)) {
      case 0:
        yield* _runs([
          for (var letter = 0; letter < 256; letter++)
            if (getUint8(at + 6 + letter) != 0) letter,
        ]);
      case 4:
        final segments = getUint16(at + 6) ~/ 2;
        final ends = at + 14;
        final starts = ends + segments * 2 + 2;
        final deltas = starts + segments * 2;
        final offsets = deltas + segments * 2;
        for (var segment = 0; segment < segments; segment++) {
          final first = getUint16(starts + segment * 2);
          final last = getUint16(ends + segment * 2);
          final delta = getUint16(deltas + segment * 2);
          final offset = getUint16(offsets + segment * 2);
          int shapeOf(int letter) {
            if (offset == 0) return (letter + delta) & 0xFFFF;
            final shape = getUint16(
              offsets + segment * 2 + offset + (letter - first) * 2,
            );
            return shape == 0 ? 0 : (shape + delta) & 0xFFFF;
          }

          yield* _runs([
            for (
              var letter = first;
              letter <= last && letter < 0xFFFF;
              letter++
            )
              if (shapeOf(letter) != 0) letter,
          ]);
        }
      case 6:
        final first = getUint16(at + 6);
        yield* _runs([
          for (var entry = 0; entry < getUint16(at + 8); entry++)
            if (getUint16(at + 10 + entry * 2) != 0) first + entry,
        ]);
      case 12 || 13:
        final many = getUint16(at) == 13;
        for (var group = 0; group < getUint32(at + 12); group++) {
          final record = at + 16 + group * 12;
          final first = getUint32(record);
          final last = getUint32(record + 4);
          final shape = getUint32(record + 8);
          if (many && shape == 0) continue;
          final from = !many && shape == 0 ? first + 1 : first;
          if (from <= last) yield (from, last);
        }
    }
  }

  /// [letters], which are in order, as runs of letters that follow each
  /// other.
  Iterable<(int, int)> _runs(List<int> letters) sync* {
    if (letters.isEmpty) return;
    var first = letters.first;
    var last = first;
    for (final letter in letters.skip(1)) {
      if (letter != last + 1) {
        yield (first, last);
        first = letter;
      }
      last = letter;
    }
    yield (first, last);
  }
}
