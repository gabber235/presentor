import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// Which letters a [Typing] keeps when it goes from one text to another.
enum TypingKeeps {
  /// The letters both texts start with, where both put them in the same
  /// place: retyping `192.168.1.42` as `192.168.1.99` keeps `192.168.1.`.
  letters,

  /// Every letter of the old text that stands where a letter of the new
  /// one stands, whatever it is: the old letter becomes the new one at
  /// once. For a text whose letters an effect hides while it changes (a
  /// scramble), so it goes from its old length to its new one without
  /// erasing what both cover.
  places,

  /// Every letter both texts share in the same order, as a diff keeps
  /// them: retyping `121.183.185.23` as `121.183.185.99` keeps all but the
  /// last octet, and retyping `0.0.0.0` as `255.255.255.255` keeps the
  /// dots. The separators (any letter that is neither a letter nor a
  /// digit) are kept first, so they anchor the rest; between them a letter
  /// is only kept in a row of at least two that both texts write, so
  /// `10110111` retyped as `183` is written anew rather than picked apart.
  ///
  /// Every change happens where it stands, written as [Typing.writes]
  /// says, and the letters around a change glide aside as it grows or
  /// shrinks. Kept letters never jump, the text never shows a gap, and its
  /// box is as wide as what it shows. The way between the two texts is
  /// laid out on one line.
  shared,
}

/// How a [Typing] writes the letters it changes. Only a typing that keeps
/// [TypingKeeps.shared] letters writes them other than by [retype].
enum TypingWrites {
  /// The old letters are erased, then the new ones typed. A typing that
  /// keeps [TypingKeeps.shared] letters does so in every change at once:
  /// its old letters are erased from its end, then its new ones typed from
  /// its start, and each letter takes room as far as it is typed.
  retype,

  /// Every changed letter written over in place, as a typist retypes a
  /// word: keeping [TypingKeeps.shared] letters, retyping `192.168.10.10`
  /// as `203.0.113.10` keeps the dots and the last `10`, and writes `203`
  /// over `192`.
  ///
  /// One front crosses the changes from left to right, the first change
  /// first. In each change the old letters turn into the new ones where
  /// they stand, one after another, each drawn by the text's
  /// [LetterTextProperties.overwrite] look while it turns (in the accent
  /// and a little lighter, the colour shimmering out behind the front).
  /// When a change writes more letters than it had, the extra ones are
  /// typed after it; when fewer, the old ones left over are erased at its
  /// end, fading as their room closes. The front draws them by the
  /// overwrite look too, so it reads as one. Each letter takes the room of
  /// the glyph it shows (see [LetterLook.glyphChange]), so in a font that
  /// is not monospaced the letters after a change glide aside as it grows
  /// or shrinks.
  overwrite,
}

/// What a [LetterText] shows: a [text], or, while it is typed over, the way
/// from [from] to [text].
///
/// It names the texts and how far along the way is, and nothing measured:
/// which letters the two texts share is up to the layout, so it is the same
/// value however wide the text is laid out.
@immutable
class Typing {
  /// [text], typed out.
  const Typing(this.text)
    : from = text,
      progress = 1,
      keeps = TypingKeeps.letters,
      writes = TypingWrites.retype,
      span = 1;

  const Typing._(
    this.from,
    this.text,
    this.progress,
    this.keeps,
    this.writes,
    this.span,
  );

  /// [progress] of the way from showing [from] to showing [text]: first the
  /// letters of [from] it does not keep are erased from the end, then the
  /// letters of [text] are typed, or the changes are written as [writes]
  /// says.
  ///
  /// Each letter takes [span] letters' time to type or erase, starting
  /// one letter's time after the one before it: at 1 a letter is done
  /// before the next one starts, and at 4 four letters are on their way at
  /// once, so the look of a letter being typed runs as a soft front.
  factory Typing.between(
    String from,
    String text,
    double progress, {
    TypingKeeps keeps = TypingKeeps.letters,
    TypingWrites writes = TypingWrites.retype,
    double span = 1,
  }) {
    assert(span >= 1, "A letter takes at least one letter's time");
    assert(
      writes == TypingWrites.retype || keeps == TypingKeeps.shared,
      "Only a typing that keeps shared letters writes over the others",
    );
    return progress >= 1
        ? Typing(text)
        : Typing._(from, text, math.max(0, progress), keeps, writes, span);
  }

  /// The text being typed away from.
  final String from;

  /// The text being typed.
  final String text;

  /// How far the typing has come, from 0 to 1.
  final double progress;

  /// Which letters stay while the text changes.
  final TypingKeeps keeps;

  /// How the changed letters are written.
  final TypingWrites writes;

  /// How many letters' time each letter takes to type or erase.
  final double span;

  @override
  bool operator ==(Object other) =>
      other is Typing &&
      other.from == from &&
      other.text == text &&
      other.progress == progress &&
      other.keeps == keeps &&
      other.writes == writes &&
      other.span == span;

  @override
  int get hashCode => Object.hash(from, text, progress, keeps, writes, span);

  @override
  String toString() => progress >= 1
      ? 'Typing("$text")'
      : 'Typing("$from" -> "$text" at ${progress.toStringAsFixed(3)}, '
            "keeps ${keeps.name}, writes ${writes.name}, span $span)";
}

/// One letter of the frame of a [TypedLetters]: how far it is typed, which
/// look of the text draws it, and how the typing changes where it stands.
@immutable
class TypedLetter {
  /// Creates a letter typed as far as [typed].
  const TypedLetter(
    this.typed, {
    this.leaving = false,
    this.written,
    this.look = LetterLook.rest,
  });

  /// A letter typed out, standing as the frame lays it out.
  static const whole = TypedLetter(1);

  /// How far the letter has been typed, from 0 (not there) to 1 (typed).
  final double typed;

  /// Whether the letter is being erased rather than typed, so it is drawn
  /// by the text's erase look.
  final bool leaving;

  /// How far the front of a [TypingWrites.overwrite] typing has crossed the
  /// letter, from 0 to 1, so it is drawn by the text's overwrite look; or
  /// `null` for a letter no front crosses.
  final double? written;

  /// What the typing changes in how the letter stands: the room it takes
  /// ([LetterLook.advance]) and, for a letter written over an old one, the
  /// glyph it shows on its way from the old glyph to its own. The box of
  /// the text keeps this room ([TypedLetters.rooms]), and effects draw on
  /// top of it.
  final LetterLook look;

  @override
  String toString() =>
      "TypedLetter($typed${leaving ? ", leaving" : ""}"
      "${written == null ? "" : ", written $written"}, $look)";
}

/// Which letters of a [Typing] are on screen, laid out: the frame the
/// letters stand in, how far each one has been typed, and how wide the
/// text's box is.
class TypedLetters {
  TypedLetters._(
    this.frame,
    this.letters, {
    required this.rooms,
    required this.width,
    this.shift = 0,
    this.erasing = false,
  });

  /// [letters] of [frame] that take no room of their own.
  TypedLetters._still(
    TextFrame frame,
    List<TypedLetter> letters, {
    required double width,
    double shift = 0,
    bool erasing = false,
  }) : this._(
         frame,
         letters,
         rooms: List.filled(frame.length, 0),
         width: width,
         shift: shift,
         erasing: erasing,
       );

  /// Works out [typing] on the frames of its two texts.
  ///
  /// While letters are erased the frame is the old text, while they are
  /// typed it is the new one, so a letter is always drawn where the text it
  /// belongs to puts it. A kept letter stands in the same place in both
  /// frames, so no letter jumps when the frame changes.
  factory TypedLetters.of(Typing typing, TextFrame from, TextFrame to) {
    if (typing.progress >= 1) {
      return TypedLetters._still(
        to,
        List.filled(to.length, TypedLetter.whole),
        width: to.size.width,
      );
    }
    var kept = 0;
    while (kept < from.length &&
        kept < to.length &&
        (typing.keeps == TypingKeeps.places ||
            from.letters[kept] == to.letters[kept]) &&
        from.boxes[kept] == to.boxes[kept]) {
      kept++;
    }
    final erased = from.length - kept;
    final added = to.length - kept;
    final span = typing.span;
    // Each letter takes span steps, one step after the one before it.
    final erasing = erased == 0 ? 0.0 : erased + span - 1;
    final adding = added == 0 ? 0.0 : added + span - 1;
    final steps = typing.progress * (erasing + adding);
    // The last letter is erased first, then the one before it.
    double erasedOf(int letter) => letter < kept
        ? 1
        : 1 - ((steps - (from.length - 1 - letter)) / span).clamp(0.0, 1.0);
    double typedOf(int letter) => letter < kept
        ? 1
        : ((steps - erasing - (letter - kept)) / span).clamp(0.0, 1.0);
    final width =
        from.size.width + (to.size.width - from.size.width) * typing.progress;
    if (steps < erasing) {
      return TypedLetters._still(
        from,
        [
          for (var letter = 0; letter < from.length; letter++)
            TypedLetter(erasedOf(letter), leaving: true),
        ],
        width: width,
        erasing: true,
      );
    }
    return TypedLetters._still(to, [
      for (var letter = 0; letter < to.length; letter++)
        TypedLetter(typedOf(letter)),
    ], width: width);
  }

  /// Lays [typing] out with [layout], which lays a text out at least
  /// `minWidth` wide, aligned by [textAlign].
  ///
  /// At rest the frame is the text as wide as it is. While it is typed
  /// over, both texts are laid out as wide as the wider of the two, so a
  /// letter stands in one place the whole way, and the box is as wide as
  /// the new text from the start: the text knows where it ends, so what
  /// stands beside it is already where it will be, and nothing moves while
  /// letters are typed. While the letters of a wider old text are erased,
  /// the box is wider, just enough to hold every letter still on screen,
  /// so it narrows letter by letter with the erasing, as text after a
  /// caret does, and never lets a letter run into a neighbour. The letters
  /// keep their place against the side the text is aligned to.
  ///
  /// A typing that keeps [TypingKeeps.shared] letters is laid out on one
  /// line by [line] (by [layout] when there is none), its box as wide as
  /// the letters take and at least [leastWidth], which [layout] already
  /// keeps for a text at rest. So is one that keeps
  /// letters written over ([TypingWrites.overwrite]) take the room of the
  /// glyph they show, measured by [widthOf] (by [line] when there is none).
  factory TypedLetters.layout(
    Typing typing,
    TextFrame Function(String text, double minWidth) layout, {
    TextAlign textAlign = TextAlign.start,
    TextFrame Function(String text)? line,
    double Function(String glyph)? widthOf,
    double leastWidth = 0,
  }) {
    if (typing.progress >= 1) {
      final frame = layout(typing.text, 0);
      return TypedLetters.of(typing, frame, frame);
    }
    if (typing.keeps == TypingKeeps.shared) {
      final lineOf = line ?? (text) => layout(text, 0);
      return TypedLetters._merged(
        typing,
        lineOf,
        widthOf: widthOf ?? (glyph) => lineOf(glyph).size.width,
        alignment: alignmentOf(textAlign),
        leastWidth: leastWidth,
      );
    }
    final fromWidth = layout(typing.from, 0).size.width;
    final toWidth = layout(typing.text, 0).size.width;
    final common = math.max(fromWidth, toWidth);
    final typed = TypedLetters.of(
      typing,
      layout(typing.from, common),
      layout(typing.text, common),
    );
    final alignment = alignmentOf(textAlign);
    final width = math.max(
      toWidth,
      typed._widthToHold(common: common, alignment: alignment),
    );
    return TypedLetters._still(
      typed.frame,
      typed.letters,
      width: width,
      shift: alignment * (width - common),
      erasing: typed.erasing,
    );
  }

  /// Works out a typing that keeps [TypingKeeps.shared] letters, written
  /// as [Typing.writes] says: the frame is both texts merged, laid out by
  /// [line], every kept letter typed and every change written where it
  /// stands. Its box is as wide as the letters take ([rooms]) and at least
  /// [leastWidth], the letters kept against the side [alignment] says
  /// within it.
  ///
  /// A typing that retypes ([TypingWrites.retype]) writes a change as its
  /// old letters and then its new ones: the old ones are erased from its
  /// end, then the new ones typed from its start, one step apart and
  /// [Typing.span] steps each, every change at the same pace and from the
  /// same moment. A letter takes room as far as it is typed.
  ///
  /// An overwrite ([TypingWrites.overwrite]) writes a change as the new
  /// letters that take the place of old ones, then the extra new letters
  /// or the old letters left over.
  /// One front crosses every changing letter from left to right, one step
  /// apart and [Typing.span] steps each: an old letter is written over, an
  /// extra one typed, a left over one erased, fading as its room closes.
  /// A letter written over shows the old glyph until the front reaches it
  /// ([overwriteTurn]), and takes the room of the glyph it shows, easing
  /// from the old one's to its own around that moment.
  factory TypedLetters._merged(
    Typing typing,
    TextFrame Function(String text) line, {
    required double Function(String glyph) widthOf,
    required double alignment,
    required double leastWidth,
  }) {
    final overwrites = typing.writes == TypingWrites.overwrite;
    final from = typing.from.characters.toList();
    final to = typing.text.characters.toList();
    final merged = <_MergedLetter>[];
    var turns = 0;
    var old = 0;
    var next = 0;
    for (final (keptOld, keptNew) in [
      ..._sharedLetters(from, to),
      (from.length, to.length),
    ]) {
      final erased = keptOld - old;
      final added = keptNew - next;
      if (overwrites) {
        for (var letter = 0; letter < math.max(erased, added); letter++) {
          final writes = letter < added;
          merged.add((
            letter: writes ? to[next + letter] : from[old + letter],
            over: writes && letter < erased ? from[old + letter] : null,
            leaving: !writes,
            turn: turns++,
          ));
        }
      } else {
        for (var letter = 0; letter < erased; letter++) {
          merged.add((
            letter: from[old + letter],
            over: null,
            leaving: true,
            turn: erased - 1 - letter,
          ));
        }
        for (var letter = 0; letter < added; letter++) {
          merged.add((
            letter: to[next + letter],
            over: null,
            leaving: false,
            turn: erased + letter,
          ));
        }
        turns = math.max(turns, erased + added);
      }
      if (keptOld < from.length) {
        merged.add((
          letter: to[keptNew],
          over: null,
          leaving: false,
          turn: null,
        ));
      }
      old = keptOld + 1;
      next = keptNew + 1;
    }
    final span = typing.span;
    final steps = typing.progress * (turns == 0 ? 0 : turns + span - 1);
    final frame = line([for (final entry in merged) entry.letter].join());
    final em = frame.fontSize;
    final letters = [
      for (final (index, (:letter, :over, :leaving, :turn)) in merged.indexed)
        if (turn == null)
          TypedLetter.whole
        else
          () {
            final progress = ((steps - turn) / span).clamp(0.0, 1.0);
            final written = overwrites ? progress : null;
            if (over != null) {
              return TypedLetter(
                1,
                written: written,
                look: _writtenOver(over, letter, progress),
              );
            }
            final shown = leaving ? 1 - progress : progress;
            return TypedLetter(
              shown,
              leaving: leaving,
              written: written,
              look: shown >= 1
                  ? LetterLook.rest
                  : LetterLook(
                      advance: -(1 - shown) * frame.boxes[index].width / em,
                      // An overwrite's front never lets a letter it erases
                      // stand over its neighbours as its room closes.
                      opacity: overwrites && leaving ? shown : 1,
                    ),
            );
          }(),
    ];
    final rooms = [
      for (final (index, letter) in letters.indexed)
        roomOf(frame, index, letter.look, widthOf),
    ];
    final shown = frame.size.width + rooms.fold(0.0, (sum, room) => sum + room);
    final width = math.max(shown, leastWidth);
    return TypedLetters._(
      frame,
      letters,
      rooms: rooms,
      width: width,
      shift: alignment * (width - shown),
    );
  }

  /// How a letter that writes [letter] over [old] stands when the front is
  /// [progress] into its turn: it shows the old glyph until [overwriteTurn]
  /// and its own after, and takes room from the old glyph's width to its
  /// own around that moment.
  static LetterLook _writtenOver(String old, String letter, double progress) {
    final change = LetterEffect.calm.transform(
      ((progress - overwriteTurn / 2) / overwriteTurn).clamp(0.0, 1.0),
    );
    if (progress < overwriteTurn) {
      return LetterLook(glyph: old, glyphFrom: letter, glyphChange: 1 - change);
    }
    if (change >= 1) return LetterLook.rest;
    return LetterLook(glyph: letter, glyphFrom: old, glyphChange: change);
  }

  /// How much more room, in pixels, letter [index] of [frame] takes on its
  /// line in [look] than the frame gives it (see [LetterLook.roomOf]),
  /// with [widthOf] measuring a glyph on its own. A letter without a box
  /// shows no glyph, so only what it claims counts.
  static double roomOf(
    TextFrame frame,
    int index,
    LetterLook look,
    double Function(String glyph) widthOf,
  ) => frame.boxes[index].isEmpty
      ? look.advance * frame.fontSize
      : look.roomOf(frame.letters[index], em: frame.fontSize, widthOf: widthOf);

  /// How far into its turn a letter written over ([TypedLetter.written])
  /// shows the new glyph instead of the old one: the front has reached it.
  static const overwriteTurn = 0.35;

  /// The letters of [from] and [to] a [TypingKeeps.shared] typing keeps,
  /// as pairs of their places in both, in order: the most separators, then
  /// the most other letters, of a sequence both texts share, without the
  /// other letters that do not stand in a row of two kept in both.
  static List<(int, int)> _sharedLetters(List<String> from, List<String> to) {
    // A separator outweighs every other letter a text can have.
    final separator = from.length + to.length + 1;
    int weightOf(String letter) => _wordLetter.hasMatch(letter) ? 1 : separator;
    final best = List.generate(
      from.length + 1,
      (_) => List.filled(to.length + 1, 0),
    );
    for (var a = from.length - 1; a >= 0; a--) {
      for (var b = to.length - 1; b >= 0; b--) {
        best[a][b] = math.max(
          math.max(best[a + 1][b], best[a][b + 1]),
          from[a] == to[b] ? weightOf(from[a]) + best[a + 1][b + 1] : 0,
        );
      }
    }
    final pairs = <(int, int)>[];
    var a = 0;
    var b = 0;
    while (a < from.length && b < to.length) {
      if (from[a] == to[b] &&
          best[a][b] == weightOf(from[a]) + best[a + 1][b + 1]) {
        pairs.add((a, b));
        a++;
        b++;
      } else if (best[a + 1][b] >= best[a][b + 1]) {
        a++;
      } else {
        b++;
      }
    }
    bool follows((int, int) pair, (int, int)? other) =>
        other != null &&
        _wordLetter.hasMatch(from[other.$1]) &&
        (pair.$1 - other.$1).abs() == 1 &&
        (pair.$2 - other.$2).abs() == 1 &&
        (pair.$1 - other.$1) == (pair.$2 - other.$2);
    return [
      for (final (index, pair) in pairs.indexed)
        if (!_wordLetter.hasMatch(from[pair.$1]) ||
            follows(pair, index > 0 ? pairs[index - 1] : null) ||
            follows(pair, index + 1 < pairs.length ? pairs[index + 1] : null))
          pair,
    ];
  }

  static final _wordLetter = RegExp(r"[\p{L}\p{N}]", unicode: true);

  /// The least width of a box that holds every letter on screen, however
  /// far it is typed (an effect may draw it whole), when the frame is
  /// [common] wide and the box keeps its letters against the side
  /// [alignment] says (see [alignmentOf]).
  ///
  /// A box of width `w` shows the frame from `alignment * (common - w)`
  /// to that plus `w`, so it holds a letter from `left` to `right` when
  /// both its edges stand in that span.
  double _widthToHold({required double common, required double alignment}) {
    var left = double.infinity;
    var right = double.negativeInfinity;
    for (var letter = 0; letter < frame.length; letter++) {
      final box = frame.boxes[letter];
      if (letters[letter].typed <= 0 || box.isEmpty) continue;
      left = math.min(left, box.left);
      right = math.max(right, box.right);
    }
    if (left > right) return 0;
    return math.max(
      alignment > 0 ? common - left / alignment : 0,
      alignment < 1 ? (right - alignment * common) / (1 - alignment) : 0,
    );
  }

  /// Where along a line [textAlign] puts the text: 0 at its start, 1 at
  /// its end.
  static double alignmentOf(TextAlign textAlign) => switch (textAlign) {
    TextAlign.center => 0.5,
    TextAlign.right || TextAlign.end => 1,
    TextAlign.left || TextAlign.start || TextAlign.justify => 0,
  };

  /// The layout of the text the letters stand in.
  final TextFrame frame;

  /// Each letter of [frame]: how far it is typed and how it stands.
  final List<TypedLetter> letters;

  /// How much more room, in pixels, each letter of [frame] takes on its
  /// line than the frame gives it, for how the typing changes it
  /// ([TypedLetter.look]): less for a letter a [TypingKeeps.shared] typing
  /// changes, which takes room as far as it is typed, and the width of the
  /// glyph it shows for a letter a [TypingWrites.overwrite] typing writes
  /// over.
  final List<double> rooms;

  /// How wide the text's box is now.
  final double width;

  /// How far right of the box's left edge the frame stands.
  final double shift;

  /// Whether letters of the old text are being erased: the frame is the
  /// old text, and its letters' typing runs down.
  final bool erasing;

  /// Where [letter] of [frame] stands in the box, before any effect: its
  /// box in the frame, moved by [shift] and by the room the letters before
  /// it on its line take or give up, as wide as the room it takes.
  Rect placeOf(int letter) {
    final box = frame.boxes[letter];
    final line = frame.lines[letter];
    var taken = 0.0;
    for (var before = 0; before < letter; before++) {
      if (frame.lines[before] == line) taken += rooms[before];
    }
    return Rect.fromLTWH(
      box.left + shift + taken,
      box.top,
      box.width + rooms[letter],
      box.height,
    );
  }

  /// Where a caret stands in the box: before the first letter whose
  /// typing has not begun, or after the last letter; in an empty text,
  /// where its alignment puts an empty line ([TextFrame.start]).
  Offset get caret {
    for (var letter = 0; letter < frame.length; letter++) {
      if (letters[letter].typed <= 0 && !frame.boxes[letter].isEmpty) {
        return placeOf(letter).topLeft;
      }
    }
    for (var letter = frame.length - 1; letter >= 0; letter--) {
      if (!frame.boxes[letter].isEmpty) return placeOf(letter).topRight;
    }
    return frame.start + Offset(shift, 0);
  }
}

/// A letter of the text a [TypingKeeps.shared] typing lays out, both texts
/// merged: the letter itself, the old letter it is written over, whether
/// it is erased, and its turn, `null` for a kept letter.
typedef _MergedLetter = ({
  String letter,
  String? over,
  bool leaving,
  int? turn,
});
