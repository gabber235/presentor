# Recovery

A score should survive the app crashing in the middle of a show. Recovery saves the signals you choose whenever a script decides something about them, and gives them back the next time the talk starts. Nothing is saved unless you ask for it.

```dart
import "package:presentor/recovery.dart";
import "package:presentor/script.dart";

void main() {
  final score = Signal.constant(0, debugLabel: "score");
  final player = ScriptPlayer(Signals());
  final recovery = ScriptRecovery.restore(
    player,
    deck: "calendar_quiz",
    saved: [SavedSignal("score", score)],
    folder: userRecoveryFolder,
  );

  try {
    player.play(act((tx) {
      tx.update(score, (points) => points + 1);
      return cue("bell");
    }));
  } finally {
    recovery.dispose();
    player.dispose();
  }
}
```

Each run adds a point. Restore before the first play. In a talk keep the recovery object alive until you dispose the player. Pass `folder: null` for a rehearsal, preview or export to disable reading and saving.

## What is saved

- **A new decision** (`act`) that writes a saved signal saves all of them, as they are at that moment.
- **Seeking, repeating the record and bindings** save nothing. A binding that covers a saved signal never ends up in the file.
- **A tween** on a saved signal raises an error. Save the result and animate a separate signal.
- **A value set outside the scripts** is saved along with the next decision that writes a saved signal.

Only values come back. A celebration that was playing does not start again, and no event is told. Leave the reveal state out so every start is locked.

After a detour, keep corrections with `parking.resume(keep: recovery.signals)`. Otherwise the parked values return, and the file differs until the next decision.

This is separate from a recorded performance, which holds what happened and when.

## Names, codecs and versions

With `userRecoveryFolder` on desktop the file is `recovery/<name>_<hash>.json` under the settings folder. It uses the same [naming rule as scores](quiz.md#scores-after-a-restart), applied to the `deck` argument. Read `recovery.file` for the exact path. The default folder is null on the web and under `flutter test`.

Keep the deck name and each signal key stable when titles and labels change. Bools, numbers, strings and null need no codec. For other values supply one.

```dart
import "package:presentor/recovery.dart";
import "package:presentor/script.dart";

final namesSignal = Signal.constant(<String>[]);
final names = SavedSignal(
  "names",
  namesSignal,
  codec: SavedCodec<List<String>>(
    version: 2,
    encode: (names) => names,
    decode: (json, version) => switch (json) {
      final String line when version == 1 => line.split(","),
      final List<Object?> names => names.cast<String>().toList(),
      _ => throw const FormatException("Not a list of names"),
    },
  ),
);
```

Raise `version` when the shape changes. `decode` gets the version that was saved and throws when it cannot use it. A signal that is new to the talk keeps its own starting value. A saved value whose signal is gone stays in the file.

## When something is wrong

Listen to `recovery.problem`. When the file is damaged, newer than the talk or from another talk, none of it is restored and it is left as it was. The problem is then `isHolding`: **nothing is saved** until you call `startFresh()`, so show it to the presenter. For the button below, run `flutter pub add material_ui` in the talk package.

```dart
import "package:material_ui/material_ui.dart";
import "package:presentor/recovery.dart";

Widget warning(ScriptRecovery recovery) => ValueListenableBuilder(
  valueListenable: recovery.problem,
  builder: (context, problem, _) {
    if (problem == null) return const SizedBox.shrink();
    return TextButton(
      onPressed: problem.isHolding ? recovery.startFresh : null,
      child: Text(problem.message),
    );
  },
);
```

If another window saved first, recovery pauses before overwriting its changes. Check which values to keep. `startFresh()` sets the old file aside under a free name such as `.old` or `.old2`, then saves the present values. If the rename fails, saving stays paused. A save that fails for another reason, such as a full disk, leaves the last good file and is tried again at the next decision.

Each save replaces the file in one step, so a crash leaves the old or the new one. Two windows that save at the very same instant can still both succeed, and the last one wins. Saving happens at once, inside the decision, so save facts such as scores and not a value that is decided every frame.
