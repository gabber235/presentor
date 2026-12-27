# Check a talk

From the talks folder run `presentor deck check relay --theme both`. `deck check` and `deck lint` exit with 1 when they find a problem. The report and pictures are still written. Warnings and notes keep exit 0. Read the lint, the words on each slide and the notes against the plan. Open the pictures in `build/deck/relay/check`. The CLI counts from one. Dart indices count from zero.

| Question | Command |
| --- | --- |
| What moves on each click? | `presentor deck script relay` |
| Which signals moved? | `presentor deck probe relay --slide 1` |
| Does a box overflow in motion? | `presentor deck lint relay --during --theme both` |
| What does the middle look like? | `presentor deck shoot relay --stage 2 --every 200ms` |
| What does the audience take home? | `presentor deck handout relay` |

Read the frames yourself. Check the first, middle and last positions. Things may cross while they move. Lint judges overlaps at rest. A run that breaks off keeps the last good output. Check the command's log beside its folder before trusting an old picture.

On a deck with `secrets: true`, `deck probe` masks the text in signals in both the report and JSON. Numbers are still visible. Use `--reveal` only for a private check. A custom render object that covers its contents can implement `RenderCover` so lint and `take.frame()` see only the cover.

When comparing `deck shoot --knob` values, each row shows the same moment across values. A shorter run can have a **no picture** cell. Without `--every` or `--at`, each value reaches its own rest for that stage.

## An overlap you mean

Name both parts with `Inspect`. On one of them name the other and say why. The planet here hides the word until the next click.

```dart
import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";

Widget sky(BuildContext context) => Stack(
  children: [
    Inspect(
      name: "word",
      meant: const MeantOverlap(
        "planet",
        because: "the next click moves the word clear",
      ),
      child: Text("Night", style: context.slide.body),
    ),
    const Positioned(
      left: 40,
      child: Inspect(
        name: "planet",
        child: SizedBox.square(
          dimension: 200,
          child: ColoredBox(color: Color(0xFF1371BC)),
        ),
      ),
    ),
  ],
);
```

The report lists it as `meant` with your reason and the exit code stays 0. Anything else over the word is still a problem. A mark whose parts never overlap gives a warning. Remove it.

In a painter use `canvas.inspectAs("word", meant: ...)` before drawing the word. To name several shapes at once, call `canvas.inspectAs("planet")` before the `saveLayer` that holds them.

## Missing letters

The `font` rule flags letters missing from a text's bundled fonts, even during motion. A missing letter can appear as an empty box in pictures, films and handouts.

Choose a font that covers those letters. Keep its licence with it in the talk's `fonts/` directory. Register the family in the talk's `pubspec.yaml`.

```yaml
flutter:
  fonts:
    - family: LakeJP
      fonts:
        - asset: fonts/NotoSansJP.ttf
```

Run `flutter pub get`. Set the fallback on the affected text. Replace `relay` with your talk's package name and `LakeJP` with your font family.

```dart
import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";

Widget greeting(BuildContext context) => Text(
  "ようこそ",
  style: context.slide.body.copyWith(
    fontFamilyFallback: const ["packages/relay/LakeJP"],
  ),
);
```

Run `flutter test` in the talk.

Run `presentor deck check relay --theme both` again and look at the pictures. Lint skips emoji, signs, icons, hidden answers and text that relies on system fonts. For custom painting use [`paintWords`](charts.md#paint-your-own-labels).

## Handouts

`presentor deck handout relay` writes a PDF and slide images. Inside a stage use `ref.skipInHandout()` to leave out just that page. The export prepares the pages in a temporary folder. A cancelled render leaves the previous handout in place. A completed export replaces the PDF and removes obsolete page files such as `slide_03_2.png`. Keep other pictures with that naming pattern elsewhere. Unrelated files stay in place. If the launcher says **Could not open the folder**, the handout is saved. Open the displayed path yourself.

## Keep a packet inside a rail

`frame.within("rail")` finds descendants. A child can stick out. Compare the packet's **drawn** rectangle before clipping with the rail's visible **bounds**. This test tries a safe move and a second one that overshoots by 20 units.

```dart
import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";

class Rail extends Slide {
  Rail(this.distance);

  final double distance;
  final shift = Matrix4Signal();

  @override
  String get id => "rail";

  @override
  Widget build(BuildContext context) => Center(
    child: Inspect(
      name: "rail",
      child: SizedBox(
        width: 240,
        height: 60,
        child: Align(
          alignment: Alignment.centerLeft,
          child: SignaledTransform(
            signal: shift,
            child: const Inspect(
              name: "packet",
              child: SizedBox.square(
                dimension: 40,
                child: ColoredBox(color: Color(0xFF1371BC)),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("send", (ref) sync* {
      yield shift.translate(800.ms, x: distance);
    });
  }
}

void main() {
  testWidgets("the bounds detect an overshoot", (tester) async {
    for (final distance in [200.0, 220.0]) {
      final deck = Deck(title: "Packets", slides: [Rail(distance)]);
      final take = await tester.take(deck, 0);
      for (final time in [Duration.zero, 400.ms, 800.ms]) {
        await take.seek(stage: 0, time: time);
        final frame = take.frame();
        final rail = frame.named("rail").single.bounds;
        final packet = frame.named("packet").single.drawn;
        expect(
          rail.intersect(packet) == packet,
          distance == 200 || time < 800.ms,
          reason: "Only the longer move should cross the rail at the end",
        );
      }
    }
  });
}
```

## Golden images

Use `deck.testGoldens(directory: "goldens/relay", stages: true)` in a Flutter test. Load the app fonts in the test configuration as the generated talk does. Use the same Flutter release and operating system for comparisons. Review every intended change before replacing reference images. `deck.pictureName(0)` starts with `01_`. Keep private content hidden.
