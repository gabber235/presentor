import "package:flutter_test/flutter_test.dart";
import "package:presentor_test/presentor_test.dart";
import "package:starlink/starlink.dart";

/// The charts each scene shows, by slide (counting from 0) and region.
const _charts = {
  5: ["one second chart"],
  6: ["rate chart"],
  7: ["rate chart", "queue chart", "drop chart"],
  8: ["queue chart", "drop chart"],
  9: ["received rate chart"],
  10: ["received rate chart"],
  11: ["measured rates"],
};

/// How often a stage is looked at while it animates, and how long after.
/// `deck lint --during` looks every 100 ms.
const _step = Duration(milliseconds: 300);
const _after = Duration(seconds: 2);

void main() {
  // Text is measured in the deck's own fonts, as on the slides.
  setUpAll(loadAppFonts);

  for (final MapEntry(key: slide, value: regions) in _charts.entries) {
    testWidgets(
      "everything the charts of scene ${slide + 1} draw stays in their box",
      (tester) async {
        final take = await tester.take(starlinkDeck, slide);
        final escapes = <String>{};
        for (final (stage, step) in take.script.indexed) {
          for (
            var time = Duration.zero;
            time <= step.duration + _after;
            time += _step
          ) {
            await take.seek(stage: stage, time: time);
            final frame = take.frame();
            for (final name in regions) {
              for (final region in frame.named(name)) {
                final box = region.bounds.inflate(1);
                for (final shape in frame.within(name)) {
                  if (shape.kind == ShapeKind.region) continue;
                  final bounds = shape.bounds;
                  if (box.left <= bounds.left + 0.5 &&
                      box.top <= bounds.top + 0.5 &&
                      box.right >= bounds.right - 0.5 &&
                      box.bottom >= bounds.bottom - 0.5) {
                    continue;
                  }
                  escapes.add(
                    "stage ${stage + 1} at ${time.inMilliseconds} ms: "
                    "$shape leaves $name at ${region.bounds}",
                  );
                }
              }
            }
          }
        }
        expect(escapes, isEmpty);
      },
    );
  }
}
