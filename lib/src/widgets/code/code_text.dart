import "dart:math";

import "package:diff_match_patch/diff_match_patch.dart";
import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";

/// The code a [SignaledCode] shows, possibly while it morphs from the
/// [previous] code into [code].
@immutable
class CodeText {
  /// [code] at rest, its line numbers keeping room for at least [reserve]
  /// lines: a typing on its way to longer code reserves the room its last
  /// line number takes from the start.
  const CodeText(this.code, {this.reserve = 0}) : previous = code, progress = 1;

  /// [progress] of the way from [previous] to [code], from 0 to 1.
  const CodeText.morphing(this.previous, this.code, this.progress)
    : reserve = 0;

  /// The code shown before the morph.
  final String previous;

  /// The code shown once the morph ends.
  final String code;

  /// How far the morph has come, from 0 to 1.
  final double progress;

  /// How many lines the line numbers keep room for at least.
  final int reserve;

  /// The largest line number the code reaches on its way, before and after
  /// a morph, or at the end of a typing: what the line numbers keep room
  /// for, so they never widen while lines arrive.
  int get lastLineNumber => [
    reserve,
    for (final text in [previous, code]) text.trimRight().split("\n").length,
  ].reduce(max);

  /// Whether the code is between [previous] and [code] right now.
  bool get isMorphing => progress < 1 && previous != code;

  /// The lines to show: the lines of [code] at rest, or while morphing, the
  /// lines both versions share, the lines of [previous] that leave and the
  /// lines of [code] that arrive, in reading order.
  ///
  /// Leaving lines fold away in the first half of the morph and arriving
  /// lines fold open in the second half, so the lines both versions share
  /// slide to their new place. With only leaving or only arriving lines,
  /// that takes the whole morph.
  List<CodeRow> rows(CodeLanguage language) {
    final after = language.highlight(code.trimRight());
    if (!isMorphing) {
      return [
        for (final (index, tokens) in after.indexed)
          (tokens: tokens, number: index + 1, presence: 1),
      ];
    }

    final before = language.highlight(previous.trimRight());
    final diffs = _lineDiff(
      previous.trimRight().split("\n"),
      code.trimRight().split("\n"),
    );
    final leaving = diffs.any((diff) => diff.operation == DIFF_DELETE);
    final arriving = diffs.any((diff) => diff.operation == DIFF_INSERT);
    final split = leaving && arriving ? 0.5 : (leaving ? 1.0 : 0.0);
    final leave = (1 - progress / max(split, 0.001)).clamp(0.0, 1.0);
    final arrive = ((progress - split) / max(1 - split, 0.001)).clamp(0.0, 1.0);

    final rows = <CodeRow>[];
    var old = 0;
    var current = 0;
    for (final diff in diffs) {
      for (var line = 0; line < diff.text.length; line++) {
        switch (diff.operation) {
          case DIFF_EQUAL:
            rows.add((
              tokens: after[current],
              number: current + 1,
              presence: 1,
            ));
            old++;
            current++;
          case DIFF_DELETE:
            rows.add((tokens: before[old], number: null, presence: leave));
            old++;
          case DIFF_INSERT:
            rows.add((
              tokens: after[current],
              number: current + 1,
              presence: arrive,
            ));
            current++;
        }
      }
    }
    return rows;
  }

  @override
  bool operator ==(Object other) =>
      other is CodeText &&
      other.previous == previous &&
      other.code == code &&
      other.progress == progress &&
      other.reserve == reserve;

  @override
  int get hashCode => Object.hash(previous, code, progress, reserve);

  @override
  String toString() => isMorphing ? "morphing to: $code" : code;
}

/// A line of code to show: its tokens, its line number in the current code
/// (`null` for a line that is leaving) and how much of it is shown, from 0
/// (folded away) to 1.
typedef CodeRow = ({List<CodeToken> tokens, int? number, double presence});

/// The difference between two lists of lines, with one character in each
/// diff for each line.
List<Diff> _lineDiff(List<String> before, List<String> after) {
  final ids = <String, int>{};
  String encode(List<String> lines) => String.fromCharCodes([
    for (final line in lines)
      _firstLineCode + ids.putIfAbsent(line, () => ids.length),
  ]);
  return diff(encode(before), encode(after), checklines: false);
}

/// Line codes start above the ASCII range and stay below the surrogates, so
/// every line is one UTF-16 code unit.
const _firstLineCode = 0x100;
