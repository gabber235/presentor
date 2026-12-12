import "dart:math";

import "package:collection/collection.dart";
import "package:diff_match_patch/diff_match_patch.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// Types [end] over [begin] one character at a time, changing only the
/// parts that differ, with the letters typed one at a time.
Tween<String> diffTypingTween(String begin, String end) {
  final dmp = DiffMatchPatch()..diffTimeout = 3.0;
  final diffs = dmp.diff(begin, end);
  dmp.diffCleanupSemantic(diffs);

  final mappers = _DiffMapper.from(diffs);

  final nrChanges = mappers.map((diff) => diff.length).sum;

  return ClosureTween(
    begin: begin,
    end: end,
    closure: (t) {
      var steps = (t * nrChanges).floor();
      return mappers.map((mapper) {
        final result = mapper.map(min(steps, mapper.length));
        steps -= min(steps, mapper.length);
        return result;
      }).join();
    },
  );
}

/// One run of a diff, shown after a number of typed characters.
sealed class _DiffMapper {
  const _DiffMapper();
  int get length;

  String map(int characters);

  static List<_DiffMapper> from(List<Diff> diffs) {
    var index = 0;
    final mappers = <_DiffMapper>[];
    while (index < diffs.length) {
      final current = diffs[index];
      final next = index + 1 < diffs.length ? diffs[index + 1] : null;

      switch (current.operation) {
        case DIFF_EQUAL:
          mappers.add(_StaticDiffMapper(current.text));
          index++;
        case DIFF_DELETE:
          if (next?.operation == DIFF_INSERT) {
            mappers.add(_ReplacementDiffMapper(current.text, next!.text));
            index += 2;
          } else {
            mappers.add(_SubtractiveDiffMapper(current.text));
            index++;
          }
        case DIFF_INSERT:
          if (next?.operation == DIFF_DELETE) {
            mappers.add(_ReplacementDiffMapper(next!.text, current.text));
            index += 2;
          } else {
            mappers.add(_AdditiveDiffMapper(current.text));
            index++;
          }
      }
    }
    return mappers;
  }
}

class _StaticDiffMapper extends _DiffMapper {
  const _StaticDiffMapper(this.text);
  final String text;

  @override
  int get length => 0;

  @override
  String map(int characters) => text;
}

class _AdditiveDiffMapper extends _DiffMapper {
  const _AdditiveDiffMapper(this.text);
  final String text;

  @override
  int get length => text.length;

  @override
  String map(int characters) {
    assert(
      characters >= 0 && characters <= text.length,
      "Invalid number of characters",
    );
    return text.substring(0, characters);
  }
}

class _SubtractiveDiffMapper extends _DiffMapper {
  const _SubtractiveDiffMapper(this.text);
  final String text;

  @override
  int get length => text.length;

  @override
  String map(int characters) {
    assert(
      characters >= 0 && characters <= text.length,
      "Invalid number of characters",
    );
    return text.substring(characters, text.length);
  }
}

class _ReplacementDiffMapper extends _DiffMapper {
  const _ReplacementDiffMapper(this.oldText, this.newText);
  final String oldText;
  final String newText;

  @override
  int get length => max(oldText.length, newText.length);

  @override
  String map(int characters) {
    assert(
      characters >= 0 && characters <= max(oldText.length, newText.length),
      "Invalid number of characters",
    );

    final buffer = StringBuffer()
      ..write(newText.substring(0, min(characters, newText.length)))
      ..write(oldText.substring(min(characters, oldText.length)));

    return buffer.toString();
  }
}
