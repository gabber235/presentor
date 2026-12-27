# The presenter's tools

Press **P** for your notes, the current and next steps, the clock and a strip of slides. Your panels stay on your screen. For the browser see [Presenter tab](web.md#presenter-tab).

## Give the show

1. Run `presentor run relay`. Extend your displays. Press **F** to put the slides on the largest screen and your notes on the other. **X** swaps them. On Wayland the compositor decides placement. Check the projector before opening private notes.
2. **P** opens or closes notes. In fullscreen, losing the second display hides notes. Reconnecting opens them again. Check both screens.
3. **A** switches sound on. Use **E** for effects, **U** for music and **V** for voice. Check **Output** and listen through the room speakers. A moving meter cannot detect a muted speaker.
4. Advance with Right, Space or Page Down. Go back with Left or Page Up. Hold Shift with an arrow or Page key to skip by slide.

| Key | Action |
| --- | --- |
| B or period, W or comma | Blank to black or white. Tap to restore. |
| O | Open the overview. **Back** keeps your place. |
| Number, Enter | Go to a slide. In a quiz press N first if a player uses the digit. |
| L, D, C | Laser, draw, clear drawing |
| T, M | Timer, theme |
| F5, Escape | Enter fullscreen, leave a tool or fullscreen |
| H | Debug controls in development builds |

Tap the bottom edge for controls on a single screen. For scoring and secret answers see [Quiz night](quiz.md).

## Rehearse

The clock starts on your first move. Open it for pause, resume or restart. Choose **Start rehearsal** and move on. **Stop rehearsal** ends the run. With `presentor run` the times go in the talk’s `rehearsals.json`. `presentor rehearsals relay` compares the median of the latest five runs with each plan. Paused time and visits shorter than two seconds are left out.

If the clock says **Rehearsals are not saved**, check disk space and permissions. The next step or rehearsal retries the save. A file with invalid rehearsal data counts as an empty history. Presentor keeps it with an `.old` suffix before writing a fresh history.

## One action for a key and a button

For the button icon, run `flutter pub add material_ui` in the talk package.

A live decision uses `scripts.play(act(...))` so review preserves it. A direct `signals.set` is enough for a display preference that scripts never change.

```dart
import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

final spins = Signal.constant(0);
final spin = PresenterAction(
  id: "spin",
  label: "Spin the wheel",
  icon: Icons.casino_rounded,
  shortcuts: const [SingleActivator(LogicalKeyboardKey.keyG)],
  isAvailable: (show) => show.currentSlide?.id == "wheel",
  onInvoke: (show) => show.scripts.play(act((tx) {
    tx.update(spins, (count) => count + 1);
    return nothing;
  })),
);

final controls = PresenterInterface(
  actions: [spin],
  panels: [
    PresenterPanel(
      title: "Turns",
      builder: (context) => const Turns(),
    ),
  ],
);

class Turns extends ConsumerWidget {
  const Turns({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Text("${ref.watch(spins)}");
}
```

Pass `presenter: controls` to a deck with slide id `wheel`.

* `onInvoke` receives the running `Presentor`. A shortcut in either window triggers the action once. `PresenterActionButton` greys out while `isAvailable` is false and lights up when `isActive` is true. Both checks run every frame. Keep them free of side effects. The button checks availability again on use.
* For a second press set `confirmation: "Close the round?"`. Use the same key or **Confirm**. Escape, **Cancel**, a new step or three seconds dismisses the question. It stays in the presenter view. On a single screen the dock asks “Are you sure?” unless you give it a safe `publicConfirmation`.
* Built in keys such as Space, Escape and B have priority. Flutter reports clashes when the deck opens. A digit runs an available action first, then falls back to scoring or slide numbers.
* A longer reaction can call `show.scripts.play(cheer)`. Actions work during review. To disable one then, check `show.parked.value == null` in `isAvailable`.

## Going back, returning and playing again

- **Back** opens a review. The presenter view says where the talk was left.
- **Return** (R, or the pill in the top bar) goes on from that exact moment.
  Next does the same once it reaches that step.
- **Play this step again** (Shift + R) starts the step anew. During a review
  the talk then goes on from there.
- **Going to a slide**, by its number, the overview or the strip, gives the
  left place up.

## Panels

The quiz already supplies **Standings**. For other information add panels as above.

Panels stand right of the notes and scroll together. A panel reads the
presentation with `PresenterScene.of(context)`: the `presentor`, the `slide`,
`stage` and `next` step, and what the audience sees. Signals and `Scores`
work as on a slide.

A text field in a panel or a slide keeps its keys: typing a B blanks nothing.
Page Up and Page Down still move the presentation, since a clicker sends
them, and Escape leaves the field. A clicker that sends Space or arrows types
those into the field. Put `ChromeTheme` around controls, which otherwise take
the colors of the slides.

## A layout of your own

```dart
import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";

final layout = PresenterInterface(
  layout: (context) => const Row(
    children: [
      Expanded(child: PresenterNotes()),
      SizedBox(
        width: 480,
        child: Column(
          children: [PresenterClock(), PresenterLivePicture(), PresenterActions()],
        ),
      ),
    ],
  ),
);
```

| Part | Shows |
| --- | --- |
| `DefaultPresenterLayout` | The whole default view, to put something around it |
| `PresenterTopBar` | Progress, the way back from a review, the lock of the secrets, the answers, the clock |
| `PresenterClock` | The talk clock with its menu |
| `PresenterNowAndNext` | The live slide and the next step, in a bounded size |
| `PresenterLivePicture`, `PresenterNextPicture` | One of the two |
| `PresenterNotes` | The notes of the slide, in a bounded height |
| `PresenterSlideStrip` | Every slide in a row |
| `PresenterToolbar` | Moving on, playing a step again, pen, laser, sound, blank screen, fullscreen |
| `PresenterActions`, `PresenterPanels` | The deck's own actions and panels |

The keys and the questions sit outside the layout, so they work whatever it
leaves out.

## What previews may show

The overview, the next step and the slide strip keep every `Secret` covered,
also after the secrets are revealed, since they can show an answer the room
has not reached. Name a secret with a `Disclosure` to uncover it there once
the audience has seen it:

```dart
import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";

Widget clue(ImageProvider photo) => Column(
  children: [
    Disclosure(id: "paris/photo", child: Secret.image(photo)),
    Disclosure(id: "paris/answer", child: Secret.text("Paris")),
  ],
);
```

- Leave after the photo and the answer stays covered.
- A question that was skipped stays covered, also between two finished ones.
- Hiding the secrets again (Shift + H) covers everything. A later reveal
  brings back what was seen.
- A changed `revision` has to be shown again.

Something counts as seen when at least half of it, or a quarter of the
screen, was on the audience's screen at half its opacity or more, with the
secrets revealed and no blank screen up. What shows while something earlier
is reviewed does not count. A thumbnail or the presenter's own
live picture never counts. A widget drawn over it is not noticed, unless it
is an opaque actor. The history is not saved: every start of the app begins
with nothing seen.

`SlidePicture` follows these rules. Put `SpoilerSafe` around a panel that
lists answers to give it the same ones, or read
`PresentationHistory.maybeOf(context)?.wasPresented("paris/answer")`.

A layout, a panel and an action are code of the deck and see everything it
sees. These rules guard against showing something by accident; they do not
keep content away from code, and an app that carries a hidden picture can be
opened to find it.
