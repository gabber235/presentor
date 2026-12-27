# Make a talk

Start with [one moving slide](#your-first-slide). Then choose what to add.

| I want to | Read |
| --- | --- |
| Keep something on screen between slides | [Actors and slots](actors.md) |
| Plot two values or paint labels | [Charts](charts.md) |
| Choose colours, fonts or a layout | [Slide design system](#slide-design-system) |
| Time a click or run a loop | [Scripts](scripts.md) and [playback](host.md) |
| Check a picture or test movement | [Checks](checks.md) |
| Run a game with hidden answers | [Quiz night](quiz.md#quiz-night) |
| Take votes or move a slider | [Live input](live_input.md) and [recovery](recovery.md) |
| Give the talk or add a private control | [Live show](presenter.md) |
| Add voice, effects or a score | [Studio](studio.md), [music](music.md) and [video](video.md) |
| Record a performance and export a film | [Performances](takes.md) |
| Share the talk | [Desktop app](standalone.md) or [a page of talks](web.md) |

## Your first slide

Use Flutter 3.50 or newer. We check the 3.50 stable line. For desktop tools see [setup](../SETUP.md). A talk runs code with your permissions. Start in a folder you trust.

```sh
dart pub global activate presentor_cli
presentor create Talks --talk relay
cd Talks
presentor doctor
```

Already have a talks folder? Run `presentor add relay` at its root.
For the framework alone in an existing Flutter app, use `flutter pub add presentor`.

Replace `talks/relay/lib/relay.dart` with this file. Keep the name `relayDeck` because the talk's `pubspec.yaml` points to it.

```dart
import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";

final relayDeck = Deck(
  title: "Passing the baton",
  designSize: const Size(1920, 1080),
  slides: const [Pass()],
);

final baton = Matrix4Signal(debugLabel: "baton");

class Pass extends Slide {
  const Pass();

  @override
  String get id => "relay";

  @override
  Widget build(BuildContext context) => Center(
    child: SignaledTransform(
      signal: baton,
      child: const SizedBox(
        width: 280,
        height: 56,
        child: ColoredBox(color: Color(0xFFE56724)),
      ),
    ),
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("start", (ref) sync* {
      ref.say("Watch the baton.");
      ref.plan(3.seconds);
    });
    yield ref.stage("pass", (ref) sync* {
      ref.say("The next runner takes it.");
      ref.plan(4.seconds);
      yield ref.beat("move", 800.ms, (time) => baton.translate(time, x: 400));
    });
  }
}
```

From `Talks` run these checks without a display.

```sh
presentor deck check relay
presentor deck shoot relay --stage 2 --every 200ms
```

Open the pictures under `build/deck/relay/shoot`. The orange baton starts in the centre and moves 400 units to the right in 800 ms. To see it live on a desktop, run `presentor run relay` and press Right. Press Left to look back, then R to return.

## Stages and beats

A slide has one stable `id`. Each `ref.stage` ends at a click. Its own `ref` records words with `say` and speaking time with `plan`. Use `secret: true` on a private note. A beat is a move you can retime. Here its key is `relay/pass/move`. Keep names unique in their scope and leave out `/`, `#` and `@`. Put the exit after the final stage.

Try `presentor deck script relay`. Compare **Read aloud** with the plan. Then try `presentor studio set relay relay/pass/move length=2s` and repeat the shoot. Restore the original with `presentor studio unset relay relay/pass/move:length`.

For an impact sound, add a `SoundKind` on a beat. `presentor sounds` manages the library. `presentor studio pin` chooses a recording. See [Studio](studio.md).

## Slide design system

A `Deck` in 1.0 uses `designSize: const Size(1920, 1080)` by default. The live view scales it to fit. For a responsive layout set `designSize: null` and test different window sizes. A preview still uses 1920 by 1080. A standalone `Presentation` fills its window unless you give it a size.

* **Style** in the launcher compares light and dark. Set `presentor.style.colors` to `sky`, `ocean`, `ember` or `graphite` and `background` to `paper` or `sky`. A talk can override a folder setting. Run `presentor generate`.
* To follow those choices in the first slide, import `package:relay/style.g.dart` and add `colors: talkColors` and `background: talkBackground` to `Deck`. The example above uses the built in theme so it also works outside a talks folder.
* Use `context.slide` for text (`title`, `body`, `code`, `numbers`), colours (`ink`, `shape(0)`, `textOn(fill)`) and spacing. Keep the theme font when painting labels.
* Use `SlideFrame.titled` under a running heading. Group related parts with `SlideCard`. `TileMark` gives a word a repeatable pattern. For a painted sky, tiles and stars, import `package:presentor/style.dart`. Drive moving scenery with `ClockSignal`.
* Give images a `semanticLabel`. Reduced motion follows the system unless `Deck.reducesMotion` overrides it. Moves finish immediately, endless loops sit still and clocks, waits and sound keep time.

### Choose a layout

Every template needs `id:`. Give it plain data and let the text fit its room. Use `Reveal.perClick` for separate stops where the template offers `reveal`.

| What belongs on screen | Template |
| --- | --- |
| Opening, chapter or ending | `TitleSlide`, `SectionSlide`, `ClosingSlide`. For a title set `date: ""` to omit the date. |
| A statement, a quotation or one number | `BigTextSlide`, `QuoteSlide`, `BigNumberSlide` with a number string and caption |
| Points, cards or numbered instructions | `BulletPointSlide`, `CardGridSlide`, `StepsSlide` |
| Two options or a change | `ComparisonSlide` or `BeforeAfterSlide` |
| An ordered history | `MilestonesSlide` with pairs of dates and events |
| Values or trends | [`ChartSlide.bars` and `ChartSlide.lines`](charts.md) |
| Code, a whole diagram or a photo that fills the page | `CodeSlide`, `ImageSlide`, `PhotoSlide` |
| Your own widget | `ContentSlide` with a `body` |

Use `ref.skipInHandout()` inside a stage to omit that page from a handout. Check the exported PDF for missing context.

## Updating

Before updating, save the old `presentor deck list` and `presentor deck script` reports for each talk and copy its `rehearsals.json`. Check `presentor --version` and `presentor upgrade --check`. When ready, follow the suggested update, run `presentor upgrade` and read the migrations. `presentor upgrade --notes 1.0.0` prints the [1.0 instructions](https://github.com/gabber235/presentor/blob/main/packages/presentor_cli/migrations/1.0.0.md) again.
