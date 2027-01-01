# Music and ambience

A bell happens; a fire burns. Presentor has a way for each:

- **A sound that happens** starts once at a moment of a slide. Place it on a stage, a beat or a mark in the studio, or name its kind on the beat ([guide.md](guide.md)).
- **A sound that is there for a while** is a value: a lane of the talk holds a bed, for as long as you leave it there. This page is about those.

## Repeated effects

List the same track you cue in `Deck.scriptEffects`. A script can use
`cue(bell)` or a question can use `landing: cue(bell)`.

```dart
const bell = SoundTrack(
  "bell",
  pitchSpread: 30,
  alternatives: ["felt", "glass"],
);
```

The first hit plays the original. Each subsequent hit takes the next
recording and pitch in order. With these settings the five pitches are
0, 15, −15, 30 and −30 cents. The three recordings cycle independently.
Use either option alone when that is enough. A tuned sequence may need
its exact notes. Keep the default pitch in that case.

`presentor doctor` flags frequent identical effects in the timeline and
direct landing cues that can repeat during scoring. Rehearse live input
too, especially scripts whose choices depend on a presenter action.

## Lanes hold beds

`SoundLane.voice` plays a recording through the Voice mixer and preserves
the mastered recording level. A private bed joins its
clock when the host reveals secrets and falls silent immediately on relock.

```dart
final spoken = SoundBed.once(
  const SoundTrack("voice"),
  fade: Duration.zero,
  secret: true,
  syncTo: (signals) => signals.read(elapsed).seconds,
);
```

Set the voice lane to the bed at the beginning of the passage and clear it
at its authored end. The passage remains bounded if loading fails. Studio
and film mixes exclude private beds until explicitly authorized. A film
requires `--reveal` and its Voice channel. A music bed whose gain already
follows the words can use `underVoice: 1` to preserve its authored balance.

`SoundLane.music` and `SoundLane.ambience` are signals. Set them where the talk changes, as you set any other signal:

```dart
final fire = SoundBed.loop(const SoundTrack("fire"), overlap: 1.seconds);
final carols = SoundBed.shuffle(const [
  SoundTrack("bells"),
  SoundTrack("snow"),
  SoundTrack("choir"),
], seed: 7, overlap: 2.seconds);

yield ref.stage("arrive", (ref) sync* {
  ref
    ..set(SoundLane.ambience, fire)
    ..set(SoundLane.music, carols);
});

yield ref.stage("finale", (ref) sync* {
  ref.set(SoundLane.music, SoundBed.once(const SoundTrack("song")));
});
```

The fire burns on under the song because the lanes are independent. Setting a lane to `null` lets it fall silent. A lane keeps its bed on the next slide.

Back follows the music and ambience of the stage on screen. A shared bed keeps playing. A different bed takes over with its usual fade, even if the previous fade is still running. Speech and effects pause with the live visit. Press R to resume it. Moving forward during review plays the effects of the movements you see. Skipping a movement or jumping to its end stays quiet.

A music bed takes precedence over Studio music. While the bed plays,
Studio changes still select the track to hear once the bed ends. A jump
or review selects the track for the destination. Returning to the live
visit restores its pending changes. A cancelled script loses its voices even when they are paused
during review.

## Testing playback

In a launcher test, import `package:presentor_launcher/testing.dart` and use the test clock.

```dart
final probe = SoundProbe(deck, tester.binding.clock.now,
    library: SoundProbe.readLibrary("../sounds"));
addTearDown(probe.dispose);
probe.show.previousStage();
probe.tick();
await tester.pump(500.ms);
final music = probe.beds(LiveSoundPart.music).toList();
```

Check the gains during a fade and the names of the tracks that remain after it. `probe.clips` records the name, pitch in cents, channel and start of individual effects and voices. Use `probe.walk` with a seed and step count to mix Back, Next, jumps, restarts, returns and mixer changes. Its `advance` callback moves the clock and ticks the presentation. Its `check` callback receives the step number and recent actions. A failure includes the seed so the same sequence can be replayed.

These checks exercise the live player without opening a window, decoding audio or waiting for the real duration of a song.

A rule can choose the music as well:

```dart
ref.derive(
  SoundLane.music,
  (signals) => signals.read(score) >= 10 ? victory : quiz,
);
```

## Beds

| Bed | Plays |
| --- | --- |
| `SoundBed.loop(track)` | One sound, again and again |
| `SoundBed.once(track)` | One sound, then silence |
| `SoundBed.playlist(tracks)` | Every track in order, then again |
| `SoundBed.shuffle(tracks, seed: 7)` | Every track once before any comes again, in an order the seed decides, never one twice in a row |
| `SoundBed.stems(tracks)` | All tracks at once, from one sample on |

- **`syncTo`** on `SoundBed.once` supplies the elapsed time of a paired recording when the live player joins it. Use the same clock for both. It is read on entry and return, without seeking continuously during playback.
- **`fade`** is how long the bed takes over from what played before, one second by default. Everything on the lane fades together from the level it has, so a change of mind halfway neither jumps nor dips.
- **`overlap`** lets each round fade into the next, for songs that should cross, or for a loop whose end does not run into its start.
- **`returns`** says where the bed goes on when its lane comes back to it: `BedReturn.playsOn` where it would have been, `holds` where it was last heard, or `restarts` from its start. A bed that plays once restarts; the others play on.

A bed is a value. Setting a lane to the bed it holds changes nothing, however often it is made anew.

## Tracks

`SoundTrack("fire")` names a sound of the talk, or else one of the folder's sound library, by its name or its hash. It plays as loud as the studio plays music against the voice of the talk; `gain` adds decibels to that, and `from` and `to` keep a part of it.

A track whose name nobody has, or two sounds share, or whose file is not there, is left out and named in the log. A shuffle is made of what is left, so a missing song never makes the same one play twice in a row. When nothing is left the lane is silent.

## Music that follows the talk

Give a track a `level`, a signal from 0 to 1, and it is followed as it plays:

```dart
final intensity = Signal.constant(0.0, debugLabel: "intensity");

final quiz = SoundBed.stems([
  const SoundTrack("calm"),
  SoundTrack("tense", level: intensity),
]);

yield intensity.tween(1.0, 2.seconds);
```

The stems of one bed start on the same sample and stay there; only how loud each is changes. Export them equally long. When a stem is missing, the first that is there takes over its level.

## While presenting

- **Switches**: the music lane follows the music switch (U), and the ambience the effects switch (E). A lane that is switched off keeps its place.
- **Voice**: a recorded voice turns the music lane down to a quarter while it speaks. The ambience stays as it is. Live, the music starts to make room as the voice starts; the studio's timeline and a film know when the voice comes and are down by its first word.
- **Studio music**: while the music lane holds a bed, that plays instead of the music clips of the studio, also when none of its tracks can play. The piece that sounded fades out over its own handover. Once the lane is empty again, the piece that belongs there by then starts over from its beginning.
- **Loading**: a bed takes over once its files are loaded. Until then what played before plays on.

## In the studio and in a film

Playing the timeline in the studio, scrubbing it and trying a sound with the slide all play the beds, and `presentor deck film` mixes them. Both take what the lanes hold from the play of the talk that the timeline is made of, so they hear the same:

- **Seeking** gives every bed the place and the level it has there, also inside a fade, a shuffle or a voice.
- **Studio music** fades out as a bed comes and starts over after it, as it does live.
- **Tracks to hear**: the Music monitor of the studio and `--audio music` of a film turn the music lane on and off with the music clips, and the Sounds monitor and `--audio sounds` the ambience. Without the voice the music does not make room for it.
- **Missing sounds**: the studio says once which tracks cannot play, and looks for their files again on the next play. A film with sound names them in its report.

What to know:

- The timeline does not draw beds, so they can be heard there and not seen or edited.
- Only what the scripts of the slides set counts. A lane set by something outside them, such as a widget or a phone in the audience, is heard live only.
- A take that plays in the studio plays its clips without beds.
- When a bed ends live, the piece that plays is the one its stage ends with. In the studio and in a film, a piece placed later in that same stage waits for its own moment.

## An app or a test of your own

- **`LiveBedOutput`** in the launcher plays files on a clock. `SoloudStudioAudio` is one; a test gives a fake with a clock of its own (`packages/presentor_launcher/test/live_beds_test.dart`).
- **`SoundDesk`** turns what lanes are given into what is heard: `desk.lanes.mixFrom(from, until: until)` gives every file that sounds in that stretch, where in it, and its level throughout. Asking for an earlier stretch gives what was heard then, also inside a fade that was interrupted.
- **`TalkBeds`** plays the lanes of a whole talk at once, from `Playthrough.laneMoments`: `mixFrom` gives any stretch of it, and `beside` the clips of the studio as they play next to the beds.
