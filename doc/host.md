# Playing scripts in a presentation

A `Script` describes what to do over time. Where you start it determines how long it runs.

| | From a slide | From the presenter or the audience |
| --- | --- | --- |
| Start it with | `yield script` in `Slide.script` | `presentor.scripts.play(script)` |
| Clock | The slide's script | The time the presentation plays |
| Lives until | It ends, or its slide does | It ends, or the presentation does |
| In a film, a thumbnail or a jump | Played again, the same way | Not there |
| Next | Plays it to its end at once | Leaves it alone |

## What happens at a click

Use [stage blocks](guide.md#stages-and-beats) for the part everyone sees. Keep the order fixed and decide what changes inside a script with `act`. A fork can keep playing across stages on the same slide. A wait for a person needs a timeout and a fallback for films and previews.

For automatic playback give the deck `autoplay: Autoplay(step: 3.seconds, loop: false)`. A hold takes priority over a plan, then the default step applies. A longer move finishes before the next stage. To start at a chosen place in development, `Presentation` takes `initialSlide` and `initialStage` counted from zero. A debug launch can remember its position. Set `positionMemory: PositionMemory.none` to disable this.

## What the performance accepted

What an `act` writes through `presentor.scripts` was accepted: a point stays
a point. Going back, jumping, restarting a stage and changing the times of
the talk all keep it, and a slide that is played again to show a position
cannot write over it. Everything else, such as how far a portrait had moved,
belongs to the picture and is shown again as the deck has it.

A point that a stage's own script gives is part of the deck. It counts once
however the stage is reached. After a deliberate jump back or a
`restartStage()`, playing on runs the stage's decision anew. Let the decision
check an id of its own, such as the question and the player, when a second
visit must not count.

## Going back and returning

Going back (`previousStage`, `previousSlide`, `skipToPreviousSlide` or
`review(position)`) parks the live visit and opens a review.

- **Parked** are the picture, the moves under way, the countdowns, the random
  choices, the scripts and their bindings. `presentor.parked` holds the
  place, or null without a review.
- **A review** has its own cursor. Listeners receive its cues with `isReview` set. Scripts
  started on `presentor.scripts` during it do play, so a score can be
  corrected.
- **Return** with `returnToLive()`, or by moving on until the live stage
  comes. The picture is as it was left, with the corrections in it.
  When the deck or parked slide selects `ReviewAdvance.replay`, moving forward
  plays the parked stage from its start. An explicit return still resumes it.
- **Restart** with `restartStage()`: the stage shown plays from its first
  moment, with new countdowns and its cues. In a review, that stage becomes
  the live one.
- **`jumpTo`** abandons the parked visit and cancels its scripts.

Time from `presentor.visitTime` stands still while a visit is parked, which
is what `ref.countdown` counts by. `presentor.elapsed` always runs on. A
deadline that must not wait for a review counts by `elapsed`.

## Hearing cues

The desktop launcher plays `cue(const SoundTrack("bell"))` once when a
script reaches it with effects enabled. The track names a sound of the
talk or library. Its level is sampled at that moment. Cancelling the play
fades only its own effects. A finished play lets them ring out.

The launcher discovers sounds during playback. Declare effects reached only by live controls for [standalone apps](standalone.md). For an effect in a film place a clip on the beat or mark.

```dart
import "package:presentor/presentor.dart";

void Function() watchLive(Presentor show, void Function(ScriptEvent) send) {
  return show.listen((event) {
    if (event.isReview) return;
    if (event is PresentationScriptEvent) send(event.event);
  });
}
```

Call the returned function to stop. Use the event's `player` to distinguish runs. `PresentationCue` can announce future marks. Cancel them on `PresentationWithdrawal`. `PresentationHurry` means the presenter skipped the remaining motion. Reconstruction is silent. `presentor.scripts.listen` follows only scripts started on that player.

## Optional presentation behavior

`Deck.extensions` and `Presentation.extensions` install optional behavior.
Each `PresentationExtension` builds a wrapper around the live presentation
and a separate `preview` wrapper for quiet frames. Its widget owns its
resources and releases them when that presentation leaves.

`PresentationContributions` adds overlays, presenter headers and dock controls. Its `onKey` handles keys after presenter actions and before slide numbering. A preview can restore signal values without accepting input.

To wait for a live choice, use `canAdvance: ({required skipSlide}) => choiceMade`. Every **Next** control waits until all contributions agree, including in the presenter tab. Shift + Right and Shift + Page Down set `skipSlide` to true. A jump by number, Overview or the slide's own code still works.

The quiz library uses these hooks for scoring and celebrations. A plain
presentation creates no score keeper and reserves no scoring keys.

## Drive playback in a tool

Slide code receives `AnimationRef`. A host uses `Presentor` to move through a talk. Only tools that drive the animator by hand need `package:presentor/engine.dart` alongside `package:presentor/presentor.dart`. That import exposes `ref.animator`, `animator.refIn(presentor)` and `playthrough.animatorFor(index)`. The engine library can change in any release.

## Cost

A presentation makes the player on the first use of `scripts`. It ticks only
while a script needs time and rests while scripts only wait for a signal.
Starting a script wakes it. The time spent resting does not count.
Never call `advance`, `seek`, `park` or `dispose` on `presentor.scripts`.
The presentation owns that player.
