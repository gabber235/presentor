import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

void main() {
  group("diffTypingTween", () {
    test("replaces only the changed words", () {
      final tween = diffTypingTween("the quick fox", "the slow fox");

      expect(
        tween.transform(0),
        equals("the quick fox"),
        reason: "The original text is shown at the start",
      );
      expect(
        tween.transform(0.4),
        equals("the slick fox"),
        reason: "Changed characters are replaced from left to right",
      );
      expect(
        tween.transform(1),
        equals("the slow fox"),
        reason: "The target text is shown at the end",
      );
    });

    test("never splits what is read as one character", () {
      const family = "\u{1F468}\u200D\u{1F469}\u200D\u{1F467}";
      for (final (name, begin, end) in [
        ("an insertion", "go", "go \u{1F680}!"),
        ("a removal", "go $family now", "go now"),
        ("a replacement", "a \u{1F600} b", "a \u{1F601} b"),
        ("an accent", "cafe is open", "cafe\u0301 is open"),
        ("a flag", "\u{1F1F3}\u{1F1F1}", "\u{1F1F3}\u{1F1F4}"),
      ]) {
        final tween = diffTypingTween(begin, end);
        final whole = {...begin.characters, ...end.characters};
        for (var step = 0; step <= 40; step++) {
          final shown = tween.transform(step / 40);
          expect(
            whole,
            containsAll(shown.characters.toSet()),
            reason: "$name: \"$shown\" at step $step holds half a character",
          );
        }
        expect(
          (tween.transform(0), tween.transform(1)),
          (begin, end),
          reason: "$name: both ends are exact",
        );
      }
    });

    test("types an emoji in one step", () {
      final tween = diffTypingTween("", "\u{1F680}a");
      expect(
        [
          for (final t in [0.0, 0.4, 0.5, 1.0]) tween.transform(t),
        ],
        ["", "", "\u{1F680}", "\u{1F680}a"],
        reason: "two characters are typed, however they are stored",
      );
    });

    test("maps diffs to mappers that reproduce both texts", () {
      final tween = diffTypingTween("abc xyz", "abc inserted xyz");

      expect(
        tween.transform(0),
        equals("abc xyz"),
        reason: "Insertions start empty",
      );
      expect(
        tween.transform(1),
        equals("abc inserted xyz"),
        reason: "Insertions are complete at the end",
      );
    });
  });
}
