# Scripts

A **signal** holds a value. A **script** says what to do over time. A **binding** says what should be true while its script plays. A `ScriptPlayer` plays scripts on a `Signals`, all of them on one clock.

```dart
final score = Signal.constant(9, debugLabel: "score");
final music = Signal.constant("room", debugLabel: "music");
final lift = Signal.constant(0.0, debugLabel: "lift");

final theme = music.bind((read) => read(score) >= 10 ? "victory" : "quiz");

Script award() => act((tx) {
  final after = tx.read(score) + 1;
  tx.set(score, after);
  return sequence([
    lift.tween(1, 400.ms).at(0.5, cue("bell"), name: "land"),
    if (after == 10) cue("fanfare"),
  ]);
});

final player = ScriptPlayer(signals);
final round = player.play(
  sequence([wait(1.seconds), award()]).withBinding(theme),
);
player.play(award()); // a press, beside the round
```

Everything here comes with `package:presentor/presentor.dart`, and on its own with `package:presentor/script.dart`.

## Writing a script

A script is an immutable description. Building one has no effects, and one script can be played many times, also beside itself.

| To | Write |
| --- | --- |
| Do nothing | `nothing` |
| Play in order | `sequence([a, b])` |
| Play together and wait for all | `parallel([a, b])` |
| Let time pass | `wait(300.ms)` |
| Wait for a value | `waitUntil((read) => read(isOpen), timeout: 5.seconds)` |
| Move a signal | `signal.tween(to, 400.ms, from: ..., curve: ...)` |
| Decide and write | `act((tx) => ...)` |
| Mark a moment for sound or a recorder | `cue(payload)` |
| Start each a fixed time after the one before | `stagger([a, b], stagger: 50.ms)` |
| Start after a pause | `script.delayed(200.ms)` |
| Go on at the next frame | `nextFrame` |
| Write the steps as a generator | `steps(() sync* { yield a; yield b; })` |
| Start beside what follows | `fork(script)` |
| Repeat | `script.loop(times: 3)`, or `script.loop()` until it is cancelled |
| Start something along the way | `script.at(0.5, other, name: "land")` |
| Change the length | `script.lasting(300.ms)` |
| Hold a rule meanwhile | `script.withBinding(signal.bind((read) => ...))` |
| Replace an earlier one | `script.keyed("cheer")` |

### In a slide or an actor

`Slide.script`, a stage body and an actor's `behaviour` are generators of scripts. Each `yield` plays to its end before the next line runs, so what the generator reads after a `yield` is the world as that script left it.

```dart
@override
Iterable<Script> script(AnimationRef ref) sync* {
  yield ref.stage("arrive", (ref) sync* {
    ref.say("There it is.");
    yield fork(ref.loop("glow", () => glow.tween(1.0, 1.seconds, from: 0.4)));
    yield parallel([card.enter(), lift.tween(1.0, 400.ms)]);
    yield wait(200.ms);
    yield ref.named(land(), "land");
  });
}
```

- **`fork`** starts a script beside the rest and takes no time itself. Loops without an end belong in one. `ref.cancel(script)` stops the fork of that script. Forking the same object again starts it over, so build a new script for each copy.
- **`ref.named`** gives a script of a known length a key, so the studio can change its length and move its named points. `ref.beat` does the same for a body that is made from its length.
- **`ref.loop`** and **`ref.loopScript`** give every round a scope of its own; `script.repeat("name")` does it for a finished script.
- **`yield*`** plays the steps of a helper that returns an `Iterable<Script>`.
- **`contextual((ref) => ...)`** and a class that extends `ContextScript` build a script at the moment it starts, from the slide or actor it plays in. They need that `ref`, so play them from a slide or an actor.

### Decisions

`act` runs its function once, when the script gets there. `tx.read` gives the values as they were when the decision started. `tx.set` and `tx.update` stage writes, which are published together, so nobody sees half of them. The script that is returned plays next and belongs to the one that decided. When the function throws, nothing is published. Keep network and file calls outside.

A value has to be of the signal's own type: `tx.set(lift, 1)` on a `Signal<double>` throws, write `1.0`.

### Points and length

`at` places a script at a progress from 0 to 1. The host with its attachments is finished when all of them are, and cancelling it cancels a bell that did not ring yet. A script of unknown length has only the points 0 and 1: one that holds an `act`, a `waitUntil`, an endless loop, a `steps` or something built when it starts, such as a named loop or `contextual`.

`bounce.at(0.5, bell)` is a script like any other, so it can be delayed, staggered or sequenced together with its sound. The cue then follows any change to the length of the bounce.

`lasting` scales everything in a script, to the exact length. On a script with points directly on it, the points move along and what is attached keeps its own pace: `bounce.at(0.5, bell).lasting(300.ms)` rings at 150 ms, with a bell of the same length.

### Who moves a signal

A signal has one mover. A later tween or decision takes it over from where it is. The earlier tween runs out its time, so what follows it stays in place, but it never writes again.

A stage and a live control share this rule and the keys of the presentation. A new round of a loop starts a new tween, so it can take the signal back. Give the loop and the control the same key when the control should stop the whole loop, including its future cues. Previews have their own signals and keys.

### Bindings

A binding lies over the signal's own value and leaves it alone. Writes go underneath and show when the binding is gone. Of several bindings the highest `priority` shows, then within one player the one of the newest play, then the innermost. Use distinct priorities for a stage and a live control that bind the same signal. Two bindings on one signal in parallel branches of one play are an error unless their priorities differ, and so is a binding that depends on itself.

## Playing

The player has no timer. Its owner calls `advance` with the time.

- `play(script, {key})` starts at `now`, returns a `ScriptHandle` and has already done everything that takes no time. With a `key` it first cancels what plays under that key.
- `advance(time)` plays up to and including a time on the player's clock. Everything on the way happens in order at its own exact moment, so a late frame loses nothing.
- After a rest, call `advance` with the present time before `play`.
- `isActive` says whether time changes anything, `isAnimating` whether every frame differs, and `nextDue` when the next thing happens. The player notifies its listeners when these change, so a ticker can stop and start.

A handle has a `status`, a `done` future that never throws, and `cancel`, `pause` and `resume`. `cancel(at: time)` is for a press with a timestamp: the player plays up to there, and what was due at that very moment does not happen anymore. What a script wrote stays after a cancel; a correction is another script.

An error in a script stops that play only. It comes out of `play` or `advance` once the step is complete, and stays on `handle.error`.

### Listening

`player.listen` tells what happens as it happens: `ScriptStarted`, `ScriptDecided` (with the values written), `ScriptMotionStarted`, `ScriptPointReached`, `ScriptCueReached`, `ScriptPaused`, `ScriptResumed`, `ScriptEnded` and `ScriptSought`. Each has its exact time `at`, an `order` for ties, the `id` of the script it happened in, and `isReplay`. A sound player can stop the sounds of a cut script with `event.isWithin(ended.id)`.

## Going back

The player records what was asked of it, what each decision chose, and when each wait was answered.

- `seek(time)` rebuilds that moment in silence. Cues at that time have happened, later ones are still to come. Nothing recorded is decided again. Subscribers of a signal hear of one change.
- Playing on from there repeats the record, and tells its cues again with `isReplay`.
- The first `play`, `cancel` or `pause` in the middle of the record drops the rest of it and starts a new course. `takeOver` does so by itself.

`park` sets the plays aside for a detour, with their phase, their bindings and the values they wrote. `resume` on the `ScriptParking` returns to that very frame. Name what must survive the detour, such as a corrected score, in `keep`. Name plays that should go on meanwhile, such as a fire, in `park(except: ...)`.

## Limits

- Only what scripts write is rebuilt by a seek. Change a signal that scripts also write with an `act`, not with `signals.set`.
- A `waitUntil` sees a tween's value when the player advances. Use `at` for an exact moment.
- The record is in memory and is not saved. It grows with every decision, and seeking back replays it from the start.
- The functions in `bind` and `waitUntil` have to be pure.
