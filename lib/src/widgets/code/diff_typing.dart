import "dart:math";

import "package:collection/collection.dart";
import "package:diff_match_patch/diff_match_patch.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// Types [end] over [begin] one character at a time, changing only the
/// parts that differ, with the letters typed one at a time. A character is
/// what is read as one, such as a whole emoji.
Tween<String> diffTypingTween(String begin, String end) {
  final parts = _differenceOf(begin, end);
  final changes = parts.map((part) => part.length).sum;

  return ClosureTween(
    begin: begin,
    end: end,
    closure: (t) {
      var typed = (t * changes).floor();
      final shown = StringBuffer();
      for (final part in parts) {
        final here = min(typed, part.length);
        typed -= here;
        shown.write(part.after(here));
      }
      return shown.toString();
    },
  );
}

/// One run of a difference, in which the characters of [added] are typed
/// over those of [removed], or [kept] stays.
class _Part {
  const _Part({this.kept = "", this.removed = const [], this.added = const []});

  final String kept;
  final List<String> removed;
  final List<String> added;

  int get length => max(removed.length, added.length);

  String after(int typed) =>
      [kept, ...added.take(typed), ...removed.skip(typed)].join();
}

List<_Part> _differenceOf(String begin, String end) {
  final units = _Units([begin, end]);
  final comparer = DiffMatchPatch()..diffTimeout = 3.0;
  final differences = comparer.diff(units.encode(begin), units.encode(end));
  comparer.diffCleanupSemantic(differences);

  final parts = <_Part>[];
  var removed = <String>[];
  var added = <String>[];
  void close() {
    if (removed.isEmpty && added.isEmpty) return;
    parts.add(_Part(removed: removed, added: added));
    removed = [];
    added = [];
  }

  for (final Diff(:operation, :text) in differences) {
    final characters = units.decode(text);
    switch (operation) {
      case DIFF_DELETE:
        removed.addAll(characters);
      case DIFF_INSERT:
        added.addAll(characters);
      default:
        close();
        parts.add(_Part(kept: characters.join()));
    }
  }
  close();
  return parts;
}

/// Stores every character of some texts in one code unit, since the
/// comparison looks at code units and must not split a character in two.
class _Units {
  _Units(Iterable<String> texts) {
    final characters = {for (final text in texts) ...text.characters};
    final taken = {for (final it in characters) ...it.codeUnits};
    final free =
        Iterable.generate(0x10000, (index) => (index + 0xE000) & 0xFFFF)
            .where((unit) => unit & 0xF800 != 0xD800 && !taken.contains(unit))
            .iterator;
    for (final character in characters.where((it) => it.length > 1)) {
      if (!free.moveNext()) break;
      _unitOf[character] = String.fromCharCode(free.current);
    }
  }

  final _unitOf = <String, String>{};
  late final _characterOf = {
    for (final MapEntry(:key, :value) in _unitOf.entries) value: key,
  };

  String encode(String text) =>
      text.characters.map((it) => _unitOf[it] ?? it).join();

  List<String> decode(String units) => [
    for (var index = 0; index < units.length; index++)
      _characterOf[units[index]] ?? units[index],
  ];
}
