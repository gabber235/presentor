# Make a talk

Start with [one moving slide](#your-first-slide) or browse [three example talks](#example-talks). Then choose what to add.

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

## Example talks

[The Moon Thief](https://github.com/gabber235/presentor/tree/presentor-v1.0.0/examples/moon_thief) shows how a choice changes the story. [A traffic jam with no cause?](https://github.com/gabber235/presentor/tree/presentor-v1.0.0/examples/traffic_jam) lets you rewind a simulation. [Fold it in half](https://github.com/gabber235/presentor/tree/presentor-v1.0.0/examples/fold_in_half) carries a sheet of paper through ten scenes.

With the [CLI installed](../SETUP.md#2-install-the-command), run these commands from the parent folder.

```sh
git clone --branch presentor-v1.0.0 --depth 1 https://github.com/gabber235/presentor.git
cd presentor
flutter pub get
presentor run moon_thief
```

Use `traffic_jam` or `fold_in_half` for the other talks. To add an example to your own folder, try [Quiz night](quiz.md#quiz-night).

## Your first slide

First [check the tools and install the command](../SETUP.md#1-check-the-tools). A talk runs code with your permissions. Start in a folder you trust.

```sh
presentor create Talks --talk relay
cd Talks
presentor doctor
```

If you made `relay` during setup, open that folder and continue below. For another existing talks folder, run `presentor add relay` at its root.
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

* **Style** in the launcher opens on the selected slide. Use the arrows in **This talk** or compare the **Title**, **Content** and **Chart** examples in light and dark. Set `presentor.style.colors` to `sky`, `ocean`, `ember` or `graphite` and `background` to `paper` or `sky`. A talk can override a folder setting. Run `presentor generate`.
* To follow those choices in the first slide, import `package:relay/style.g.dart` and add `colors: talkColors` and `background: talkBackground` to `Deck`. The example above uses the built in theme so it also works outside a talks folder.
* Use `context.slide` for text (`title`, `body`, `code`, `numbers`), colours (`ink`, `shape(0)`, `textOn(fill)`) and spacing. Keep the theme font when painting labels.
* Use `SlideFrame.titled` under a running heading. Group related parts with `SlideCard`. `TileMark` gives a word a repeatable pattern. For a painted sky, tiles and stars, import `package:presentor/style.dart`. Drive moving scenery with `ClockSignal`.
* For a drawing the audience can press, use [SlideButton](live_input.md#make-a-drawing-pressable).
* Describe pictures with `alt:` on `ImageSlide`, `PhotoSlide`, `BulletPointSlide` and `QuoteSlide`. On a Flutter `Image` use `semanticLabel:`. Reduced motion follows the system unless `Deck.reducesMotion` overrides it. Moves show their end at each cue. Endless loops stand still. Clocks, including animated `Signal<Duration>` values, keep time. So do waits and sound. For your own drawings check `Presentation.maybePresentorOf(context)?.reducesMotion ?? MediaQuery.disableAnimationsOf(context)`.

### Pictures and fonts

Put pictures in `talks/relay/assets/`. List the folder in the talk's `pubspec.yaml` and run `flutter pub get`.

```yaml
flutter:
  assets:
    - assets/
```

Use `AssetImage("assets/lake.png", package: "relay")` from `package:flutter/widgets.dart`. Substitute your filename and talk package. The launcher needs the package name even when the talk's own tests pass.

Check for missing letters with `presentor deck check relay`. A [`font` finding](checks.md#missing-letters) names the text that needs a fallback.

### Choose a layout

Every template needs `id:`. You can [add notes and a planned time](charts.md#add-notes-and-a-time-to-a-template) to any template. Give it plain data and let the text fit its room. Under a heading the type grows up to the heading size. On a narrow page the chart puts names above the bars. Use `Reveal.perClick` for separate stops where the template offers `reveal`.

| What belongs on screen | Template |
| --- | --- |
| Opening, chapter or ending | `TitleSlide`, `SectionSlide`, `ClosingSlide`. For a title set `date: ""` to omit the date. |
| A statement, a quotation or one number | `BigTextSlide`, `QuoteSlide`, `BigNumberSlide` with a number string and caption |
| Points, cards or numbered instructions | `BulletPointSlide`, `CardGridSlide`, `StepsSlide` |
| Two options or a change | `ComparisonSlide` or `BeforeAfterSlide` |
| An ordered history | `MilestonesSlide` with pairs of dates and events |
| Values or trends | [`ChartSlide.bars` and `ChartSlide.lines`](charts.md) |
| Code, a whole diagram or a photo that fills the page | `CodeSlide`, `ImageSlide`, `PhotoSlide` |
| A table | `ContentSlide` with a Flutter `Table` inside a `SlideCard` |
| Your own widget | `ContentSlide` with a `body` |

An empty `CardGrid` takes no space. With `CodeSlide` the first line arrives with the card. Poster slides and photos keep moving while you speak.

Use `ref.skipInHandout()` inside a stage to omit that page from a handout. Check the [exported PDF](checks.md#handouts) for missing context.

## Rehearse and save

Open the [presenter clock](presenter.md#rehearse) to rehearse. It warns if a time could not be saved. For a quiz, the presenter view reports unsaved points. Keep the deck title stable so the next run can find the [scores file](quiz.md#scores-after-a-restart).

## Updating

Before updating, save the old `presentor deck list` and `presentor deck script` reports for each talk and copy its `rehearsals.json`. Check `presentor --version` and `presentor upgrade --check`. When ready, follow the suggested update, run `presentor upgrade` and read the migrations. `presentor upgrade --notes 0.1.3` prints the [1.0 instructions](https://github.com/gabber235/presentor/blob/main/packages/presentor_cli/migrations/1.0.0.md) again.
