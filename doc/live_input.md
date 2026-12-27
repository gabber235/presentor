# Live input

`package:presentor/live_input.dart` brings what happens during a talk into its scripts: a slider the presenter drags, a button, or votes that arrive over a stream. It has two parts that work together or alone.

- **`LiveInput`** turns each message that counts into one script on `presentor.scripts`.
- **`LiveSimulation`** keeps a state that depends on everything that happened before, such as the bytes a link delivered while its speed changed.

## Try it

```sh
cd examples/simple_presentation
flutter run -d macos -t lib/live_network.dart
```

A file of 50 MB has 20 seconds to arrive. Press next to start. After five seconds the script slows the link down, and left alone the file does not make it.

- **Drag the slider** during the slowdown. The script lets go and your speed holds.
- **Press Start a video**. It takes a share of the link for five seconds. Each press sends its message twice, and one video starts.
- **Go back while it runs**, then press next. The transfer waited for you.
- **Press next** for the graph. It shows your transfer against the planned one.
- **Press Again** for a new transfer.

The data is made up, and the example uses no network.

## Taking input

```dart
final votes = LiveInput<Vote>(
  player: presentor.scripts,
  scope: "round 3",
  refuse: (vote, read) =>
      read(options).contains(vote.option) ? null : "No such option",
  script: (vote) => act((tx) {
    tx.update(tally, (tally) => tally.plus(vote));
    return nothing;
  }),
);

votes.add(vote); // from a button in this app
votes.listen(service.messages.map(decodeVote)); // from outside
votes.dispose(); // the round is over
```

| Message | What happens |
| --- | --- |
| A new id | It plays, and the receipt has its handle (`LiveAccepted`). |
| The same id and value again | Nothing plays (`LiveDuplicate`). |
| The same id with another value | Refused as a `conflict`. |
| Another scope, such as an earlier round | Refused as `otherScope`. |
| `refuse` gives a reason | Refused as `invalid`. The sender may try again with the same id. |
| After `dispose` | Refused as `closed`. |
| Its script throws | Reported, with a `LiveFailed` receipt. A retry does not play it again, since part of it may have happened. |

The sender chooses the id and keeps it when it retries. Two equal votes are two messages, so they need two ids. Values are compared with `==`, so give a message class one.

Make a new `LiveInput` for every round. Disposing it stops the stream and leaves what was accepted playing.

**Letting input take over.** Play the scripted change and the input's script under one key. Whichever starts last cuts the other short:

```dart
Script demo() => sequence(steps).keyed("bandwidth");
final slider = LiveInput<double>(
  player: presentor.scripts,
  script: (value) => setBandwidth(value).keyed("bandwidth"),
);
```

## State that evolves

At 100 units a second for five seconds and 10 for five more, 550 units have passed. Multiplying the last speed by ten seconds gives 100. A `LiveSimulation` keeps the ordered inputs and works the state out from them:

```dart
final link = LiveSimulation<Transfer, double>(
  initial: const Transfer(rate: 100, delivered: 0),
  advance: (state, elapsed) => state.after(elapsed),
  apply: (state, rate) => state.at(rate),
);

final slowed = link.record(5.seconds, 10);
slowed.stateAt(10.seconds).delivered; // 550
```

It is a value. `stateAt` never plays it on, so drawing twice, dropping frames and drawing a graph of the past all agree. Keep it in a signal and replace it from an `act`.

**Its clock** is best a signal that a script moves, since it then stands still while the presenter looks back:

```dart
final clock = Signal.constant(Duration.zero);

Script run() => clock.tween(
  20.seconds,
  20.seconds,
  from: Duration.zero,
  curve: Curves.linear,
  builder: (begin, end) => ClosureTween(
    begin: begin,
    end: end,
    closure: (progress) => begin + (end - begin) * progress,
  ),
);

Script change(double rate) => act((tx) {
  tx.set(link, tx.read(link).record(tx.read(clock), rate));
  return nothing;
});
```

Inside an `act` the clock has the exact moment the script was due, also when the frame came late. Input from a widget counts from the last frame drawn.

## Replaying a simulation in a take

The [network example](../examples/simple_presentation/lib/live_network.dart)
wraps its deck in `TakeSignals`. It saves the transfer clock in microseconds
and the ordered inputs of the current transfer. The clock matters even when
nobody touches a control. Leaving the slide early freezes the graph at the
amount delivered by then.

On playback the example builds a fresh simulation from those inputs. It reads
the recorded clock to draw the download and the graph. It never reconnects
the input stream or starts another video. See [Takes](takes.md) for recording
and editing a performance.

## Limits

- **Ids live in memory.** After a restart of the app, or in a new `LiveInput`, an old id counts as new.
- **Nothing is buffered.** A message that is refused while the presenter looks back is gone unless its sender tries again.
- **`refuse` looks before the script plays.** When several messages can arrive at the same moment, check what matters again in the `act`.
- **Who sent it is not checked.** Authenticate and limit the rate where the messages come in.
- **A simulation keeps every step it worked out** since each input, at 50 a second by default. Give a long one a longer `step`.
- **A thumbnail or a film without a take has no live input.** Show an example until there is a live state, as the graph of the lesson does.
