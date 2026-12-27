# Edit a talk in Studio

Run `presentor run relay` from a talks folder on desktop. Press **S** to open Studio. The timeline pairs a picture with its voice, effects and music. Move the playhead to the part you want to hear. Use FFmpeg with ffprobe on the path.

**Record voice** records speech for a stage. To capture the route you took through the entire talk, use [Record performance](takes.md).

## Change a time

Select a stage, beat or mark. Type the time and press Enter, Tab or click elsewhere. Escape restores the previous value. If Studio cannot read it, the reason stays below the field.

| Setting | What changes |
| --- | --- |
| Stage hold | When automatic playback advances. A hold cannot cut a move short. |
| Stage speed | How quickly motion plays up to rest |
| Beat length | The duration passed to the beat body |
| Beat wait | The pause before the beat |
| Mark time | Where a named moment lands inside a beat. The motion follows it. |

For the [first slide](guide.md#your-first-slide), try these commands at the folder root.

```sh
presentor studio show relay
presentor studio set relay relay/pass hold=6s relay/pass/move length=2s
presentor studio check relay
presentor studio unset relay relay/pass:hold relay/pass/move:length
```

A stage key is `slide/stage`. Append `/beat` and then `@mark` or `@end`. In a loop a key without a round applies to every repetition. A numbered key such as `orbit#2` targets one. Copy keys from **show**. Quote keys with special characters in your shell.

A deck exposes live settings through `PresenterInterface.parameters`. For example, give this parameter to the interface and read it as a signal in a script.

```dart
import "package:presentor/presentor.dart";

final turns = StudioParameter.integer(
  "turns", "Turns", fallback: 3, min: 1, max: 8,
);
final controls = PresenterInterface(parameters: [turns]);
```

## Place or trim audio

In **Media** select a file and audition the passage. Mark the parts to reuse. Studio names them **Part 1**, **Part 2** and so on. In the export window move the preview slider to check a different moment.

The CLI copies a source into the talk. These commands use a voice file longer than three seconds. The second keeps the interval from 0.2 to 3 seconds. Listen to both ends.

```sh
presentor studio clip add relay relay/pass voice.wav track=voice
presentor studio clip set relay relay/pass in=200ms out=3s
presentor studio show relay
```

* A **voice** belongs to a stage. A second voice there replaces it. Without an explicit hold the voice sets the hold.
* **Narration** spans stages without changing holds. **Sound** is a single effect. **Music** continues until it ends or another piece takes over. A clip on `/time` belongs to the film.
* If you move looping music to Voice or Sounds, it plays one round. Music with a stop key keeps its stop.
* `offset` moves playback relative to the cue. `gain` changes loudness in dB. Set `fadein` and `fadeout` to soften edges. `fit=cut` stops at the beat, `fit=stretch` fits the beat or specified `length` and `fit=whole` plays the source interval.
* Use `presentor studio help` for the exact fields, including loops, handovers and anchors to another clip. `clip rm` removes the placement. It leaves the audio available.

## Time an effect to a landing

`presentor sounds starter` adds a small CC0 library. `presentor sounds list` shows names and credits. Add a sound kind to the moment the audience sees, such as a contact halfway through a move.

```dart
import "package:presentor/presentor.dart";

final height = Signal.constant(0.0);
final pop = SoundKind("pop");

Script bounce(AnimationRef ref) => ref.beat(
  "bounce",
  600.ms,
  (time) => height(1.0, time),
  marks: {"contact": 0.5},
  sounds: [pop.at("contact")],
);
```

Use this beat in a stage with `yield bounce(ref)`. A kind picks from its group in `sounds/library.db`. A pick is repeatable for the same beat. Use `.atEnd` for the end. Use one kind per moment. `presentor studio pin <talk> <key> <sound>` fixes a pick. `unpin` returns to the library choice.

For a question on the timeline press **M**. `presentor studio notes relay` shows the requests. `presentor studio note offer relay 1 click1` offers a starter sound for note 1. One answer is enough. Put the best first if offering alternatives. The presenter can try it against the picture and decide.

## Search and credits

Typing searches locally. Filter by tag, collection, group or track. **Library** includes **Freesound** and a place to set a key. Press **Search Freesound** to send the words. Each suggestion under **Or search for** needs its own press. Supported Macs can suggest terms locally. Other systems offer separate words.

A Linux build needs no libsecret development files. To save a key there, install `secret-tool` from `libsecret-tools` or `libsecret`. You can also launch with `FREESOUND_API_KEY` set. Keep keys out of Git. Check the provider terms and each recording's licence. Keep the author, source and licence with a library recording. Review `sounds/CREDITS.md` before sharing.

## Save and recover

Studio writes `studio.db` in the talk folder. One writer at a time locks the file, checks the current values and writes changes that still apply.

* **Not saved** means someone changed the same value. Read the new value before trying again. In **Behavior**, choose **Keep that** or **Use mine** for each conflict.
* An unsaved note stays in its field. When tagging a batch, check the files still selected if a save fails.

Keep the database, library, credits and audio together. Run `presentor setup sync` once per trusted clone for Git merges and LFS. On Windows close the launcher before Git replaces an open database.

* Use `presentor studio check relay` to locate missing files, unused settings and merge conflicts. Run the printed resolution command after checking which value to keep.
* Another program may be saving the file. Studio waits up to five seconds and retries a locked file automatically. Let the other save finish.
* For a damaged file Studio offers **Restore the copy** with a date, or **Start a new file** if no copy exists. The damaged original stays under `build/studio_backup/`.
* `presentor sounds prune` and `presentor studio sound prune relay` list candidates. Inspect the list before adding `--yes` to remove files. Pruning checks again before deleting. A file now in use stays. Resolve unreadable or conflicting clips and notes first. Preserve sounds referenced only by live controls through [explicit declarations](standalone.md).

## Make a film

Run `presentor deck film relay --captions --output relay.mp4`. Use `.mkv` for lossless frames. Add `--range 2s..6s` to inspect a transition or `--audio none` for silence. Check the film and the SRT and VTT captions. Secret notes stay out of captions. Films use the day of export, performance films the recorded day. Stills and golden tests use a fixed day.

See [music](music.md) for private speech and [performances](takes.md) for replay and private export.
