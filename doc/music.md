# Music, ambience and speech

Choose a [clip](studio.md) for a sound you want to place on the timeline. Use a **bed** for sound that follows the state of the talk. A bed stays on its lane across slides until you replace or clear it. A cue plays once.

## Start and stop music

The [Quiz night](quiz.md#quiz-night) setup adds the included `round` loop to your library. This slide starts the music on the first click and fades it out on the next. Give the audience some time to think.

```dart
import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";

class Puzzle extends Slide {
  @override
  String get id => "puzzle";

  @override
  Widget build(BuildContext context) => Center(
    child: Text("What comes next?", style: context.slide.title),
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("think", (ref) sync* {
      ref.say("Look for the pattern.");
      ref.plan(10.seconds);
      ref.set(SoundLane.music, SoundBed.loop(const SoundTrack("round")));
    });
    yield ref.stage("discuss", (ref) sync* {
      ref.set(SoundLane.music, null);
      ref.say("How did you decide?");
    });
  }
}
```

Enable sound with **A**. **U** controls music. **E** controls effects and `SoundLane.ambience`. **V** controls voice. A muted lane keeps its place. A voice normally reduces music to a quarter. Ambience keeps its level.

## Choose a bed

| Constructor | Use |
| --- | --- |
| `SoundBed.once(track)` | One song or a spoken passage |
| `SoundBed.loop(track)` | A continuous background |
| `SoundBed.playlist(tracks)` | Repeat the list in order |
| `SoundBed.shuffle(tracks, seed: 7)` | Play each once before repeating, with a reproducible order |
| `SoundBed.stems(tracks)` | Start equal length layers on the same sample |

`SoundTrack` looks up a name or hash in the talk, then the shared library. Check the log for missing or ambiguous names. Trim with `from` and `to`, change dB with `gain` or give a track a `level` signal from zero to one.

```dart
import "package:presentor/presentor.dart";

final intensity = Signal.constant(0.0);
final score = SoundBed.stems([
  const SoundTrack("calm"),
  SoundTrack("tense", level: intensity),
]);

Script buildTension() => intensity(1.0, 2.seconds);
```

Set `SoundLane.music` to `score` before playing `buildTension()`. The two recordings stay in sync as the second rises.

* `fade` controls the handover from the previous bed. `overlap` lets adjacent songs or loop ends cross.
* `returns` takes `BedReturn.playsOn`, `BedReturn.holds` or `BedReturn.restarts`. The first rejoins where the bed would be now, the second resumes where you left and the third starts over.
* Back follows the bed of the stage in view. An unchanged bed keeps playing. A music bed takes priority over Studio music. Clearing it lets the current Studio piece start again.

## Private speech

Put protected speech on the voice lane. Give it the clock of the matching scene so a reveal joins the recording at the right moment. Clear the lane at the end even if audio failed to load.

```dart
import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";

final elapsed = Signal.constant(Duration.zero);
final answer = SoundBed.once(
  const SoundTrack("answer"),
  secret: true,
  fade: Duration.zero,
  syncTo: (signals) => signals.read(elapsed),
);

Iterable<Script> speak(AnimationRef ref) sync* {
  yield ref.stage("explain", (ref) sync* {
    ref.set(SoundLane.voice, answer);
    yield elapsed(
      4.seconds,
      4.seconds,
      from: Duration.zero,
      curve: Curves.linear,
      builder: (start, end) => ClosureTween(
        begin: start,
        end: end,
        closure: (t) => start + (end - start) * t,
      ),
    );
    ref.set(SoundLane.voice, null);
  });
}
```

Use a linear curve for a real time clock. Locking secrets silences the bed immediately. Locked previews and public films omit private speech. A private film needs explicit permission, `--reveal` and the voice track. [Recorded performances require more settings](takes.md#private-film).

## Repeated effects

Use `cue(const SoundTrack("bell", pitchSpread: 30, alternatives: ["felt", "glass"]))` for repeated hits. Recordings cycle. Pitch changes within 30 cents. Leave tuned notes at their original pitch. The launcher discovers slide cues as it plays through. Declare [live effects](standalone.md) that only a control can reach.

## Check the mix

Studio shows beds from code as hatched strips. Select one to inspect its level or open the source. Edit it in code. The timeline and film follow the scripted lanes. Use a [performance](takes.md) to keep changes made live. New recordings include fades during review.

For a launcher test use `SoundProbe` from `package:presentor_launcher/testing.dart`. Supply the test clock, call `tick` after moves and inspect `beds` and `clips`. Try a return in the middle of a fade. Listen through the real speakers before the show.
