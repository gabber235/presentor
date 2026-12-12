import "dart:math" as math;

import "package:flutter/animation.dart";
import "package:presentor/src/widgets/text/letter_effect.dart";
import "package:presentor/src/widgets/text/text_frame.dart";

/// Which letters of a text an effect runs over, found anew in every frame
/// the text is laid out in.
///
/// ```dart
/// LetterRange.all
/// LetterRange.word(-1)            // the last word
/// LetterRange.match("wikipedia")  // the first place it is written
/// LetterRange.letters(0, 3)       // the first three letters
/// LetterRange.line(1)             // the second line
/// ```
class LetterRange {
  /// Creates a range that picks its letters with [select].
  const LetterRange(this.select);

  /// The letters of word [index], from the end when it is negative (`-1`
  /// is the last word). No letters when the text has no such word.
  factory LetterRange.word(int index) => LetterRange.words(index, index);

  /// The words [first] to [last] and the spaces between them, from the end
  /// when negative.
  factory LetterRange.words(int first, int last) => LetterRange((frame) {
    final count = frame.wordTexts.length;
    final from = first < 0 ? count + first : first;
    final to = last < 0 ? count + last : last;
    final start = frame.words.indexOf(from);
    final end = frame.words.lastIndexOf(to);
    if (start < 0 || end < start) return const [];
    return [for (var index = start; index <= end; index++) index];
  });

  /// The letters where [pattern] is written for the [occurrence]th time,
  /// counting from 0. No letters when it is not there.
  factory LetterRange.match(String pattern, {int occurrence = 0}) =>
      LetterRange((frame) {
        final letters = frame.letters;
        var found = -1;
        for (var start = 0; start < letters.length; start++) {
          final text = StringBuffer();
          var end = start;
          while (end < letters.length && text.length < pattern.length) {
            text.write(letters[end]);
            end++;
          }
          if (text.toString() != pattern) continue;
          found++;
          if (found == occurrence) {
            return [for (var index = start; index < end; index++) index];
          }
        }
        return const [];
      });

  /// Letters [from] up to but not including [to].
  factory LetterRange.letters(int from, int to) => LetterRange(
    (frame) => [
      for (
        var index = math.max(0, from);
        index < math.min(to, frame.length);
        index++
      )
        index,
    ],
  );

  /// The letters on line [index].
  factory LetterRange.line(int index) => LetterRange(
    (frame) => [
      for (var letter = 0; letter < frame.length; letter++)
        if (frame.lines[letter] == index) letter,
    ],
  );

  /// The letters that pass [test], such as the digits of a number.
  factory LetterRange.where(bool Function(String letter) test) => LetterRange(
    (frame) => [
      for (var letter = 0; letter < frame.length; letter++)
        if (test(frame.letters[letter])) letter,
    ],
  );

  /// The letters any of [ranges] picks, each once, in reading order
  /// whatever order the ranges come in, so an effect timed along the range
  /// reads them as the text does.
  factory LetterRange.union(List<LetterRange> ranges) => LetterRange(
    (frame) =>
        ({for (final range in ranges) ...range.select(frame)}.toList()..sort()),
  );

  /// The letters of a frame this range picks, in order.
  final List<int> Function(TextFrame frame) select;

  /// Every letter.
  static const all = LetterRange(_all);

  /// The digits.
  static final digits = LetterRange.where(
    (letter) => int.tryParse(letter) != null,
  );

  static List<int> _all(TextFrame frame) =>
      List.generate(frame.length, (index) => index);
}

/// The order the letters of a range take their turn in, as a rank from 0
/// (first) to 1 (last) for each letter.
class LetterOrder {
  /// Creates an order that ranks each letter with [rank].
  const LetterOrder(this.rank);

  /// A random order that is the same for every [seed], so a replay and a
  /// jump show the same letters first.
  factory LetterOrder.random(int seed) =>
      LetterOrder((letter) => _hash(seed, letter.rangeIndex));

  /// The letters from the [side] they come from (any length): the letter
  /// nearest that side takes the first turn and the one furthest from it
  /// the last. Letters that stand as near (all of them, when they come
  /// from below a line) take their turns in reading order.
  ///
  /// Sliding in from the left, the leftmost letter starts first; from the
  /// right, the last letter does; from below, they rise one by one from
  /// the first letter.
  factory LetterOrder.from(Offset side) => LetterOrder((letter) {
    final range = letter.range;
    if (range.length <= 1) return 0;
    double near(int index) {
      final centre = range.frame.boxes[index].center;
      return centre.dx * side.dx + centre.dy * side.dy;
    }

    final mine = near(letter.index);
    var before = 0;
    for (final (rangeIndex, index) in range.indices.indexed) {
      final other = near(index);
      if (other > mine || (other == mine && rangeIndex < letter.rangeIndex)) {
        before++;
      }
    }
    return before / (range.length - 1);
  });

  /// Gives each letter its turn, from 0 for the first to 1 for the last.
  final double Function(Letter letter) rank;

  /// From the first letter to the last.
  static const leftToRight = LetterOrder(_leftToRight);

  /// From the last letter to the first.
  static const rightToLeft = LetterOrder(_rightToLeft);

  /// From the middle outwards.
  static const fromCentre = LetterOrder(_fromCentre);

  /// From the edges inwards.
  static const toCentre = LetterOrder(_toCentre);

  /// Word by word: the letters of one word all at once.
  static const byWord = LetterOrder(_byWord);

  /// Line by line: the letters of one line all at once.
  static const byLine = LetterOrder(_byLine);

  /// Every letter at once.
  static const together = LetterOrder(_together);

  static double _leftToRight(Letter letter) => letter.along;
  static double _rightToLeft(Letter letter) => 1 - letter.along;
  static double _together(Letter letter) => 0;
  static double _byWord(Letter letter) => letter.wordAlong;

  static double _byLine(Letter letter) {
    final lines = [
      for (final index in letter.range.indices) letter.frame.lines[index],
    ];
    final first = lines.reduce(math.min);
    final last = lines.reduce(math.max);
    return first == last ? 0 : (letter.line - first) / (last - first);
  }

  static double _fromCentre(Letter letter) {
    final half = letter.range.box.width / 2;
    if (half <= 0) return 0;
    return ((letter.box.center.dx - letter.range.box.center.dx).abs() / half)
        .clamp(0.0, 1.0);
  }

  static double _toCentre(Letter letter) => 1 - _fromCentre(letter);
}

/// A number from 0 to 1 that only depends on [seed] and [index].
double _hash(int seed, int index) {
  var value = (seed * 0x9E3779B1 + index * 0x85EBCA77) & 0xFFFFFFFF;
  value ^= value >> 15;
  value = (value * 0x2C1B3C6D) & 0xFFFFFFFF;
  value ^= value >> 12;
  value = (value * 0x297A2D39) & 0xFFFFFFFF;
  value ^= value >> 15;
  return value / 0xFFFFFFFF;
}

/// A number from 0 to 1 for a letter and a step, the same on every run:
/// what effects that pick something at random use instead of a [math.Random].
double letterNoise(int index, int step, [int seed = 0]) =>
    _hash(seed * 7919 + step, index);

/// How a run shares its time between the letters of its range: where each
/// letter is in its own run, from 0 to 1, when the whole run is at a
/// progress from 0 to 1.
///
/// Every [LetterEffect] names the timing it runs best with, and a
/// [LetterRun] can give it another one.
sealed class LetterTiming {
  const LetterTiming();

  /// Where [letter] is in its own run when the whole run is at [progress].
  double timeOf(Letter letter, double progress);
}

/// Letters that take their turn one after another: each starts at its turn
/// in [order], and the starts are spread over [spread] of the run.
///
/// With a spread of 0 every letter runs the whole time, at once; with 0.8
/// the first letter starts at once and the last after 80 percent of the
/// run, and each takes the remaining 20 percent. A spread of 1 makes each
/// letter jump from start to end at its turn, as typing does.
class Stagger extends LetterTiming {
  /// Creates a stagger in [order] spread over [spread] of the run.
  const Stagger({this.order = LetterOrder.leftToRight, this.spread = 0.6})
    : assert(spread >= 0 && spread <= 1, "A spread is between 0 and 1");

  /// Every letter at once, the whole run long.
  static const together = Stagger(order: LetterOrder.together, spread: 0);

  /// The order the letters start in.
  final LetterOrder order;

  /// How much of the run the starts are spread over, from 0 to 1.
  final double spread;

  @override
  double timeOf(Letter letter, double progress) {
    final start = order.rank(letter) * spread;
    final window = 1 - spread;
    if (window <= 0) return progress > start || progress >= 1 ? 1 : 0;
    return ((progress - start) / window).clamp(0.0, 1.0);
  }
}

/// Letters that all start at once and come to rest one after another: each
/// letter's run ends at its turn in [order], and the ends are spread over
/// [spread] of the run.
///
/// With a spread of 0.8 the first letter's run ends after 20 percent of the
/// whole run and the last letter's at its end. Text that scrambles at once
/// and settles letter by letter runs this way.
class Settle extends LetterTiming {
  /// Creates a settle in [order] spread over [spread] of the run.
  const Settle({this.order = LetterOrder.leftToRight, this.spread = 0.8})
    : assert(spread >= 0 && spread <= 1, "A spread is between 0 and 1");

  /// The order the letters come to rest in.
  final LetterOrder order;

  /// How much of the run the ends are spread over, from 0 to 1.
  final double spread;

  @override
  double timeOf(Letter letter, double progress) {
    final end = 1 - spread + order.rank(letter) * spread;
    if (end <= 0) return progress > 0 ? 1 : 0;
    return (progress / end).clamp(0.0, 1.0);
  }
}

/// A front that crosses the range from left to right as the run goes,
/// following [curve]: each letter's time is how far the front has crossed
/// it, over its own width and [soft] em more. Over several lines it
/// crosses them in reading order, one line after the other.
///
/// With no softness the letters hand over without a gap or an overlap, so a
/// mark that each letter draws as far as its time says grows as one fill.
/// A soft front blends over a few letters, as a colour change that washes
/// over a word does. The run itself passes at constant speed; the curve is
/// where the sweep eases.
class Sweep extends LetterTiming {
  /// Creates a sweep that eases with [curve] and blends over [soft] em.
  const Sweep({this.curve = LetterEffect.calm, this.soft = 0});

  /// The easing of the front as it crosses the range.
  final Curve curve;

  /// How many em the front blends over; 0 hands over sharply.
  final double soft;

  @override
  double timeOf(Letter letter, double progress) {
    final box = letter.box;
    final room = soft * letter.frame.fontSize;
    if (box.isEmpty) return progress >= 1 ? 1 : 0;
    // The front crosses the range's lines one after another, in reading
    // order, as if they stood side by side: how far it has come is
    // measured along that one long line.
    final frame = letter.frame;
    final spans = <int, (double, double)>{};
    for (final index in letter.range.indices) {
      final glyph = frame.boxes[index];
      if (glyph.isEmpty) continue;
      spans.update(
        frame.lines[index],
        (span) =>
            (math.min(span.$1, glyph.left), math.max(span.$2, glyph.right)),
        ifAbsent: () => (glyph.left, glyph.right),
      );
    }
    final lines = spans.keys.toList()..sort();
    var before = 0.0;
    var length = 0.0;
    for (final line in lines) {
      final (left, right) = spans[line]!;
      if (line < letter.line) before += right - left;
      length += right - left;
    }
    final along = before + box.left - spans[letter.line]!.$1;
    final front = curve.transform(progress.clamp(0.0, 1.0)) * (length + room);
    final width = box.width + room;
    if (width <= 0) return front >= along ? 1 : 0;
    return ((front - along) / width).clamp(0.0, 1.0);
  }
}
