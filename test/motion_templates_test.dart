import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/motion.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";

const _full = [
  Opening(
    "question",
    "How do we know whether the words in a picture have actually disappeared?",
  ),
  Points(
    "replay",
    "Follow a picture from the first edit to the final attachment",
    [
      "Open a fresh copy.",
      "Choose the part that belongs in the picture.",
      "Cover the private text completely.",
      "Export a new file without layers.",
      "Open the exported file in a separate window.",
      "Check the corners for details you missed.",
    ],
  ),
  Counts("counts", "How many of the pictures have arrived?", {
    "At the start": 0,
    "After eighteen seconds": 4,
    "After twenty seconds": 5,
    "After twenty two seconds": 6,
    "After twenty four seconds": 7,
    "After twenty six seconds": 7,
    "After twenty eight seconds": 9,
    "At the end": 9,
  }),
  Total(
    "number",
    12345678,
    "A long statement about what the whole number in the middle counts",
  ),
  Change(
    "change",
    "What difference does it make to the final attachment?",
    before: "The cover can still move across the page.",
    after: "The new picture contains only the visible pixels.",
  ),
];

const _brief = [
  Opening("start", "Go"),
  Points("next", "Now", ["Open"]),
  Counts("end", "Sent", {"Start": 0}),
  Total("zero", 0, "None"),
  Change("finish", "View", before: "Go", after: "Stop"),
];

void main() {
  setUpAll(loadAppFonts);

  testWidgets("A moving caption stays clear of the picture above it", (
    tester,
  ) async {
    const key = ValueKey("picture");
    final slide = OrbitScene("photo", "Print", (frame, step, progress) {
      final bottom = step == 0 ? 720.0 : 320.0;
      frame
        ..place(
          "photo",
          Rect.fromLTWH(660, bottom - 280, 600, 280),
          const SizedBox.expand(key: key),
        )
        ..words(
          "caption",
          "Print",
          Rect.fromLTWH(660, bottom + 30, 600, 100),
          84,
          center: true,
        );
    }, cues: [("Show the print.", 3.seconds), ("Move it.", 3.seconds)]);
    final take = await tester.take(
      Deck(title: "Presentor", slides: orbitSlides([slide])),
      0,
    );
    for (final time in [320.ms, 480.ms, 640.ms, 800.ms]) {
      await take.seek(stage: 1, time: time);
      expect(
        tester.getTopLeft(find.text("Print")).dy,
        greaterThan(tester.getBottomLeft(find.byKey(key)).dy),
        reason: "The caption should stay below the picture at $time",
      );
    }
  });

  for (final light in Brightness.values) {
    for (final data in [_brief, _full]) {
      testWidgets(
        "Orbit, ${light.name}, ${data.first.id} content fits at every stop",
        (tester) async {
          final deck = Deck(title: "Presentor", slides: orbitSlides(data));
          for (final (i, subject) in data.indexed) {
            final take = await tester.take(deck, i, brightness: light);
            expect(
              take.script,
              hasLength(subject.stops),
              reason: "Each value in ${subject.id} deserves its own stop",
            );
            for (var j = 0; j < subject.stops; j++) {
              await take.seek(stage: j, time: 3.seconds);
              final text = switch (subject) {
                Opening() => subject.title,
                OrbitScene() => subject.title,
                Points() => subject.items[j],
                Counts() => subject.values.keys.elementAt(j),
                Total() => "${subject.value}",
                Change() => j == 0 ? subject.before : subject.after,
              };
              expect(
                find.text(text),
                findsWidgets,
                reason:
                    "The current item should be legible on ${subject.id} at stop $j",
              );
            }
            expect(
              (await take.lint()).where((p) => p.level == LintLevel.problem),
              isEmpty,
              reason:
                  "The content on ${subject.id} should fit in the frame and stay readable",
            );
          }
        },
      );
    }
  }
}
