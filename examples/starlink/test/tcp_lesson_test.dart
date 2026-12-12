import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:starlink/queue/tcp_cast.dart";

/// The key words of scene 12's lesson as its text lays them out, with the
/// tokens of the [brightness] look.
(List<Letter>, SlideTheme) _keyWords(Brightness brightness) {
  final tokens = buildTheme(brightness).extension<SlideTheme>()!;
  final frame = TextFrame.layout(
    tcpLessonText,
    style: TextStyle(fontSize: 60, color: tokens.ink, height: 1.25),
    maxWidth: 1600,
  );
  final range = RangeLetters(frame, tcpLessonKey.select(frame));
  return (
    [
      for (final (rangeIndex, index) in range.indices.indexed)
        Letter(
          index: index,
          rangeIndex: rangeIndex,
          range: range,
          tokens: tokens,
        ),
    ],
    tokens,
  );
}

/// The colour a key [letter] is seen in, [held] after the highlight
/// started and with the wash back to ink [washed] of the way.
Color _seen(Letter letter, Duration held, double washed) {
  final drift = tcpLessonDrift;
  final cycles = held.inMicroseconds / drift.period.inMicroseconds;
  final ink = tcpLessonInk;
  final look = drift
      .effect(letter, cycles - drift.order.rank(letter) * drift.phase)
      .then(ink.effect(letter, ink.timing.timeOf(letter, washed)));
  return Color.alphaBlend(look.tint, letter.tokens.ink);
}

void main() {
  test("the key words are \"doesn't\" and \"slow down\", in reading order", () {
    final (letters, _) = _keyWords(Brightness.light);
    expect(
      letters.map((letter) => letter.char).join(),
      "doesn'tslow down",
      reason: "The key range picks both phrases, in reading order",
    );
    final ink = tcpLessonInk;
    final first = letters.first;
    final later = letters["doesn't".length];
    expect(
      ink.timing.timeOf(first, 0.3),
      greaterThan(ink.timing.timeOf(later, 0.3)),
      reason: "The wash reaches \"doesn't\" first",
    );
  });

  for (final brightness in Brightness.values) {
    group("scene 12's lesson in the ${brightness.name} look", () {
      final (letters, tokens) = _keyWords(brightness);

      test("its key words stay in the accent while held", () {
        for (var ms = 0; ms <= 4000; ms += 50) {
          for (final letter in letters) {
            final colour = _seen(letter, Duration(milliseconds: ms), 0);
            final toAccent = oklabDistance(colour, tokens.accent);
            final reason = "'${letter.char}' at $ms ms";
            expect(toAccent, lessThan(0.1), reason: reason);
            expect(
              toAccent,
              lessThan(oklabDistance(colour, tokens.surface)),
              reason: reason,
            );
          }
        }
      });

      test("every key letter washes back to ink without turning back", () {
        const hold = Duration(milliseconds: 3700);
        const wash = Duration(milliseconds: 1100);
        for (final letter in letters) {
          var last = double.infinity;
          for (var step = 0; step <= 200; step++) {
            final washed = step / 200;
            final colour = _seen(letter, hold + wash * washed, washed);
            final toInk = oklabDistance(colour, tokens.ink);
            expect(
              toInk,
              lessThanOrEqualTo(last + 1e-3),
              reason: "'${letter.char}' at ${washed.toStringAsFixed(3)}",
            );
            last = toInk;
          }
        }
      });

      test("every key letter is ink once washed", () {
        for (final letter in letters) {
          final colour = _seen(letter, const Duration(seconds: 5), 1);
          expect(oklabDistance(colour, tokens.ink), lessThan(1e-3));
        }
      });
    });
  }
}
