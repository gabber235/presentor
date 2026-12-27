# Playing scripts in a presentation

## Optional presentation behavior

`Deck.extensions` and `Presentation.extensions` install optional behavior.
Each `PresentationExtension` builds a wrapper around the live presentation
and a separate `preview` wrapper for quiet frames. Its widget owns its
resources and releases them when that presentation leaves.

`PresentationContributions` adds a canvas overlay, presenter header content
or key handling. Presenter actions run first. A key left unhandled reaches
slide numbering. Several extensions can contribute independently. In a
preview, the same scope can provide signal state to reconstruct the frame
without accepting live input.

The quiz library uses these hooks for scoring and celebrations. A plain
presentation creates no score keeper and reserves no scoring keys.

A `Script` describes what to do over time. A presentation plays it in one of
two places, and the choice says who owns it.

| | From a slide | From the presenter or the audience |
| --- | --- | --- |
| Start it with | `yield script` in `Slide.script`, or a `ScriptSlide` | `presentor.scripts.play(script)` |
| Clock | The slide's script | The time the presentation plays |
| Lives until | It ends, or its slide does | It ends, or the presentation does |
| In a film, a thumbnail or a jump | Played again, the same way | Not there |
| Next | Plays it to its end at once | Leaves it alone |

## Stages as a list

A `ScriptSlide` lists its stops. Each one plays its script and waits for
next.

```dart
class Launch extends ScriptSlide {
  const Launch();

  @override
  String get id => "Launch";

  @override
  List<ScriptStage> get stages => [
    ScriptStage(
      "liftoff",
      script: height.tween(1, 1.seconds).at(0.5, cue("bell"), name: "halfway"),
      notes: const ["Up it goes."],
      plan: 20.seconds,
    ),
    ScriptStage("orbit", beside: [angle.tween(1, 4.seconds, from: 0).loop()]),
  ];
}
```

- **Keys** come from the names: the stage is `Launch/liftoff`, its script
  the beat `Launch/liftoff/script` and the named position the mark
  `Launch/liftoff/script@halfway`. The studio changes the length of the beat
  and moves the mark. Reordering stages keeps the keys.
- **`beside`** plays next to the script and through the later stages, until
  the slide ends. Endless loops belong there.
- **The list is fixed.** Decide what depends on the state of the talk inside
  a script, with `act`.
- **Waiting for the audience** with `waitUntil` in a stage's own `script`
  needs a `timeout`. Films, thumbnails and the presenter view play the deck
  with nobody there to answer, and report an error for a stage that never
  comes to rest. A wait in `beside` needs none.

A slide that overrides `script` with `ref.stage` blocks runs on the same
player. `yield cheer();` plays a script to its end and
`yield ref.named(cheer(), "cheer");` also gives it a key. Only a named
script of a known duration is a beat. `yield fork(cheer());` plays it beside
what follows.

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
- **A review** has its own cursor. Listeners can opt into its cues. Scripts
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

List those sounds in `Deck.scriptEffects` for
[standalone apps](standalone.md). These cues play live. For a sound that
also belongs in a film, place a Studio clip on the named mark.

Use a listener for your own cue payloads.

```dart
final stop = presentor.addScriptListener((player, event) {
  if (event is ScriptCueReached) sounds.start(player, event);
  if (event is ScriptEnded) sounds.release(player, event.run);
});
```

This tells of the scripts of the slides and of `presentor.scripts` alike. The
player comes along because only it knows the ids of its events. Both
`addScriptListener` and `addCueListener` accept `includeReview: true` to
hear movements played forward while reviewing an earlier stage. By default
they follow the live visit. Reconstructing a position stays silent.
The end of a script that was told of is always told.
`presentor.scripts.listen` tells only of what the presenter plays.

## Cost

A presentation makes the player on the first use of `scripts`. It ticks only
while a script needs time and rests while scripts only wait for a signal; a
script started from rest wakes it, and the time spent resting does not count.
Never call `advance`, `seek`, `park` or `dispose` on `presentor.scripts`: the
presentation does.
