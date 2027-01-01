# The presenter's tools

The presenter view (P) shows the notes, the live slide, the next step, the
clock and every slide. A deck can add buttons and panels to it, or lay the
whole window out itself. Everything here stays in the presenter's window:
the dock over the slides never shows it.

## Actions: one definition for a key and a button

```dart
final spin = PresenterAction(
  id: "spin",
  label: "Spin the wheel",
  icon: Icons.casino_rounded,
  shortcuts: const [SingleActivator(LogicalKeyboardKey.keyG)],
  isAvailable: (presentor) => presentor.currentSlide?.id == "wheel",
  onInvoke: (presentor) => presentor.signals.set(spins, 1),
);

final deck = Deck(
  title: "Game night",
  slides: [...],
  presenter: PresenterInterface(actions: [spin]),
);
```

`onInvoke` is a plain callback that gets the running `Presentor`. The key
works in the window of the slides and in that of the presenter, once per
press. The button (`PresenterActionButton`) greys out while `isAvailable` is
false and lights up while `isActive` is true. Both functions are called every
frame while the button shows, so they should only read. Whether the action
can be done is asked again at the moment it is used, so a button that is a
frame behind does nothing.

A `confirmation`, such as `"Close the round?"`, asks first. The presenter
answers with the same key, or with Confirm; Escape or Cancel takes the
question away. It also goes away after three seconds and on another step, and
an answer to an older question never counts for a newer one. While the
presenter view is open the question shows only there. On a single screen the
dock asks "Are you sure?" and does not say what about.

**Keys that are taken.** An action cannot take a key of the presentation, such
as Space, Escape or B, or a key another action has. The key stays with its
owner, the button shows no key, and Flutter reports the conflict when the
deck opens. The digits are free to take: while the action is available its
digit does the action, and otherwise it marks a player or types a slide
number as usual.

A longer reaction is a script: `onInvoke: (presentor) =>
presentor.scripts.play(cheer)`. An action also works while something earlier
is reviewed; one that should not checks `presentor.parked.value == null` in
`isAvailable`.

## Going back, returning and playing again

- **Back** opens a review. The presenter view says where the talk was left.
- **Return** (R, or the pill in the top bar) goes on from that exact moment.
  Next does the same once it reaches that step.
- **Play this step again** (Shift + R) starts the step anew. During a review
  the talk then goes on from there.
- **Going to a slide**, by its number, the overview or the strip, gives the
  left place up.

## Panels

```dart
PresenterInterface(
  panels: [
    PresenterPanel(
      title: "Standings",
      builder: (context) => const MyStandings(),
    ),
  ],
)
```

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
PresenterInterface(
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
)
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
Disclosure(id: "paris/photo", child: Secret.image(photo)),
Disclosure(id: "paris/answer", child: const Secret(child: Text("Paris"))),
```

- A question left halfway shows its photo; its answer stays covered.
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
