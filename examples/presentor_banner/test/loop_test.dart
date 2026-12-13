import "dart:math" as math;
import "dart:ui";

import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_banner/presentor_banner.dart";
import "package:presentor_banner/timeline.dart";

/// A banner laid out by hand, as the view measures it from the fonts.
final layout = BannerLayout(
  size: const Size(1280, 320),
  icon: const Rect.fromLTWH(130, 68, 184, 184),
  letters: [
    for (final width in [66.0, 62.0, 84.0])
      [
        for (var i = 0; i < 9; i++)
          Rect.fromLTWH(372 + i * width, 70, width, 132),
      ],
  ],
  landings: List.filled(3, List.filled(9, 104)),
  text: const Rect.fromLTWH(372, 70, 780, 180),
  textAside: const [592, 600, 560],
  words: [
    for (final count in [8, 9, 9])
      [
        for (var i = 0; i < count; i++)
          Rect.fromLTWH(372 + i * 80.0, 224, 70, 32),
      ],
  ],
);

/// Whether nothing in [frame] is away from where it rests, in theme [theme].
void expectAtRest(BannerFrame frame, {int theme = 0, String reason = ""}) {
  expect(frame.from, theme, reason: reason);
  expect(frame.to, theme, reason: reason);
  for (final (name, pose) in [
    ("icon", frame.icon),
    ("icon back", frame.iconBack),
    ("back", frame.back),
    ("front", frame.front),
    ("tile", frame.tile),
    ("ball", frame.ball),
    ("text", frame.text),
    for (final (i, letter) in frame.letters.indexed) ("letter $i", letter),
  ]) {
    expect(pose.isRest(1e-3), isTrue, reason: "$name $pose $reason");
  }
  expect(frame.boxes, layout.letters[theme], reason: "letters $reason");
  expect(frame.faces, everyElement(theme), reason: "fonts $reason");
  expect(frame.ghosts, closeTo(1, 1e-3), reason: reason);
  for (final pose in frame.trail) {
    expect(pose.opacity, 0, reason: reason);
  }
  for (final (line, words) in frame.lines.indexed) {
    for (final word in words) {
      expect(word.opacity, line == theme ? 1 : 0, reason: "line $line $reason");
    }
  }
}

void main() {
  test("letters slide into the new font, swapping it while edge on", () {
    for (final (start, end) in Acts.flips) {
      var before = frameAt(start, layout);
      for (var t = start + 0.001; t < end; t += 0.001) {
        final frame = frameAt(t, layout);
        for (var i = 0; i < 9; i++) {
          final moved = (frame.boxes[i].left - before.boxes[i].left).abs();
          // A slide moves a letter at most a few pixels a millisecond; a
          // swap without one would jump it by the fonts' difference.
          expect(moved, lessThan(5), reason: "letter $i at $t jumps $moved");
          if (frame.faces[i] != before.faces[i]) {
            // Narrow the swap down, then look at the letter just before and
            // just after it.
            var (a, b) = (t - 0.001, t);
            while (b - a > 1e-7) {
              final mid = (a + b) / 2;
              final f = frameAt(mid, layout).faces[i];
              if (f == before.faces[i]) {
                a = mid;
              } else {
                b = mid;
              }
            }
            for (final moment in [a, b]) {
              expect(
                frameAt(moment, layout).letters[i].flipX.abs(),
                closeTo(math.pi / 2, 0.01),
                reason: "letter $i swaps its font at $moment while facing us",
              );
            }
          }
        }
        before = frame;
      }
      expect(before.faces, everyElement(before.to));
    }
  });

  test("the loop ends where it starts, so the film has no seam", () {
    expectAtRest(frameAt(0, layout), reason: "at the start");
    expectAtRest(frameAt(Acts.loop - 1e-6, layout), reason: "at the end");
  });

  test("every act comes back to rest before the next one starts", () {
    final ends = [
      (Acts.run.$2, 0),
      (Acts.flips[0].$2, 1),
      (Acts.breathe.$2, 1),
      (Acts.flips[1].$2, 2),
      (Acts.deal.$2, 2),
      (Acts.flips[2].$2, 0),
    ];
    for (final (end, theme) in ends) {
      expectAtRest(
        frameAt(end + 1e-6, layout),
        theme: theme,
        reason: "at $end",
      );
    }
  });

  test("the acts follow each other inside the loop", () {
    final acts = [
      Acts.run,
      Acts.flips[0],
      Acts.breathe,
      Acts.flips[1],
      Acts.deal,
      Acts.flips[2],
    ];
    for (var i = 1; i < acts.length; i++) {
      expect(acts[i].$1, greaterThanOrEqualTo(acts[i - 1].$2));
    }
    expect(acts.last.$2, lessThan(Acts.loop));
    expect(Acts.stageEnds.last, Acts.loop);
  });

  test("each stage plays one act, timed to the loop", () {
    final steps = Playthrough(presentorBannerDeck.slides).steps(0);
    expect(steps, hasLength(Acts.stageEnds.length));
    var total = Duration.zero;
    for (final step in steps) {
      total += step.planned!;
    }
    expect(total.inMilliseconds, (Acts.loop * 1000).round());
    expect(presentorBannerDeck.autoplay!.loop, isTrue);
  });
}
