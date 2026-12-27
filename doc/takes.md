# Takes: recording a performance

A **take** is one performance of a talk as it was given: every stage shown,
in the order and for the time it was, with the detours, the skipped marks and
the answers that were accepted. Studio plays it back with the talk's own
slides, and edits it without changing the recording.

Nothing is recorded until the presenter asks for it.

## Recording one

1. Open Studio (S) and choose **Takes**, then **Record a performance**. The
   talk goes on from the stage at Studio's playhead.
2. Present as always. The dock shows a red **Rec** button while the take
   runs; pressing it stops and saves.
3. Press S again: the take is saved and Studio opens it. Leaving the talk or
   the app saves it too.

Takes are only recorded where Studio opens: a launcher on a desktop, run from
a talks folder.

## Playing and editing it

The timeline shows the visits in the order they were performed. A visit is
one stay at a stage, so coming back to a stage is a visit of its own. A
detour is drawn lower, and the visit it left goes on after it from where it
was. The marks below are outcomes, such as an award and its correction.

| Key | Action |
| --- | --- |
| Space | Play or stop |
| Left, Right | A frame back or on |
| Shift + Left, Shift + Right | The visit before or after |
| Home, End | The start or the end |
| I, O | Start or end the take at the playhead |
| Delete | Leave the selected visit or outcome out |
| Z, Shift + Z | Undo, redo |
| Escape | Clear the selection, then back to the talk |

Scrubbing shows the picture and the scores of a moment and does nothing else.
Playing gives each recorded moment once. Neither touches the live scores.

Edits are saved at once, in a file beside the recording:

- **Trim** the take, **cut** a visit, or give a visit another **length**. The
  motion of the visit follows; sounds start with their cues and keep their
  speed.
- **Move** an outcome or leave it out.
- Choose **Outcomes** to search by recipient or question, even when several
  marks coincide. Select a result and choose **Edit outcome**. Change an
  award's recipient and points together, or change fields exposed by the
  deck in `PresenterInterface.outcomeFields`. The preview shows the draft
  immediately when the talk still matches its archive. A changed talk
  draws the revised picture after **Apply**. A quiz also shows the affected totals and warns if the
  recipient would be credited twice for one answer. A later correction
  follows the edited award. **Apply** saves one undoable edit. **Cancel**
  discards the draft. The restore button returns a field to its recorded
  value.
- **Conflicts** are asked about, not guessed: an award in a visit that is cut,
  or a correction that would come before what it corrects. Each has buttons
  for the ways out.
- When someone else saved edits of the same take in between, theirs are
  shown, and your last change can be made again on top.

The inspector shows each value as it was performed and as it is now.

## Where takes are kept

In the settings folder of the user, under `takes/<talks folder>/<talk>/<take>`,
never in the talks folder or in `studio.db`:

- `take.jsonl`: the recording. It only grows, in batches of about a second
  that each end in a checksum. After a crash everything up to the last whole
  batch reads back, and the take is listed as not whole.
- `edits.json`: the edits, with a revision.
- `media/`: the exact speech, music, ambience and effects chosen during
  the performance, including prepared pitches.
- `source/`: the local Dart packages and declared assets used by the deck,
  package resolution, locked dependency versions and the pinned Flutter
  version. The archive has a hash manifest and is verified before use.

A take that was made with another version of the format is refused with a
message. Records that contradict each other are left out and told. The list
in Studio removes a take for good.

## Sharing one

**Share** writes a JSON file that holds only the numbers of the slides and
stages, the edited times, and when outcomes happened. The title and each field
of a result go along only when the editor ticks them. Saving is blocked while
the take has conflicts or damage, or when an approved text gives away
something private, such as a player in the title.

## Exporting a film

Choose **Export film** on the open take. Set a destination, theme, frame
rate and audio tracks. Studio renders the saved edits locally with ffmpeg
as an MP4 or a lossless MKV. The film shows the audience view, including
quiz results and replayable interactions. Check visible names and voices
before sharing it. The field approvals for **Share** apply only to JSON.

From a talks folder, give the recording directory containing `take.jsonl`
and, if edited, `edits.json`.

```sh
presentor deck film launch --take /path/to/recording --output performance.mp4
```

`--range 2s..12s` selects time after cuts and retiming. `--audio none`
produces a silent version. Studio also passes `--take-revision` so a later
edit cannot silently change the movie. Resolve edit conflicts before
exporting. A damaged or unfinished take, a missing stage or a different
talk stops the export.

Each export starts with secrets hidden. To make a private copy, choose
**Include private content**, then **Export private film**. This can uncover
pictures and answers even if they were hidden during the performance. It
also includes protected speech from the selected recorded tracks. The
preview stays locked. From the command line, specify `--reveal` together
with the saved `--take-revision` and an explicit `--output` file. Private
take films cannot also write preview pictures with `--frames`.

For a locked film, `--frames /path/to/pictures` also writes a JPEG of each
frame. Studio uses this to preview archived slides. The pictures can
contain anything visible in the locked audience view.

## Recording an interaction's state

Give the data of an interaction stable names. Put `TakeSignals` around the
presentation in `Deck.builder`.

```dart
builder: (_, child) => TakeSignals(
  saved: [
    SavedSignal("download.progress", progress),
    SavedSignal("download.phase", phase),
    SavedSignal("download.history", history, codec: historyCodec),
  ],
  child: child,
),
```

Import `package:presentor/recovery.dart` for these versioned codecs. A take
captures the displayed value, including a scoped binding. Recovery saves the
underlying value. The recorder writes changed keys after each frame of
changes and stores starting values in the manifest. Pending samples are
flushed when recording stops. Simulations record their resolved state instead
of repeating a calculation or contacting a service during replay.

`TakeSlide` applies those values after reconstructing the authored stage on
its own signals. It ignores input. It never writes to the live presentation
or recovery files. A key the current talk no longer declares, or a codec
version it cannot read, produces a compatibility error.

## Recording more from code

`package:presentor/takes.dart` holds the recorder. Studio records stages, cues
and quiz awards by itself. An app adds what else its talk decides:

```dart
final id = recorder.accept(
  operation: "prize.draw@1",
  result: {"prize": 3},
  delivery: request.id,
);
recorder.accept(
  operation: "prize.correct@1",
  result: const {},
  corrects: id,
);
```

- Tell only what **was accepted**, after it was. A second call with the same
  `delivery` records nothing and gives the first id.
- `cancel` says that what an outcome started was stopped. The outcome holds.
- `liveOnly` names something a replay cannot show, such as a camera.
- `TakeRecorderScope.maybeOf(context)` gives the recorder, or null while
  nothing is recorded.

A `TakeSource` does this for something that lives as long as the talk.
`TakeScores` is the one for awards. `TakeScripts` is the one for a
`ScriptPlayer`: signals have no lasting names, so its `describe` says what a
decision means. Pass sources to `TakeRecorder.follow` in your own app.
For a recording started in Studio, wrap the presentation in `Deck.builder`.
This example records just the prize number when a live script awards one.

```dart
builder: (context, child) => TakeSources(
  create: (show) => [
    TakeScripts(
      show.scripts,
      describe: (decision) => decision.writes.containsKey(prize)
          ? (
              operation: "prize.draw@1",
              result: {"prize": decision.writes[prize]},
              motion: null,
            )
          : null,
    ),
  ],
  child: child,
),
```

Studio creates these sources only while recording. A rebuild keeps them
attached. Stopping the recording detaches them. A custom result appears
in the timeline. `ReplaceOutcome` changes its fields in an edit branch while
retaining the result that was performed. Registered `TakeSignals` reproduce
the corresponding custom picture. The optional quiz extension supplies
sampled scores and celebrations. A trim can start in the middle of several
celebrations. The portrait
index and length come from the recording. A correction removes the award and
stops its celebration. Cancelling just the celebration keeps the award,
even when the take is trimmed to start after the cancellation.

## Recorded audio

New recordings observe the actual audio output after choosing a source and
pitch. Each start stores its hash, trim, source offset, gain and fades.
Pauses, returns, volume changes and cancellations are recorded as well.
The selected music, ambience, speech and effect sources are copied next to
the take, with their prepared pitch shifts and stretches. Changing the
sound library does not choose another recording for that performance.

Studio and film resolve these requests through `ResolvedTake.recordedSound`.
A trim joins the original sample, including inside a loop or release fade.
Retiming changes cue placement and preserves source rate. Missing or changed
pinned files are reported as take damage. The output record stores requested
samples and envelopes. A hardware underrun or an unplugged speaker is
outside that record.

Private speech is marked in the recording and stays silent in locked Studio
previews and public films. Pinning a source does not make it public.

## Keeping the original definition

New takes archive local source and visual assets as well as audio. Film
export compiles the archived launcher and packages, so editing the current
deck cannot change its recorded appearance. The take closes only after the
source archive and media copies have finished. Missing or altered archived
files are reported as damage.

Studio uses the running slides while they match the archive. When they
change, Studio compiles the saved version and draws ten seconds at a time
at 15 frames per second. Playback waits for the pictures and prepares the
next stretch ahead. The first stretch can take a minute or more. Saving
an edit redraws the preview. Studio keeps the pictures under `preview/`
beside the take while it is open. An interrupted session can leave them
there. Treat the whole take folder as private.

Archived previews and films require ffmpeg, the recorded Flutter release
and the versions of hosted packages in the recorded lockfile, available
in the local package cache. A new take includes the selected deck and
its local dependencies. Keep a copy of the complete folder when moving it.

## What a replay does not have

- **Older recordings** without the device mix use the saved clips and
  recorded cues. Picks come from the current library. Such recordings lack
  live script effects, music beds and ambience. New recordings use their
  saved audio events and local copies of the sounds.
- The laser, drawings, and widgets that run on a ticker of their own.
- A take without a source archive depends on the slides installed today.
  Studio warns when a stage is missing. A film requires every recorded stage.
- Movies on disk and clips without a script clock show posters. Films sample
  synchronized bundled clips. The recorded mix includes sound lanes, so put
  sound there when it should accompany a moving picture.
