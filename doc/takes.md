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

A take that was made with another version of the format is refused with a
message. Records that contradict each other are left out and told. The list
in Studio removes a take for good.

## Sharing one

**Share** writes a JSON file that holds only the numbers of the slides and
stages, the edited times, and when outcomes happened. The title and each field
of a result go along only when the editor ticks them. Saving is blocked while
the take has conflicts or damage, or when an approved text gives away
something private, such as a player in the title.

The file is a description, not a film. Rendering a take to a video is not
there yet.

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
in the timeline. Quiz scores and their celebrations have built-in visual
replay. A trim can start in the middle of several celebrations. The portrait
index and length come from the recording. A correction removes the award and
stops its celebration. Cancelling just the celebration keeps the award,
even when the take is trimmed to start after the cancellation.

## What a replay does not have

- **Live sound** as the device played it. The sound is placed again on the
  recorded cues, with the clips of then. Music may go on across a detour.
  Live script effects and the music and ambience beds are absent.
- **Library picks** come from the library of today. A take warns when sounds
  of then are gone.
- The laser, drawings, and widgets that run on a ticker of their own.
- **Changed slides**: a take plays the slides of today. A stage that is gone
  is blank, with a warning.
