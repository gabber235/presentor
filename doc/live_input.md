# Take live input

Use `add` for a local button. Use `send` when the same message might arrive twice. This example counts **three** votes. A retry supplies the same id, value and round. The two local presses count separately.

```dart
import "package:presentor/live_input.dart";
import "package:presentor/presentor.dart";

void main() {
  final tally = Signal.constant(0);
  final signals = Signals();
  final player = ScriptPlayer(signals);
  final votes = LiveInput<int>(
    player: player,
    scope: "round 3",
    script: (vote) => act((tx) {
      tx.update(tally, (total) => total + vote);
      return nothing;
    }),
  );

  const vote = 1;
  final first = votes.send(const LiveEvent("v1", vote, scope: "round 3"));
  final retry = votes.send(const LiveEvent("v1", vote, scope: "round 3"));
  assert(first is LiveAccepted);
  assert(retry is LiveDuplicate);
  votes.add(vote);
  votes.add(vote);
  assert(signals.read(tally) == 3);
  votes.dispose();
  player.dispose();
}
```

In a talk use `presentor.scripts`. For a stream pass a `Stream<LiveEvent<int>>` to `votes.listen`. Handle receipts with `onReceipt`. Authenticate senders and limit message rates before that boundary. A talk supplies its own transport.

| Receipt | What to do |
| --- | --- |
| `LiveAccepted` | Keep the handle if you may cancel the script. |
| `LiveDuplicate` | Acknowledge the original. |
| `LiveRefused` | Check `otherScope`, conflicting values for one id, an invalid value or a closed round. A refused id is free to retry if it was never accepted. |
| `LiveFailed` | Inspect the error. A retry cannot undo a partial effect. |

Give message values a meaningful `==`. Validate with `refuse` and check changing conditions again inside `act`. A new input forgets old ids. Make one per round. Dispose it to stop listening. Accepted scripts continue.

## Make a drawing pressable

Use `SlideButton` from `package:presentor/presentor.dart`. Give it at least 48 by 48 logical pixels and a label that says what a press does.

```dart
import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";

Widget openPhoto(Widget photo, VoidCallback? open) => SlideButton(
  label: "Open the photograph",
  onTap: open,
  focusBorder: const StadiumBorder(
    side: BorderSide(color: Color(0xFFFFFFFF), width: 3),
  ),
  child: photo,
);
```

Tap or focus with Tab and press Space, Enter or numpad Enter. Each press runs the callback once. Page Up and Page Down still move the talk. Pass `null` for `onTap` to disable the button. Omit `child` for a transparent target over artwork. Put a drag gesture on the child.

## Try a running simulation

The [network lesson](https://github.com/gabber235/presentor/tree/presentor-v1.0.0/examples/simple_presentation/lib/live_network) lives in the repository. From a new directory with Flutter and a desktop toolchain run the following. Substitute `windows` or `macos` for `linux` as needed.

```sh
git clone --branch presentor-v1.0.0 --depth 1 https://github.com/gabber235/presentor.git
cd presentor
flutter pub get
cd examples/simple_presentation
flutter run -d linux -t lib/live_network.dart
```

Press **Start**. Change the speed during the slowdown. The slider and the demo use the same script key, so the latest change wins. Try **Start a video**. The app sends its event twice and starts one video. Tab to a control and use its arrows. Page Up and Page Down still move the talk. **Again** starts a new transfer.

A `LiveSimulation` remembers changes in order. At 100 units a second for five seconds and 10 for another five, 550 units have arrived. Multiplying the last rate by ten would give 100.

```dart
import "package:presentor/live_input.dart";
import "package:presentor/presentor.dart";

double transferred() {
  final link = LiveSimulation<({double rate, double total}), double>(
    initial: (rate: 100.0, total: 0.0),
    advance: (state, elapsed) => (
      rate: state.rate,
      total: state.total + state.rate * elapsed.inMicroseconds / 1000000,
    ),
    apply: (state, rate) => (rate: rate, total: state.total),
  );
  return link.record(5.seconds, 10).stateAt(10.seconds).total;
}
```

Record inputs at the simulation clock inside `act`. A `Signal<Duration>` driven by a script pauses with the live visit. Keep both that clock and the input history in [the recording](takes.md) through `TakeSignals`. A replay can then rebuild the graph without reconnecting. For a long simulation consider a larger `step` to bound memory use.
