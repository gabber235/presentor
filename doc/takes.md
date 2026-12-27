# Record a performance

A performance keeps the route through your talk, including detours, timing, audio events and quiz results. Studio replays that route with the slides. To record your spoken words for one stage, use **Record voice** in [Studio](studio.md).

## Start and stop

1. Open a desktop talk with `presentor run`. Press **S** and move to the starting stage.
2. Open **Performances** and choose **Record performance**. The talk resumes at the playhead.
3. Look for **Rec** and the elapsed time beside the presenter clock or in the corner on a single screen. Stop there or in the dock if you hid the indicator.
4. Return to Studio. Wait for the archive to finish. Play the start and end before editing.

While the list says **being recorded**, other windows cannot open, edit or remove that recording. If the recording stops unexpectedly, the list updates automatically. Open the recording to check what reached the last save.

If a save fails, the performance stays in memory. Free space and choose **Try again**. **Go on without it** gives up the unsaved part. Closing the window waits for that choice.

## Edit the replay

Each visit is time spent on one stage. Returning to the same stage creates another visit. Outcomes include awards and their corrections. Scrubbing shows the recorded scores without changing the live game.

| Key | Action |
| --- | --- |
| Space | Play or stop |
| Left, Right | Move one frame |
| Shift + Left, Shift + Right | Move one visit |
| Home, End | Start or end |
| I, O | Trim the start or end at the playhead |
| Delete | Leave out this visit or outcome |
| Z, Shift + Z | Undo or redo |
| Escape | Clear selection, then return to the talk |

Change a visit's length to retime motion. Sounds move with their cues and keep their playback rate. In **Outcomes**, search by recipient or question. **Edit outcome** lets you change a player's award and points together. The later correction follows it. **Apply** saves one undoable edit. Check the totals and resolve conflicts before exporting.

Studio saves edits separately. A failed save offers **Try again** or **Discard them**. If another window saved first, compare changes before choosing **Add mine to theirs**, **Use mine instead** or **Keep theirs**. Editing, undo and redo pause until you choose.

## Export a film

Choose **Export film**. Select the destination, theme, frame rate and audio. If Studio says **Could not open the folder**, the film is saved. Open the displayed path yourself. For the CLI use the folder containing `take.jsonl` and any `edits.json`.

```sh
presentor deck film relay --take path/to/recording --output performance.mp4
```

`--range 2s..12s` uses the edited time. `--audio none` produces a silent film. Check visible names, scores and voices before sharing. Missing stages, damage, an unfinished recording or the wrong talk can stop an export.

## Private film

Keep the default locked unless the owner explicitly requests a private copy. **Include private content** and **Export private film** can reveal pictures and answers even if they were hidden during the show. Selected tracks can include protected speech. The preview stays locked.

From the CLI, supply **all three** of `--reveal`, `--take-revision` with the actual saved edit revision, and an explicit `--output` path. The example below assumes revision 3 and a private destination.

```sh
presentor deck film relay --take path/to/recording --take-revision 3 --reveal --output private.mp4
```

`--frames` is forbidden for a private film. Even locked frame exports contain the visible audience picture.

## Keep the recording

The first recording creates `.presentor/performances_key` in the talks folder. Keep it in version control. It lets another clone or a moved folder find the performances **on the same computer**. It does not carry the recordings.

The local data directory contains `takes/<folder key>/<talk>/<recording>`. The hidden `.files` folder beside the recordings stores matching files once for all performances of that talk. Back up the entire talk directory, including hidden files.

* macOS uses `~/Library/Application Support/Presentor`.
* Windows uses `%APPDATA%\Presentor`.
* Linux uses `$XDG_DATA_HOME/presentor` or `~/.local/share/presentor`.

The archive contains code, assets, audio at the recorded levels, dependency versions and the Flutter version. It includes local packages outside the talks folder and their assets. Treat it as [private executable code](../SECURITY.md). The list shows how much space it uses. Removing a recording there is permanent.

Studio uses the running slides while they match. After a change, including adding or removing a file, it builds the saved version for preview. If a picture fails, fix the reported problem and choose **Retry**. Keep the recorded Flutter SDK, cached packages and FFmpeg available. A damaged recording can still contain complete batches up to the last good checksum.

## Record an interaction

Pass a builder like this to `Deck.builder`. Keep signal names stable. Use a versioned [codec](recovery.md) for complex state.

```dart
import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";
import "package:presentor/recovery.dart";
import "package:presentor/takes.dart";

final progress = Signal.constant(0.0);

Widget recordProgress(BuildContext context, Widget child) => TakeSignals(
  saved: [SavedSignal("download.progress", progress)],
  child: child,
);
```

The recorder samples the displayed value, including bindings. Recovery stores the underlying value. Replay reconstructs the picture without calling a service or writing to the live talk. A missing key or incompatible codec can prevent playback.

## Record a decision

Studio records normal stages, cues and quiz outcomes. For custom results call `TakeRecorderScope.maybeOf(context)` to find the active recorder. Give it only accepted decisions, after they happen.

```dart
import "package:presentor/takes.dart";

String drawn(TakeRecorder recorder, String requestId) => recorder.accept(
  operation: "prize.draw@1",
  result: {"prize": 3},
  delivery: requestId,
);

void correct(TakeRecorder recorder, String id) {
  recorder.accept(
    operation: "prize.correct@1",
    result: const {},
    corrects: id,
  );
}
```

A repeated delivery returns the first id. `cancel` stops a reaction while keeping the result. For a live script, wrap the presentation in `TakeSources` and give `TakeScripts` a `describe` callback that maps decision writes to operations. Expose editable fields through `PresenterInterface.outcomeFields`. Record the corresponding picture with `TakeSignals`.

## What replay misses

Laser and pen strokes, independent widget tickers and physical speaker faults are outside the recording. A local video file uses its poster. A bundled [clip](video.md) with `length` or `syncTo` can supply frames. Use a sound lane for audio needed in the mix.

New performances keep the chosen files, pitch, trims, level changes and fades on return. Older recordings without the device mix rely on saved clips and cues. They can miss live effects, music beds or ambience. Protected speech stays silent in locked previews and public exports.
