import "dart:math" show max;

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";

/// Plain text in the square test font, named so a deck's theme font does not
/// replace it and every letter stays as wide as the font is tall.
const _style = TextStyle(fontFamily: "FlutterTest", fontSize: 40);

/// The title of the slide themes: a bold font on a line shorter than the
/// font, so descenders and accents reach past the line.
const _title = TextStyle(
  fontFamily: "IBMPlexSans",
  fontSize: 76,
  height: 1.1,
  fontWeight: FontWeight.w700,
  fontVariations: [FontVariation("wght", 700)],
  color: Color(0xFF1B2B4B),
);

TextFrame _layout(String text, {TextAlign align = TextAlign.start}) =>
    TextFrame.layout(text, style: _style, textAlign: align, maxWidth: 600);

/// [typing] laid out as a [LetterText] lays it out.
TypedLetters _typed(Typing typing, {TextAlign align = TextAlign.start}) =>
    TypedLetters.layout(
      typing,
      (text, minWidth) => TextFrame.layout(
        text,
        style: _style,
        textAlign: align,
        minWidth: minWidth,
        maxWidth: 600,
      ),
      textAlign: align,
    );

extension on TypedLetters {
  /// How far each letter of the frame is typed.
  List<double> get typed => [for (final letter in letters) letter.typed];

  /// What [letter] of the frame shows now: the old letter it writes over
  /// until the front reaches it, then itself.
  String shownAt(int letter) =>
      letters[letter].look.glyph ?? frame.letters[letter];
}

final _tokens = SlideTheme.fallback(ThemeData.light());

/// Every letter of [text] as an effect running over the whole text sees it.
List<Letter> _lettersOf(String text) {
  final frame = _layout(text);
  final range = RangeLetters(frame, LetterRange.all.select(frame));
  return [
    for (var index = 0; index < frame.length; index++)
      Letter(index: index, rangeIndex: index, range: range, tokens: _tokens),
  ];
}

/// A slide that shows [show] and plays [generator] in its second stage.
class _Show extends Slide {
  const _Show(this.show, [this.generator]) : stages = null;

  /// A slide that shows [show] and plays the stage blocks of [stages]
  /// after its first stage.
  const _Show.staged(this.show, this.stages) : generator = null;

  @override
  String get id => "_Show";

  final Widget Function() show;
  final Iterable<Script> Function(AnimationRef ref)? generator;
  final Iterable<Script> Function(AnimationRef ref)? stages;

  @override
  Widget build(BuildContext context) => Center(child: show());

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("shown", (ref) sync* {});
    final stages = this.stages;
    if (stages != null) {
      yield* stages(ref);
      return;
    }
    yield ref.stage("played", (ref) => generator?.call(ref) ?? const []);
  }
}

Deck _deck(List<Slide> slides) =>
    Deck(title: "Letters", slides: slides, designSize: const Size(1920, 1080));

/// Where every letter shape labelled [label] (and its word) is drawn now.
List<Rect> _shapes(Take take, String label) => [
  for (final shape in take.frame().shapes)
    if (shape.kind == ShapeKind.text &&
        (shape.label?.startsWith(label) ?? false))
      shape.bounds,
];

final _bounce = LetterRun(
  LetterEffect.bounce() & LetterEffect.shimmer(color: const Color(0xFF3366FF)),
  debugLabel: "bounce",
);
final _hello = LetterTextProperties(
  "Hello world",
  tracks: [_bounce],
  debugLabel: "hello",
);

void main() {
  setUpAll(loadAppFonts);

  group("typing", () {
    for (final align in [TextAlign.start, TextAlign.center]) {
      test("letters never move while a text is typed over ($align)", () {
        const from = "192.168.1.42 is mine";
        const to = "192.168.1.99 is yours, wrapped on a second line too";
        // Where every shown letter stands, by the text it belongs to and
        // its place in it.
        final places = <(String, int), Rect>{};
        for (var step = 0; step < 200; step++) {
          final typed = _typed(
            Typing.between(from, to, step / 200),
            align: align,
          );
          for (var letter = 0; letter < typed.frame.length; letter++) {
            if (typed.typed[letter] == 0) continue;
            final key = (typed.frame.text, letter);
            final box = typed.frame.boxes[letter];
            expect(
              places.putIfAbsent(key, () => box),
              box,
              reason: "A letter never moves in its frame while it is shown",
            );
          }
        }
        expect(places, isNotEmpty);
      });
    }

    test("keeps the letters both texts start with where they stand", () {
      const from = "192.168.1.42";
      const to = "192.168.1.99";
      final typed = _typed(Typing.between(from, to, 0.5));
      expect(typed.typed.take(10), everyElement(1.0));
      expect(typed.typed.skip(10), everyElement(0.0));
    });

    test("keeps no letters that centring would move", () {
      const from = "abc";
      const to = "abcdef";
      final typed = _typed(
        Typing.between(from, to, 0.25),
        align: TextAlign.center,
      );
      expect(
        typed.frame.text,
        from,
        reason: "The shared start moves when centred, so it is erased first",
      );
      expect(typed.typed.last, lessThan(1));
    });

    test("keeping places turns old letters into new ones where they "
        "stand", () {
      final typed = _typed(
        Typing.between(
          "wikipedia.org",
          "203.0.113.99",
          0.5,
          keeps: TypingKeeps.places,
        ),
      );
      expect(
        typed.typed.take(12),
        everyElement(1.0),
        reason: "Twelve letters stay; only the last one is erased",
      );
      expect(typed.typed.last, 0.5);
      final grown = _typed(
        Typing.between("abc", "abcdefgh", 0.4, keeps: TypingKeeps.places),
      );
      expect(grown.frame.text, "abcdefgh");
      expect(grown.typed.take(5), everyElement(1.0));
      expect(grown.typed.skip(5), everyElement(0.0));
    });

    test("only a typing that keeps shared letters writes over the rest", () {
      for (final keeps in [TypingKeeps.letters, TypingKeeps.places]) {
        expect(
          () => Typing.between(
            "192",
            "203",
            0.5,
            keeps: keeps,
            writes: TypingWrites.overwrite,
          ),
          throwsAssertionError,
          reason: "Keeping ${keeps.name} has no change to write over in place",
        );
      }
    });

    for (final align in [TextAlign.start, TextAlign.center]) {
      test("the box holds the new text from the start and every letter "
          "still shown ($align)", () {
        for (final (from, to) in [
          ("", "203.0.113.99"),
          ("wikipedia.org", "203.0.113.99"),
          ("11000000", "192"),
        ]) {
          final end = _layout(to).size.width;
          for (var step = 0; step <= 200; step++) {
            final typed = _typed(
              Typing.between(from, to, step / 200),
              align: align,
            );
            expect(
              typed.width,
              typed.erasing ? greaterThanOrEqualTo(end) : moreOrLessEquals(end),
              reason:
                  "The box is as wide as the new text while it is typed, "
                  "so nothing beside it moves",
            );
            for (var letter = 0; letter < typed.frame.length; letter++) {
              if (typed.typed[letter] == 0) continue;
              final box = typed.frame.boxes[letter].shift(
                Offset(typed.shift, 0),
              );
              const reason =
                  "Every letter on screen stands in the box, so it never "
                  "runs into what stands beside it";
              expect(box.left, greaterThanOrEqualTo(-1e-6), reason: reason);
              expect(
                box.right,
                lessThanOrEqualTo(typed.width + 1e-6),
                reason: reason,
              );
            }
          }
        }
      });
    }

    group("keeping shared letters", () {
      TypedLetters shared(
        String from,
        String to,
        double progress, {
        double span = 1,
        TextAlign align = TextAlign.start,
      }) => TypedLetters.layout(
        Typing.between(
          from,
          to,
          progress,
          keeps: TypingKeeps.shared,
          span: span,
        ),
        (text, minWidth) => TextFrame.layout(
          text,
          style: _style,
          textAlign: align,
          minWidth: minWidth,
          maxWidth: 600,
        ),
        line: (text) => TextFrame.layout(text, style: _style, textAlign: align),
        textAlign: align,
      );

      /// The letters a shared typing from [from] to [to] keeps, written
      /// out: those shown whole at its start and at its end.
      String keptOf(String from, String to) {
        final start = shared(from, to, 0.0001);
        final end = shared(from, to, 0.9999);
        return [
          for (var letter = 0; letter < start.frame.length; letter++)
            if (start.typed[letter] == 1 && end.typed[letter] == 1)
              start.frame.letters[letter],
        ].join();
      }

      test("keeps the separators and the rows both texts write", () {
        expect(keptOf("0.0.0.0", "255.255.255.255"), "...");
        expect(keptOf("121.183.185.23", "121.183.185.99"), "121.183.185.");
        expect(
          keptOf(
            "01111001.10110111.10111001.00010111",
            "121.10110111.10111001.00010111",
          ),
          ".10110111.10111001.00010111",
          reason: "A byte is written anew as its number, no bit kept alone",
        );
        const bits = "01111001101101111011100100010111";
        expect(
          keptOf(bits, "01111001.10110111.10111001.00010111"),
          bits,
          reason: "The dots open room between bits that all stay",
        );
      });

      for (final align in [TextAlign.start, TextAlign.center]) {
        test("an address that grows has no gap and no letter jumps "
            "($align)", () {
          for (final (from, to, span) in [
            ("0.0.0.0", "255.255.255.255", 2.0),
            ("255.255.255.255", "7.18.200.9", 1.0),
            (
              "01111001101101111011100100010111",
              "01111001.10110111.10111001.00010111",
              1.0,
            ),
          ]) {
            // Where the dots stand, kept the whole way.
            List<double>? last;
            // The way there, laid out on one line; at rest the text wraps
            // as any text does.
            for (var step = 0; step < 400; step++) {
              final typed = shared(
                from,
                to,
                step / 400,
                span: span,
                align: align,
              );
              final places = [
                for (var letter = 0; letter < typed.frame.length; letter++)
                  typed.placeOf(letter),
              ];
              var taken = 0.0;
              for (final (letter, place) in places.indexed) {
                expect(
                  place.width,
                  moreOrLessEquals(
                    typed.frame.boxes[letter].width * typed.typed[letter],
                    epsilon: 1e-6,
                  ),
                  reason: "A letter takes room as far as it is shown",
                );
                if (letter > 0) {
                  expect(
                    place.left,
                    moreOrLessEquals(places[letter - 1].right, epsilon: 1e-6),
                    reason: "Each letter starts where the one before ends",
                  );
                }
                taken += place.width;
              }
              expect(
                taken,
                moreOrLessEquals(typed.width, epsilon: 1e-6),
                reason: "The box is as wide as the letters take, no gap",
              );
              final dots = [
                for (final (letter, place) in places.indexed)
                  if (typed.frame.letters[letter] == "." &&
                      typed.typed[letter] == 1)
                    place.center.dx,
              ];
              if (last != null && dots.length == last.length) {
                for (final (dot, x) in dots.indexed) {
                  expect(
                    (x - last[dot]).abs(),
                    lessThan(_style.fontSize! * 0.2),
                    reason: "A dot glides as the octets around it change",
                  );
                }
              }
              last = dots;
            }
          }
        });
      }

      test("ends as the new text at rest", () {
        final start = shared("0.0.0.0", "255.255.255.255", 0);
        expect(start.width, closeTo(_layout("0.0.0.0").size.width, 1e-6));
        final end = shared("0.0.0.0", "255.255.255.255", 0.9999);
        expect(end.width, closeTo(_layout("255.255.255.255").size.width, 0.1));
      });
    });

    group("writing over", () {
      TypedLetters overwrite(
        String from,
        String to,
        double progress, {
        double span = 1,
        TextStyle style = _style,
        TextAlign align = TextAlign.start,
      }) => TypedLetters.layout(
        Typing.between(
          from,
          to,
          progress,
          keeps: TypingKeeps.shared,
          writes: TypingWrites.overwrite,
          span: span,
        ),
        (text, minWidth) => TextFrame.layout(
          text,
          style: style,
          textAlign: align,
          minWidth: minWidth,
          maxWidth: 600,
        ),
        line: (text) => TextFrame.layout(text, style: style, textAlign: align),
        textAlign: align,
      );

      /// The letters of [typed] that are neither written over, typed nor
      /// erased: the ones it keeps.
      List<int> keptIn(TypedLetters typed) => [
        for (final (index, letter) in typed.letters.indexed)
          if (letter.written == null && !letter.leaving && letter.typed == 1)
            index,
      ];

      test("keeps the separators and the rows both texts write in place", () {
        const mono = TextStyle(fontFamily: "IBMPlexMono", fontSize: 40);
        const from = "3c:22:fb:10:aa:07";
        const to = "f4:22:9a:10:bb:07";
        final start = overwrite(from, to, 0, style: mono);
        final kept = keptIn(start);
        expect(
          [for (final letter in kept) start.frame.letters[letter]].join(),
          ":22::10::07",
          reason: "The colons and the octets both addresses share are kept",
        );
        for (var step = 0; step < 100; step++) {
          final typed = overwrite(from, to, step / 100, span: 3, style: mono);
          expect(typed.frame.text, start.frame.text, reason: "One frame");
          for (final letter in kept) {
            expect(
              typed.placeOf(letter).left,
              moreOrLessEquals(start.placeOf(letter).left, epsilon: 1e-6),
              reason: "A kept letter never moves",
            );
          }
        }
      });

      test("writes the old letters over from left to right, the first change "
          "first", () {
        const from = "192.168.10.10";
        const to = "203.0.113.10";
        for (var step = 1; step < 100; step++) {
          final typed = overwrite(from, to, step / 100, span: 3);
          final written = [for (final letter in typed.letters) ?letter.written];
          for (var letter = 1; letter < written.length; letter++) {
            expect(
              written[letter],
              lessThanOrEqualTo(written[letter - 1]),
              reason: "A letter is written over after the one before it",
            );
          }
        }
        final early = overwrite(from, to, 0.05, span: 3);
        expect(
          early.letters.first.written,
          greaterThan(0),
          reason: "The front has started on the first letter",
        );
        expect(early.shownAt(0), "1", reason: "Still the old letter");
        expect(
          early.letters.lastWhere((letter) => letter.written != null).written,
          0,
          reason: "The last change waits for the front",
        );
        final late = overwrite(from, to, 0.9, span: 3);
        expect(late.shownAt(0), "2", reason: "Written as 2");
      });

      for (final align in [TextAlign.start, TextAlign.center]) {
        test("changes of another length glide, without a gap or a jump "
            "($align)", () {
          for (final (from, to) in [
            ("192.168.10.10", "203.0.113.10"),
            ("7.18.200.9", "255.255.255.255"),
            ("255.255.255.255", "7.18.200.9"),
            ("ill", "WWWide"),
          ]) {
            // The way there is one frame; at rest the text is laid out on
            // its own.
            final keptLetters = keptIn(
              overwrite(from, to, 0, span: 3, align: align),
            );
            List<double>? last;
            for (var step = 0; step < 400; step++) {
              final typed = overwrite(
                from,
                to,
                step / 400,
                span: 3,
                align: align,
              );
              final places = [
                for (var letter = 0; letter < typed.frame.length; letter++)
                  typed.placeOf(letter),
              ];
              var taken = 0.0;
              for (final (letter, place) in places.indexed) {
                if (letter > 0) {
                  expect(
                    place.left,
                    moreOrLessEquals(places[letter - 1].right, epsilon: 1e-6),
                    reason: "Each letter starts where the one before ends",
                  );
                }
                taken += place.width;
              }
              expect(
                taken,
                moreOrLessEquals(typed.width, epsilon: 1e-6),
                reason: "The box is as wide as the letters take, no gap",
              );
              final kept = [
                for (final letter in keptLetters) places[letter].center.dx,
              ];
              if (last != null) {
                for (final (index, x) in kept.indexed) {
                  expect(
                    (x - last[index]).abs(),
                    lessThan(_style.fontSize! * 0.2),
                    reason: "$from to $to: a kept letter glides",
                  );
                }
              }
              last = kept;
            }
          }
        });
      }

      test("starts as the old text and ends as the new one", () {
        const from = "192.168.10.10";
        const to = "203.0.113.10";
        double widthOf(String text) =>
            TextFrame.layout(text, style: _style).size.width;
        final start = overwrite(from, to, 0);
        expect(
          start.width,
          closeTo(widthOf(from), 1),
          reason: "At the start the box is as wide as the old text",
        );
        expect(
          [
            for (var letter = 0; letter < start.frame.length; letter++)
              if (start.typed[letter] > 0) start.shownAt(letter),
          ].join(),
          from,
          reason: "At the start the old text shows",
        );
        final end = overwrite(from, to, 0.9999);
        expect(
          end.width,
          closeTo(widthOf(to), 1),
          reason: "At the end the box is as wide as the new text",
        );
        expect(
          [
            for (final (index, letter) in end.letters.indexed)
              if (letter.typed > 0.99 && !letter.leaving) end.shownAt(index),
          ].join(),
          to,
          reason: "At the end the new text shows",
        );
        final done = overwrite(from, to, 1);
        expect(done.frame.text, to, reason: "Done, the frame is the new text");
        expect(
          done.typed,
          everyElement(1.0),
          reason: "Done, every letter is typed",
        );
        expect(
          [for (final letter in done.letters) letter.written],
          everyElement(isNull),
          reason: "Done, no letter is written over any more",
        );
      });

      test("the box grows with the glyphs written over, without a jump", () {
        double widthOf(String text) =>
            TextFrame.layout(text, style: _style).size.width;
        var last = overwrite("ill", "WWW", 0).width;
        expect(
          last,
          closeTo(widthOf("ill"), 1),
          reason: "The old glyphs take their own room at the start",
        );
        for (var step = 1; step < 100; step++) {
          final width = overwrite("ill", "WWW", step / 100).width;
          expect(
            width,
            greaterThanOrEqualTo(last - 1e-6),
            reason: "At $step% the box only grows as W takes the place of i",
          );
          expect(
            width - last,
            lessThan(0.2 * _style.fontSize!),
            reason: "At $step% the box grows smoothly",
          );
          last = width;
        }
        expect(
          last,
          closeTo(widthOf("WWW"), 1),
          reason: "The new glyphs take their own room at the end",
        );
      });

      test("a letter written over turns the accent and lighter, then "
          "shimmers back to rest", () {
        final effect = LetterEffect.overwrite();
        final letter = _lettersOf("a").single;
        expect(effect(letter, 0).tint.a, 0, reason: "No tint before its turn");
        final turn = effect(letter, TypedLetters.overwriteTurn);
        expect(
          turn.tint,
          _tokens.accent,
          reason: "In the accent as the glyph turns",
        );
        expect(turn.weight, -150, reason: "Lightest as the glyph turns");
        final after = effect(letter, 0.7);
        expect(
          after.tint.a,
          inExclusiveRange(0, 1),
          reason: "The accent shimmers out behind the front",
        );
        expect(
          after.weight,
          inExclusiveRange(-150, 0),
          reason: "The weight comes back behind the front",
        );
        expect(effect(letter, 1).tint.a, 0, reason: "No tint once written");
        expect(effect(letter, 1).weight, 0, reason: "Its weight once written");
      });
    });

    test("is the new text, typed out, at the end", () {
      final typed = _typed(Typing.between("old", "new", 1));
      expect(typed.frame.text, "new");
      expect(typed.typed, everyElement(1.0));
    });
  });

  group("composition", () {
    test("looks compose in a fixed order: the later tint is on top", () {
      const red = LetterLook(tint: Color(0xFFFF0000), offset: Offset(1, 0));
      const blue = LetterLook(tint: Color(0x800000FF), offset: Offset(0, 2));
      final redThenBlue = red.then(blue);
      final blueThenRed = blue.then(red);

      expect(redThenBlue.offset, const Offset(1, 2));
      expect(blueThenRed.offset, const Offset(1, 2));
      expect(redThenBlue.tint, Color.alphaBlend(blue.tint, red.tint));
      expect(blueThenRed.tint, red.tint, reason: "Opaque red covers blue");
    });

    test("scales and opacities multiply, glyphs of later looks win", () {
      final look = const LetterLook(
        scale: 2,
        opacity: 0.5,
        glyph: "a",
      ).then(const LetterLook(scale: 1.5, opacity: 0.5, glyph: "b"));
      expect(look.scale, 3);
      expect(look.opacity, 0.25);
      expect(look.glyph, "b");
    });

    test("then plays one effect after the other and keeps the first", () {
      final up = LetterEffect((letter, t) => LetterLook(offset: Offset(0, -t)));
      final right = LetterEffect(
        (letter, t) => LetterLook(offset: Offset(t, 0)),
      );
      final both = up.then(right, at: 0.4);
      final letter = _lettersOf("a").single;
      expect(both(letter, 0.2).offset.dy, closeTo(-0.5, 1e-9));
      expect(both(letter, 0.2).offset.dx, 0);
      expect(both(letter, 0.7).offset.dx, closeTo(0.5, 1e-9));
      expect(both(letter, 0.7).offset.dy, -1);
    });
  });

  group("easing", () {
    test("a change eases by default, and takes another curve", () {
      final letter = _lettersOf("a").single;
      final calm = LetterEffect.recolor(color: const Color(0xFFFF0000));
      final linear = LetterEffect.recolor(
        color: const Color(0xFFFF0000),
        curve: Curves.linear,
      );
      expect(calm(letter, 0.2).tint.a, lessThan(0.1));
      expect(calm(letter, 0.8).tint.a, greaterThan(0.9));
      expect(linear(letter, 0.2).tint.a, closeTo(0.2, 1e-6));
    });

    test("a sweep's front eases, and hands over without gaps", () {
      final letters = _lettersOf("on the network");
      double covered(LetterTiming timing, double progress) => [
        for (final letter in letters)
          timing.timeOf(letter, progress) * letter.box.width,
      ].fold(0.0, (sum, width) => sum + width);
      final width = letters.last.box.right - letters.first.box.left;

      expect(covered(const Sweep(), 0.2), lessThan(0.1 * width));
      expect(
        covered(const Sweep(curve: Curves.linear), 0.2),
        closeTo(0.2 * width, 1e-6),
      );
      for (var step = 0; step <= 50; step++) {
        final times = [
          for (final letter in letters) const Sweep().timeOf(letter, step / 50),
        ];
        final partly = times.where((time) => time > 0 && time < 1);
        expect(partly.length, lessThanOrEqualTo(1));
        final firstUndone = times.indexWhere((time) => time < 1);
        if (firstUndone >= 0) {
          expect(
            times.skip(firstUndone + 1),
            everyElement(0.0),
            reason: "Only the letter at the front is partly covered",
          );
        }
      }
    });

    test("a sweep over two lines crosses them in reading order", () {
      final letters = [
        for (final letter in _lettersOf("on the\nnetwork"))
          if (!letter.box.isEmpty) letter,
      ];
      expect(letters.map((letter) => letter.line).toSet(), {0, 1});
      for (var step = 0; step <= 50; step++) {
        final times = [
          for (final letter in letters)
            const Sweep(soft: 1.5).timeOf(letter, step / 50),
        ];
        for (var index = 1; index < times.length; index++) {
          expect(
            times[index],
            lessThanOrEqualTo(times[index - 1]),
            reason:
                "At ${step * 2}%, letter $index is no further than the "
                "letter before it",
          );
        }
      }
    });

    test("marks run as a sweep unless told otherwise", () {
      expect(LetterRun(LetterEffect.highlight()).timing, isA<Sweep>());
      expect(
        LetterRun(LetterEffect.highlight(), timing: Stagger.together).timing,
        Stagger.together,
      );
    });
  });

  group("timing", () {
    test("letters that slide in take their turns from the side they come "
        "from", () {
      final letters = _lettersOf("Slide");
      LetterOrder orderOf(LetterEffect effect) =>
          (LetterRun(effect).timing as Stagger).order;
      final fromLeft = orderOf(LetterEffect.slideIn());
      final fromRight = orderOf(
        LetterEffect.slideIn(from: const Offset(1.5, 0)),
      );
      expect(fromLeft.rank(letters.first), 0);
      expect(fromLeft.rank(letters.last), 1);
      expect(fromRight.rank(letters.last), 0);
      expect(fromRight.rank(letters.first), 1);
      expect(
        [
          for (final letter in letters)
            orderOf(LetterEffect.rise()).rank(letter),
        ],
        [0, 0.25, 0.5, 0.75, 1],
        reason: "Rising from below, letter by letter in reading order",
      );
    });

    test("a shimmer lights one letter fully and its neighbours partly", () {
      // In a real font: the test font draws every letter a full em wide.
      final frame = TextFrame.layout(
        "router",
        style: const TextStyle(fontFamily: "IBMPlexSans", fontSize: 40),
      );
      final range = RangeLetters(frame, LetterRange.all.select(frame));
      final letters = [
        for (var index = 0; index < frame.length; index++)
          Letter(
            index: index,
            rangeIndex: index,
            range: range,
            tokens: _tokens,
          ),
      ];
      final shimmer = LetterEffect.shimmer(color: const Color(0xFF3366FF));
      List<double> litAt(double progress) => [
        for (final letter in letters)
          shimmer(letter, shimmer.timing.timeOf(letter, progress)).tint.a,
      ];
      for (var step = 4; step <= 6; step++) {
        final lit = litAt(step / 10);
        expect(
          lit.where((alpha) => alpha > 0.15).length,
          greaterThanOrEqualTo(3),
          reason: "A band, not a sliver",
        );
      }
      final brightest = [
        for (var step = 0; step <= 100; step++) litAt(step / 100).reduce(max),
      ];
      expect(brightest.reduce(max), greaterThan(0.95));
    });

    test("a typing front spans as many letters as it is told", () {
      final narrow = _typed(Typing.between("", "abcdefgh", 0.5));
      final soft = _typed(Typing.between("", "abcdefgh", 0.5, span: 3));
      bool partly(double typed) => typed > 0 && typed < 1;
      expect(narrow.typed.where(partly).length, lessThanOrEqualTo(1));
      expect(soft.typed.where(partly).length, greaterThanOrEqualTo(2));
      final start = _typed(Typing.between("abc", "", 0.01, span: 3));
      expect(start.erasing, isTrue);
      expect(start.typed.last, lessThan(1));
      expect(start.typed.first, 1);
      expect(
        _typed(Typing.between("", "abcdefgh", 0.999, span: 3)).typed.last,
        greaterThan(0.99),
        reason: "The last letter is done as the typing ends",
      );
    });

    test("a caret in an empty text stands where its alignment puts it", () {
      final centred = TypedLetters.layout(
        const Typing(""),
        (text, minWidth) => TextFrame.layout(
          text,
          style: _style,
          textAlign: TextAlign.center,
          minWidth: 600,
          maxWidth: 600,
        ),
        textAlign: TextAlign.center,
      );
      expect(centred.caret.dx, closeTo(300, 1));
      expect(_typed(const Typing("")).caret.dx, 0);
    });

    test("letters that settle all start at once and end in turn", () {
      final letters = _lettersOf("abcde");
      const settle = Settle(spread: 0.8);
      expect([
        for (final letter in letters) settle.timeOf(letter, 0.1),
      ], everyElement(greaterThan(0.0)));
      expect(settle.timeOf(letters.first, 0.2), 1);
      expect(settle.timeOf(letters.last, 0.99), lessThan(1));
    });
  });

  group("count", () {
    List<LetterLook> looks(
      String text,
      double t, {
      int from = 0,
      Curve curve = Curves.easeOutQuart,
    }) {
      final frame = _layout(text);
      final range = RangeLetters(frame, LetterRange.digits.select(frame));
      final effect = LetterEffect.count(from: from, curve: curve);
      return [
        for (var index = 0; index < frame.length; index++)
          () {
            final rangeIndex = range.indices.indexOf(index);
            if (rangeIndex < 0) return LetterLook.rest;
            return effect(
              Letter(
                index: index,
                rangeIndex: rangeIndex,
                range: range,
                tokens: _tokens,
              ),
              t,
            );
          }(),
      ];
    }

    /// What the digits show, each the glyph it has mostly rolled to.
    String shown(String text, double t, {int from = 0}) => [
      for (final (index, look) in looks(text, t, from: from).indexed)
        if (look.glyphChange < 0.5)
          look.glyphFrom!
        else
          look.glyph ?? _layout(text).letters[index],
    ].join();

    test("starts at its first value and counts the whole number up", () {
      expect(shown("1500 ms", 0), "   0 ms");
      expect(shown("1500 ms", 0, from: 1200), "1200 ms");
      expect(shown("1500 ms", 1), "1500 ms");
      var last = 0;
      for (var step = 0; step <= 100; step++) {
        final value = int.parse(shown("1500 ms", step / 100).split(" ms")[0]);
        expect(value, greaterThanOrEqualTo(last));
        last = value;
      }
    });

    test("rolls each digit as an odometer does, at rest at both ends", () {
      // Half way from 1099 to 1100: the ones roll over from nine, and the
      // tens and hundreds turn with them; the thousands stand.
      final half = looks("1100", 0.5, from: 1099, curve: Curves.linear);
      expect([for (final look in half) look.glyphFrom], [null, "0", "9", "9"]);
      expect([for (final look in half) look.glyph], ["1", "1", "0", "0"]);
      expect(half.skip(1).map((look) => look.glyphChange), everyElement(0.5));
      expect(half.skip(1).map((look) => look.roll), everyElement(1.0));
      for (final t in [0.0, 1.0]) {
        expect(
          looks("1500", t).map((look) => look.glyphFrom),
          everyElement(isNull),
          reason: "No digit is on its way at the start or the end",
        );
      }
    });
  });

  group("primitives", () {
    test("a union of ranges picks each letter once, in reading order", () {
      final frame = _layout("slow down, doesn't slow");
      final union = LetterRange.union([
        LetterRange.match("doesn't"),
        LetterRange.match("slow down"),
        LetterRange.match("down"),
      ]);
      expect(
        [for (final index in union.select(frame)) frame.letters[index]].join(),
        "slow downdoesn't",
        reason:
            "Later ranges that come first in the text read first, and "
            "letters two ranges share count once",
      );
    });

    test("a glyph changes from the glyph the look beneath shows", () {
      const scrambled = LetterLook(glyph: "W");
      final settling = scrambled.then(
        const LetterLook(glyph: "i", glyphChange: 0.3),
      );
      expect(settling.glyph, "i");
      expect(settling.glyphFrom, "W");
      expect(settling.glyphChange, 0.3);
    });

    test("widths add up when looks compose, and mix from rest", () {
      const narrow = LetterLook(width: -10);
      expect(
        narrow.then(const LetterLook(width: -5)).width,
        -15,
        reason: "Two looks that narrow a letter narrow it by both",
      );
      expect(
        narrow.mix(0.5).width,
        -5,
        reason: "Half way from rest a letter is half as narrow",
      );
    });

    test("a letter stretches in from narrow and light, past its room, and "
        "settles at rest", () {
      final letter = _lettersOf("Wide").first;
      final effect = LetterEffect.stretch();
      expect(
        effect(letter, 0).opacity,
        0,
        reason: "A letter whose turn has not come is not drawn",
      );
      final early = effect(letter, 0.15);
      expect(early.width, lessThan(0), reason: "It starts narrower");
      expect(early.weight, lessThan(0), reason: "It starts lighter");
      expect(
        early.advance,
        lessThan(0),
        reason: "A narrow letter takes less room, so its neighbours close in",
      );
      final past = effect(letter, 0.7);
      expect(
        past.advance,
        greaterThan(0),
        reason: "The spring carries the letter past its own room",
      );
      expect(
        past.width,
        0,
        reason: "The font's width axis is not pushed past the letter's own",
      );
      final rested = effect(letter, 1);
      expect(rested.width, 0, reason: "It ends at its own width");
      expect(rested.weight, closeTo(0, 1e-9), reason: "and its own weight");
      expect(rested.advance, closeTo(0, 1e-9), reason: "and its own room");
    });

    test("a word that grows keeps its baseline", () {
      final letter = _lettersOf("Grow").first;
      final em = letter.frame.fontSize;
      final baseline = letter.frame.baselines[letter.line];
      final centre = letter.box.center.dy;
      final look = LetterEffect.grow(scale: 1.5, curve: Curves.linear)(
        letter,
        1,
      );
      // Drawn around its centre, moved by its offset.
      final drawn = centre + look.offset.dy * em + 1.5 * (baseline - centre);
      expect(drawn, closeTo(baseline, 1e-9));
      final pulse = LetterEffect.pulse(scale: 1.4)(letter, 0.5);
      expect(
        centre + pulse.offset.dy * em + pulse.scale * (baseline - centre),
        closeTo(baseline, 1e-9),
      );
    });

    test("a breath goes in slowly, holds, and goes out more slowly", () {
      expect(breath(0), 0);
      expect(breath(0.4), 1, reason: "Held at the top");
      expect(breath(0.95), 0, reason: "Resting before the next");
      double timeTo(double from, double to, bool Function(double) reached) {
        for (var step = 0; step <= 1000; step++) {
          final at = from + (to - from) * step / 1000;
          if (reached(breath(at))) return (at - from).abs();
        }
        return double.infinity;
      }

      final inhale = timeTo(0, 0.5, (full) => full >= 0.99);
      final exhale = timeTo(0.46, 1, (full) => full <= 0.01);
      expect(exhale, greaterThan(inhale));
      expect(breath(0.02), lessThan(0.05), reason: "It starts slowly");
    });

    test("a shifting glow changes colour and reach over a cycle", () {
      final letter = _lettersOf("key").first;
      final glow = LetterEffect.shiftingGlow();
      final a = glow(letter, 0).glows.single;
      final b = glow(letter, 0.25).glows.single;
      expect(a.color, isNot(b.color));
      expect(b.radius, greaterThan(a.radius));
      expect(glow(letter, 1).glows.single.color, a.color, reason: "It loops");
    });

    test("a drift holds the accent, sways round it and loops", () {
      final letter = _lettersOf("key").first;
      final accent = letter.tokens.accent;
      final drift = LetterEffect.drift();
      expect(
        oklabDistance(drift(letter, 0).tint, accent),
        lessThan(1e-6),
        reason: "It starts in the accent",
      );
      expect(drift(letter, 1).tint, drift(letter, 0).tint, reason: "It loops");
      final swayed = drift(letter, 0.5).tint;
      expect(oklabDistance(swayed, accent), greaterThan(0.04), reason: "Seen");
      for (var step = 0; step <= 20; step++) {
        final tint = drift(letter, step / 20).tint;
        expect(tint.a, 1, reason: "It never fades");
        expect(oklabDistance(tint, accent), lessThan(0.1));
        expect(
          oklabDistance(tint, accent),
          lessThan(oklabDistance(tint, letter.tokens.surface)),
        );
      }
    });

    test("a highlight takes the accent, or a shape colour of the theme", () {
      final letter = _lettersOf("a").single;
      Color? colourOf(LetterEffect effect) =>
          effect(letter, 1).marks.single.color;
      expect(
        colourOf(LetterEffect.highlight()),
        _tokens.accent.withValues(alpha: 0.3),
      );
      expect(
        colourOf(LetterEffect.highlight(shape: 2)),
        _tokens.shape(2).withValues(alpha: 0.3),
      );
    });

    test("a ramp goes through its colours in turn and keeps the last", () {
      const stops = [Color(0xFF000000), Color(0xFFFFFFFF), Color(0xFF000000)];
      expect(rampOklab(stops, 0), stops.first);
      expect(rampOklab(stops, 0.5).r, closeTo(1, 1e-3));
      expect(rampOklab(stops, 1).r, closeTo(0, 1e-3));
      final ramp = LetterEffect.ramp((tokens) => stops);
      expect(ramp(_lettersOf("a").single, 2).tint.r, closeTo(0, 1e-3));
    });
  });

  testWidgets("a letter text stands on the baseline a plain text stands on, "
      "so a row can line them up", (tester) async {
    const small = TextStyle(
      fontFamily: "JetBrainsMono",
      fontSize: 32,
      color: Color(0xFF203040),
    );
    Widget row(Widget number) => Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        const Text("Decimal: ", style: _title),
        number,
      ],
    );
    final letters = LetterTextProperties("Ag 42");
    final plainPng = await (await tester.take(
      _deck([_Show(() => row(const Text("Ag 42", style: small)))]),
      0,
    )).png(scale: 1);
    final letteredPng = await (await tester.take(
      _deck([_Show(() => row(LetterText(properties: letters, style: small)))]),
      0,
    )).png(scale: 1);
    expect(letteredPng, plainPng);
  });

  testWidgets("at rest a letter text draws what a plain text draws", (
    tester,
  ) async {
    final styles = {
      "title": _title,
      "body": const TextStyle(
        fontFamily: "IBMPlexSans",
        fontSize: 44,
        height: 1.35,
        color: Color(0xFF223344),
      ),
      "code": const TextStyle(
        fontFamily: "JetBrainsMono",
        fontSize: 40,
        height: 1.5,
        color: Color(0xFF203040),
      ),
    };
    // Kerning (AV, Ty), a ligature (fi, ffi) and a wrapped second line.
    const text = "AVATAR: Type, fit the office wave 192.168.1.42";
    for (final MapEntry(key: name, value: style) in styles.entries) {
      for (final align in [TextAlign.start, TextAlign.center]) {
        final plain = _Show(
          () => SizedBox(
            width: 1200,
            child: Text(text, style: style, textAlign: align),
          ),
        );
        final letters = LetterTextProperties(text);
        final lettered = _Show(
          () => SizedBox(
            width: 1200,
            child: LetterText(
              properties: letters,
              style: style,
              textAlign: align,
            ),
          ),
        );
        final plainPng = await (await tester.take(
          _deck([plain]),
          0,
        )).png(scale: 1);
        final letteredPng = await (await tester.take(
          _deck([lettered]),
          0,
        )).png(scale: 1);
        expect(
          letteredPng,
          plainPng,
          reason: "The $name text ($align) looks the same, pixel for pixel",
        );
      }
    }
  });

  testWidgets("the narrowest a letter text can be is its widest word, so a "
      "parent that asks how narrow it can get lets it wrap", (tester) async {
    final text = LetterTextProperties("one three", debugLabel: "words");
    final deck = _deck([
      _Show(() => LetterText(properties: text, style: _style)),
    ]);
    await tester.take(deck, 0);
    final box = tester.renderObject<RenderBox>(find.byType(LetterText));

    expect(
      box.getMinIntrinsicWidth(double.infinity),
      moreOrLessEquals(_style.fontSize! * "three".length, epsilon: 2),
      reason:
          "The text can wrap after \"one\", so it is as narrow as "
          "\"three\"",
    );
  });

  testWidgets("a letter text keeps room for every glyph of its font, also "
      "where its line height is tighter than the font", (tester) async {
    // The title's line is shorter than its font: descenders and accents
    // reach past the line a plain text keeps.
    final text = LetterTextProperties("Party Åbjy", debugLabel: "title");
    final deck = _deck([
      _Show(() => LetterText(properties: text, style: _title)),
    ]);
    final take = await tester.take(deck, 0);
    expect(
      take.frame().lint().where((finding) => finding.rule == "escape"),
      isEmpty,
      reason: "No letter is drawn outside the box the text keeps",
    );
  });

  testWidgets("a highlight over a whole text stays in the box the text "
      "keeps", (tester) async {
    final mark = LetterRun(LetterEffect.highlight());
    final text = LetterTextProperties(
      "00:1B:44",
      tracks: [mark],
      debugLabel: "marked",
    );
    final deck = _deck([
      _Show(
        () => LetterText(
          properties: text,
          style: const TextStyle(fontFamily: "IBMPlexMono", fontSize: 60),
        ),
        (ref) => [mark.play(300.ms)],
      ),
    ]);
    final take = await tester.take(deck, 0);
    await take.seek(stage: 1, time: 1.seconds);
    expect([
      for (final shape in take.frame().shapes)
        if (shape.label == "marked highlight") shape,
    ], hasLength(1));
    expect(
      take.frame().lint(),
      isEmpty,
      reason: "The highlight is drawn within the text's own box",
    );
  });

  testWidgets("a word drawn in pieces while its letters focus in one after "
      "another is one text that never covers itself", (tester) async {
    final focus = LetterRun(
      LetterEffect.focusIn(),
      timing: const Stagger(spread: 0.7),
    );
    final text = LetterTextProperties(
      "Reading level rises too little",
      tracks: [focus],
      debugLabel: "focus",
    );
    final deck = _deck([
      _Show(
        () => LetterText(properties: text, style: _title),
        (ref) => [focus.play(700.ms)],
      ),
    ]);
    final take = await tester.take(deck, 0);
    for (var time = 0; time <= 700; time += 50) {
      await take.seek(stage: 1, time: Duration(milliseconds: time));
      expect(
        take.frame().lint().where((finding) => finding.rule == "overlap"),
        isEmpty,
        reason: "The pieces of a word sit side by side, also at ${time}ms",
      );
    }
  });

  testWidgets("neighbours that differ only in colour are drawn as one piece, "
      "kerned as a plain text kerns them", (tester) async {
    final colours = LetterRun(
      LetterEffect.gradient(
        from: const Color(0xFFCC2244),
        to: const Color(0xFF2244CC),
        curve: Curves.linear,
      ),
    );
    final text = LetterTextProperties(
      "Party AVATAR",
      tracks: [colours],
      debugLabel: "colours",
    );
    final deck = _deck([
      _Show(
        () => LetterText(properties: text, style: _title),
        (ref) => [colours.play(300.ms)],
      ),
    ]);
    final take = await tester.take(deck, 0);
    await take.seek(stage: 1, time: 1.seconds);
    expect(
      take.frame().lint().where((finding) => finding.rule == "overlap"),
      isEmpty,
      reason: "Kerned letters P and a, A and V never cover each other",
    );
    expect(
      _shapes(take, "colours"),
      hasLength(2),
      reason: "Each word is one piece of text, whatever its letters' colours",
    );
  });

  testWidgets("a word that grows moves the rest of its line aside", (
    tester,
  ) async {
    for (final align in [TextAlign.start, TextAlign.center]) {
      final grow = LetterRun(
        LetterEffect.grow(scale: 1.5, curve: Curves.linear),
        on: LetterRange.match("public"),
      );
      final text = LetterTextProperties(
        "A public address",
        tracks: [grow],
        debugLabel: "grow",
      );
      final deck = _deck([
        _Show(
          () => SizedBox(
            width: 1600,
            child: LetterText(
              properties: text,
              style: _style,
              textAlign: align,
            ),
          ),
          (ref) => [grow.play(300.ms)],
        ),
      ]);
      final take = await tester.take(deck, 0);
      final before = _shapes(take, "grow A");
      final after = _shapes(take, "grow address");
      await take.seek(stage: 1, time: 1.seconds);
      final word = _layout("public").size.width;
      final claimed = 0.5 * word;
      final share = TypedLetters.alignmentOf(align);
      expect(
        _shapes(take, "grow A").single.left - before.single.left,
        // Shapes are measured by their ink, to within a pixel.
        closeTo(-share * claimed, 1),
        reason: "The word before moves aside as far as its side of the room",
      );
      expect(
        _shapes(take, "grow address").single.left - after.single.left,
        closeTo((1 - share) * claimed, 1),
        reason: "The words after move aside by the rest",
      );
      final grown = _shapes(take, "grow public");
      expect(
        grown.last.right - grown.first.left,
        greaterThan(1.4 * word),
        reason: "The word is drawn half as large again",
      );
    }
  });

  testWidgets("a strike stays on its letters while they are erased and "
      "retyped", (tester) async {
    final strike = LetterRun(
      LetterEffect.strike(),
      on: LetterRange.match("300"),
    );
    final address = LetterTextProperties(
      "10.0.0.300",
      tracks: [strike],
      debugLabel: "address",
    );
    final deck = _deck([
      _Show.staged(
        // Held at its left edge, so the box shrinking moves no letter.
        () => SizedBox(
          width: 1200,
          child: Align(
            alignment: Alignment.centerLeft,
            child: LetterText(properties: address, style: _style),
          ),
        ),
        (ref) sync* {
          yield ref.stage("struck", (ref) => [strike.play(300.ms)]);
          yield ref.stage(
            "retyped",
            (ref) => [address.type("10.0.0.42", 500.ms)],
          );
        },
      ),
    ]);
    List<Rect> strikes(Take take) => [
      for (final shape in take.frame().shapes)
        if (shape.label == "address strike") shape.bounds,
    ];
    final take = await tester.take(deck, 0);
    await take.seek(stage: 2);
    final full = strikes(take).single;
    expect(full.width, greaterThan(2.5 * 40), reason: "Over all of 300");

    // Five steps: three letters erased, two typed. Halfway through the
    // second step, the last 0 is gone and 30 is still there.
    await take.seek(stage: 2, time: 150.ms);
    final erasing = strikes(take).single;
    expect(erasing.left, full.left);
    expect(erasing.width, closeTo(full.width - 40, 2));

    await take.seek(stage: 2, time: 400.ms);
    expect(strikes(take), isEmpty, reason: "42 is typed without a strike");
    expect(_shapes(take, "address"), isNotEmpty);
  });

  testWidgets("an address retyped keeping its dots draws every octet in its "
      "box, without a gap", (tester) async {
    const style = TextStyle(fontFamily: "IBMPlexMono", fontSize: 60);
    final address = LetterTextProperties(
      "121.183.185.23",
      typeIn: LetterEffect.fadeIn,
      debugLabel: "address",
    );
    final deck = _deck([
      _Show(
        () => Align(
          alignment: Alignment.centerLeft,
          child: LetterText(properties: address, style: style),
        ),
        (ref) => [
          address.type(
            "0.0.0.0",
            1.seconds,
            keeps: TypingKeeps.shared,
            span: 2,
          ),
        ],
      ),
    ]);
    final half = TextFrame.layout("0", style: style).size.width / 2;
    final take = await tester.take(deck, 0);
    for (var ms = 0; ms <= 1000; ms += 50) {
      await take.seek(stage: 1, time: ms.ms);
      final frame = take.frame();
      final box = frame.named("address").single.bounds;
      for (final shape in frame.textWithin("address")) {
        // A letter still growing is centred on its room, so the last one
        // reaches past the box by less than half a letter while it types.
        expect(
          shape.bounds.right,
          lessThanOrEqualTo(box.right + half + 2),
          reason: "At ${ms}ms every letter stands in the box: $shape",
        );
      }
    }
  });

  testWidgets("an address written over draws every letter in its box", (
    tester,
  ) async {
    const style = TextStyle(fontFamily: "IBMPlexSans", fontSize: 60);
    final address = LetterTextProperties(
      "192.168.10.10",
      debugLabel: "address",
    );
    final deck = _deck([
      _Show(
        () => Align(
          alignment: Alignment.centerLeft,
          child: LetterText(properties: address, style: style),
        ),
        (ref) => [
          address.type(
            "203.0.113.10",
            1.seconds,
            keeps: TypingKeeps.shared,
            writes: TypingWrites.overwrite,
            span: 3,
          ),
        ],
      ),
    ]);
    final take = await tester.take(deck, 0);
    for (var ms = 0; ms <= 1000; ms += 50) {
      await take.seek(stage: 1, time: ms.ms);
      final frame = take.frame();
      final box = frame.named("address").single.bounds;
      for (final shape in frame.textWithin("address")) {
        expect(
          shape.bounds.left,
          greaterThanOrEqualTo(box.left - 2),
          reason: "At ${ms}ms every letter stands in the box: $shape",
        );
        expect(
          shape.bounds.right,
          lessThanOrEqualTo(box.right + 2),
          reason: "At ${ms}ms every letter stands in the box: $shape",
        );
      }
    }
  });

  testWidgets("a letter showing a wider glyph moves its neighbours aside", (
    tester,
  ) async {
    const style = TextStyle(fontFamily: "IBMPlexSans", fontSize: 40);
    final swap = LetterRun(
      LetterEffect(
        (letter, t) => LetterLook(glyph: "W", glyphChange: t),
        timing: Stagger.together,
      ),
      on: LetterRange.letters(0, 1),
    );
    final text = LetterTextProperties(
      "i am",
      tracks: [swap],
      debugLabel: "swap",
    );
    final deck = _deck([
      _Show(
        () => LetterText(properties: text, style: style),
        (ref) => [swap.play(1.seconds)],
      ),
    ]);
    double widthOf(String text) =>
        TextFrame.layout(text, style: style).size.width;
    final take = await tester.take(deck, 0);
    final rest = _shapes(take, "swap am").single.left;
    await take.seek(stage: 1, time: 500.ms);
    final half = _shapes(take, "swap am").single.left;
    await take.seek(stage: 1, time: 2.seconds);
    final full = _shapes(take, "swap am").single.left;
    final wider = widthOf("W") - widthOf("i");
    expect(full - rest, closeTo(wider, 1), reason: "W takes its own room");
    expect(half - rest, closeTo(wider / 2, 1), reason: "The room eases");
  });

  for (final (kind, effect) in [
    ("highlight", LetterEffect.highlight()),
    ("underline", LetterEffect.underline()),
    ("strike", LetterEffect.strike()),
  ]) {
    testWidgets("a $kind comes in and goes out from left to right, also "
        "within other effects", (tester) async {
      final mark = LetterRun(
        effect & LetterEffect.recolor().during(0, 0.5),
        debugLabel: "mark",
      );
      final text = LetterTextProperties(
        "marked words",
        tracks: [mark],
        debugLabel: "marked",
      );
      final deck = _deck([
        _Show.staged(() => LetterText(properties: text, style: _style), (
          ref,
        ) sync* {
          yield ref.stage("marked", (ref) => [mark.play(1.seconds)]);
          yield ref.stage("rewound", (ref) => [mark.rewind(1.seconds)]);
        }),
      ]);
      List<Rect> marks(Take take) => [
        for (final shape in take.frame().shapes)
          if (shape.label == "marked $kind") shape.bounds,
      ];
      final take = await tester.take(deck, 0);
      await take.seek(stage: 1, time: 500.ms);
      final coming = marks(take).single;
      await take.seek(stage: 2);
      final full = marks(take).single;
      expect(coming.left, closeTo(full.left, 1), reason: "In from the left");
      expect(
        coming.right,
        lessThan(full.right - 40),
        reason: "Halfway in, the right edge is still on its way",
      );

      for (final ms in [250, 500, 750]) {
        await take.seek(stage: 2, time: ms.ms);
        final going = marks(take).single;
        expect(
          going.right,
          closeTo(full.right, 1),
          reason: "At ${ms}ms the right edge stays",
        );
        expect(
          going.left,
          greaterThan(full.left + 20),
          reason: "At ${ms}ms the left edge has moved right",
        );
      }
      await take.seek(stage: 2, time: 250.ms);
      final early = marks(take).single.left;
      await take.seek(stage: 2, time: 750.ms);
      expect(
        marks(take).single.left,
        greaterThan(early),
        reason: "The left edge collapses onto the right",
      );
      await take.seek(stage: 2, time: 1.seconds);
      expect(marks(take), isEmpty, reason: "Gone at the end");
    });
  }

  testWidgets("a highlight taken away halfway in collapses from what is "
      "drawn", (tester) async {
    final mark = LetterRun(LetterEffect.highlight(), debugLabel: "mark");
    final text = LetterTextProperties(
      "marked words",
      tracks: [mark],
      debugLabel: "marked",
    );
    final deck = _deck([
      _Show.staged(() => LetterText(properties: text, style: _style), (
        ref,
      ) sync* {
        yield ref.stage("marked", (ref) => [mark.play(1.seconds)]);
        yield ref.stage(
          "halfway",
          (ref) => [mark.progress.set(const LetterRunProgress(0, 0.5))],
        );
        yield ref.stage("rewound", (ref) => [mark.rewind(1.seconds)]);
      }),
    ]);
    List<Rect> marks(Take take) => [
      for (final shape in take.frame().shapes)
        if (shape.label == "marked highlight") shape.bounds,
    ];
    final take = await tester.take(deck, 0);
    await take.seek(stage: 1, time: 500.ms);
    final played = marks(take).single;
    await take.seek(stage: 2);
    final half = marks(take).single;
    expect(
      half,
      rectMoreOrLessEquals(played, epsilon: 1),
      reason: "Halfway is what playing shows at 50 percent",
    );
    await take.seek(stage: 3, time: Duration.zero);
    expect(
      marks(take).single,
      rectMoreOrLessEquals(half, epsilon: 1),
      reason: "The rewind starts from what is drawn, without a jump",
    );
    var left = half.left;
    for (var ms = 50; ms < 1000; ms += 50) {
      await take.seek(stage: 3, time: ms.ms);
      final going = marks(take).single;
      expect(
        going.right,
        closeTo(half.right, 1),
        reason: "At ${ms}ms the right edge stays where playing left it",
      );
      expect(
        going.left,
        greaterThan(left),
        reason: "At ${ms}ms the left edge moves on to the right",
      );
      expect(
        going.left - left,
        lessThan(0.15 * half.width),
        reason: "At ${ms}ms the left edge moves smoothly",
      );
      left = going.left;
    }
    await take.seek(stage: 3, time: 1.seconds);
    expect(marks(take), isEmpty, reason: "Gone at the end");
  });

  testWidgets("a wavy strike is drawn as a wave, a solid one as a line", (
    tester,
  ) async {
    Future<Rect> strikeOf(TextDecorationStyle style) async {
      final strike = LetterRun(LetterEffect.strike(style: style));
      final text = LetterTextProperties(
        "struck out",
        tracks: [strike],
        debugLabel: "struck",
      );
      final take = await tester.take(
        _deck([
          _Show(
            () => LetterText(properties: text, style: _style),
            (ref) => [strike.play(300.ms)],
          ),
        ]),
        0,
      );
      await take.seek(stage: 1, time: 1.seconds);
      return [
        for (final shape in take.frame().shapes)
          if (shape.label == "struck strike") shape.bounds,
      ].single;
    }

    final solid = await strikeOf(TextDecorationStyle.solid);
    final wavy = await strikeOf(TextDecorationStyle.wavy);
    expect(wavy.height, greaterThan(solid.height + 0.08 * 40));
    expect(wavy.width, closeTo(solid.width, 0.2 * 40));
  });

  testWidgets("a run passes at constant speed, so only its effect and "
      "timing ease", (tester) async {
    final lift = LetterRun(
      LetterEffect(
        (letter, t) => LetterLook(offset: Offset(0, -t)),
        timing: Stagger.together,
      ),
    );
    final word = LetterTextProperties("up", tracks: [lift], debugLabel: "word");
    final deck = _deck([
      _Show(
        () => LetterText(properties: word, style: _style),
        (ref) => [lift.play(1.seconds)],
      ),
    ]);
    final take = await tester.take(deck, 0);
    await take.seek(stage: 0);
    final rest = _shapes(take, "word").first.top;
    await take.seek(stage: 1, time: 250.ms);
    final quarter = _shapes(take, "word").first.top;
    expect(rest - quarter, closeTo(0.25 * 40, 1), reason: "A quarter em up");
  });

  testWidgets("an effect in flight shows the same letters played or jumped "
      "to", (tester) async {
    final deck = _deck([
      _Show(
        () => LetterText(properties: _hello, style: _style),
        (ref) => [_bounce.play(1.seconds)],
      ),
    ]);
    final take = await tester.take(deck, 0);
    await take.seek(stage: 1, time: 111.ms);
    for (var time = 111; time <= 481; time += 37) {
      await take.seek(stage: 1, time: time.ms.onFrame);
    }
    final played = _shapes(take, "hello");
    final at = take.time;

    await take.seek(stage: 0);
    await take.seek(stage: 1, time: at);
    final jumped = _shapes(take, "hello");

    expect(jumped, played);

    await take.seek(stage: 0);
    final rest = _shapes(take, "hello");
    expect(rest, hasLength(2), reason: "At rest each word is one piece");
    expect(played.length, greaterThan(2), reason: "In flight letters part");
  });
}
