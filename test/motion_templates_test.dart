import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/motion.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";

const _full = [
  Opening(
    "question",
    "When the first car sets off again, what keeps the rest of the queue from moving?",
  ),
  Points("replay", "Follow the wave around a circular road with no exits", [
    "Start with every driver moving at the same speed.",
    "Choose any car on the road and tap the brakes.",
    "Watch the drivers behind it slow down.",
    "Follow the queue as it moves backwards.",
    "Go back to the start and let everyone keep driving.",
    "Compare the two runs at the same instant.",
  ]),
  Counts("cars", "Cars at a standstill on the circular road", {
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
    "What happens if we rewind the road and do nothing?",
    before: "A car slows down and the queue forms behind it.",
    after: "The drivers keep their distance all the way around.",
  ),
];

const _brief = [
  Opening("start", "Go"),
  Points("next", "Now", ["Brake"]),
  Counts("end", "Stopped", {"Start": 0}),
  Total("zero", 0, "None"),
  Change("finish", "Speed", before: "Go", after: "Stop"),
];

void main() {
  setUpAll(loadAppFonts);
  for (final style in Motion.values) {
    for (final light in Brightness.values) {
      for (final data in [_brief, _full]) {
        testWidgets(
          "${style.name}, ${light.name}, ${data.first.id} content fits at every stop",
          (tester) async {
            final deck = Deck(title: "Presentor", slides: style.slides(data));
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
                  Points() => subject.items[j],
                  Counts() => subject.values.keys.elementAt(j),
                  Total() => "${subject.value}",
                  Change() => j == 0 ? subject.before : subject.after,
                };
                if (style == Motion.press && subject is Total) {
                  expect(
                    tester
                        .widgetList<Text>(find.byType(Text))
                        .map((w) => w.data)
                        .where((s) => s?.length == 1)
                        .toList()
                        .reversed
                        .join(),
                    text,
                    reason:
                        "All digits should read in order from left to right",
                  );
                } else {
                  expect(
                    find.text(text),
                    findsWidgets,
                    reason:
                        "The current item should be legible on ${subject.id} at stop $j",
                  );
                }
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
}
