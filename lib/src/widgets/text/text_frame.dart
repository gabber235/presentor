import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A text laid out once: where each of its letters stands.
///
/// A [LetterText] draws every letter at its place in the frame, whatever an
/// effect does to it, so letters never jump while a text is typed or
/// animated. A letter is a grapheme: what a reader sees as one character.
class TextFrame {
  TextFrame._({
    required this.text,
    required this.letters,
    required this.boxes,
    required this.lines,
    required this.words,
    required this.wordTexts,
    required this.size,
    required this.fontSize,
    required this.baselines,
    required this.start,
  });

  /// Lays [text] out in [style], at most [maxWidth] wide, wrapping between
  /// words as a [Text] does. A frame is as wide as its widest line, and at
  /// least [minWidth]; [textAlign] places the lines within that width.
  factory TextFrame.layout(
    String text, {
    required TextStyle style,
    TextAlign textAlign = TextAlign.start,
    double minWidth = 0,
    double maxWidth = double.infinity,
    TextScaler textScaler = TextScaler.noScaling,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textAlign: textAlign,
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
    )..layout(minWidth: math.min(minWidth, maxWidth), maxWidth: maxWidth);
    final metrics = painter.computeLineMetrics();
    final (above, below) = _glyphRoom(style, textScaler);
    final down = Offset(0, above);

    final letters = text.characters.toList();
    final boxes = <Rect>[];
    final lines = <int>[];
    final words = <int>[];
    final wordTexts = <String>[];
    var offset = 0;
    var word = -1;
    var inWord = false;
    for (final letter in letters) {
      final selection = TextSelection(
        baseOffset: offset,
        extentOffset: offset + letter.length,
      );
      final found = painter.getBoxesForSelection(selection);
      final box = found.isEmpty ? Rect.zero : found.first.toRect();
      boxes.add(found.isEmpty ? box : box.shift(down));
      lines.add(_lineOf(box, metrics));

      final space = letter.trim().isEmpty;
      if (!space && !inWord) {
        word++;
        wordTexts.add("");
      }
      inWord = !space;
      words.add(space ? -1 : word);
      if (!space) wordTexts[word] += letter;
      offset += letter.length;
    }

    final fontSize = textScaler.scale(style.fontSize ?? 14);
    final size = Size(
      painter.width,
      (letters.isEmpty ? painter.preferredLineHeight : painter.height) +
          above +
          below,
    );
    final frame = TextFrame._(
      text: text,
      letters: letters,
      boxes: boxes,
      lines: lines,
      words: words,
      wordTexts: wordTexts,
      size: size,
      fontSize: fontSize,
      baselines: [for (final line in metrics) line.baseline + above],
      start:
          painter.getOffsetForCaret(const TextPosition(offset: 0), Rect.zero) +
          down,
    );
    painter.dispose();
    return frame;
  }

  /// How much higher than the first line and lower than the last line the
  /// glyphs of [style]'s font reach.
  ///
  /// A line height ([TextStyle.height]) shorter than the font's own cuts
  /// the room the font gives its glyphs, so descenders and accents are
  /// drawn past the line, as in a plain text. A frame keeps that room, so
  /// every glyph is drawn inside its box. It is the font's room, the same
  /// whatever the text, so the box never changes height while a text is
  /// typed.
  static (double, double) _glyphRoom(TextStyle style, TextScaler textScaler) {
    LineMetrics lineOf(TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(text: " ", style: style),
        textDirection: TextDirection.ltr,
        textScaler: textScaler,
      )..layout();
      final line = painter.computeLineMetrics().first;
      painter.dispose();
      return line;
    }

    final line = lineOf(style);
    final font = lineOf(style.copyWith(height: kTextHeightNone));
    return (
      math.max(0.0, font.ascent - line.ascent),
      math.max(0.0, font.descent - line.descent),
    );
  }

  static int _lineOf(Rect box, List<LineMetrics> metrics) {
    for (final line in metrics) {
      final top = line.baseline - line.ascent;
      if (box.center.dy >= top && box.center.dy <= top + line.height) {
        return line.lineNumber;
      }
    }
    return 0;
  }

  /// The text that was laid out.
  final String text;

  /// The letters of [text], in order.
  final List<String> letters;

  /// Where each letter stands, `Rect.zero` for one that takes no room,
  /// such as a line break.
  final List<Rect> boxes;

  /// The line each letter is on.
  final List<int> lines;

  /// The word each letter is in, `-1` for white space.
  final List<int> words;

  /// The text of each word.
  final List<String> wordTexts;

  /// The baseline of each line, from the top of the frame.
  final List<double> baselines;

  /// Where a caret stands before the first letter, at the top of the line:
  /// in an empty text, where the alignment puts an empty line (its middle
  /// when centred).
  final Offset start;

  /// How much room the text takes; one line high when it is empty.
  final Size size;

  /// The size of an em, which looks measure their lengths in.
  final double fontSize;

  /// How many letters the text has.
  int get length => letters.length;
}

/// One letter of a text as an effect sees it: where it stands in its text
/// and in the range the effect runs over.
class Letter {
  /// Creates the view of letter [index], which is letter [rangeIndex] of [range].
  Letter({
    required this.index,
    required this.rangeIndex,
    required this.range,
    required this.tokens,
  });

  /// Which letter of the text it is.
  final int index;

  /// Which letter of [range] it is.
  final int rangeIndex;

  /// The letters the effect runs over.
  final RangeLetters range;

  /// The design tokens of the slide, for colours that follow its theme.
  final SlideTheme tokens;

  /// The layout of the text the letter is in.
  TextFrame get frame => range.frame;

  /// The character of the letter.
  String get char => frame.letters[index];

  /// Where the letter stands in the text.
  Rect get box => frame.boxes[index];

  /// The line the letter is on.
  int get line => frame.lines[index];

  /// The word it is in, `-1` for white space.
  int get word => frame.words[index];

  /// Whether the letter is white space.
  bool get isSpace => word < 0;

  /// How far along [range] it is: 0 for the first letter, 1 for the last.
  double get along => range.length <= 1 ? 0.5 : rangeIndex / (range.length - 1);

  /// Which word of [range] it is in, from 0 for the first word to 1 for the
  /// last; white space counts with the word before it.
  double get wordAlong => range.wordAlong(rangeIndex);

  /// How far its centre is from the centre of the range, in em, to the
  /// right positive.
  double get fromCentre =>
      (box.center.dx - range.box.center.dx) / frame.fontSize;
}

/// The letters of a [TextFrame] that an effect runs over, in order, with
/// what effects measure on them all together.
class RangeLetters {
  /// Creates the letters [indices] of [frame].
  RangeLetters(this.frame, this.indices);

  /// The layout of the text the letters are in.
  final TextFrame frame;

  /// Which letters of the text they are.
  final List<int> indices;

  /// How many letters the range has.
  int get length => indices.length;

  /// The room every letter takes together.
  late final Rect box = () {
    var all = Rect.zero;
    for (final letter in indices) {
      final box = frame.boxes[letter];
      if (box.isEmpty) continue;
      all = all.isEmpty ? box : all.expandToInclude(box);
    }
    return all;
  }();

  late final List<int> _wordOf = () {
    final words = <int>[];
    var word = 0;
    int? last;
    for (final letter in indices) {
      final current = frame.words[letter];
      if (current >= 0) {
        if (last != null && current != last) word++;
        last = current;
      }
      words.add(word);
    }
    return words;
  }();

  /// How many words the letters span.
  int get wordCount => _wordOf.isEmpty ? 0 : _wordOf.last + 1;

  /// Which word the letter at [rangeIndex] is in, from 0 to 1.
  double wordAlong(int rangeIndex) =>
      wordCount <= 1 ? 0.5 : _wordOf[rangeIndex] / (wordCount - 1);
}
