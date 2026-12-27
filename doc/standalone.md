# Standalone apps

`presentor build <talk> [platform]` makes an app that opens straight into one talk, to hand to someone or to keep as a backup. On macOS, Linux and Windows it plays the sound of the studio as the launcher does, on a machine without the talks folder, Flutter, ffmpeg or a network. Without a talk it builds the launcher with every talk.

```sh
presentor build starlink          # for this computer
presentor build starlink windows  # on Windows
```

The app is copied to `build/apps/<talk>/<platform>`.

## What is in the app

- **The talk and what it depends on.** The app is built from a copy of the launcher in `build/standalone/<talk>` that depends on that talk alone, so no code, picture or video of another talk gets in. Assets the talk's own pubspec lists are all included, used or not.
- **Its studio settings and clips**, as data in the code. This includes the names, sources and authors of its clips, also of muted ones and ones for the film only.
- **The audio it plays live**: clips on a stage, beat or mark the talk reaches, the sounds the library picks for its beats, and what its sound lanes hold. Pitch shifts, stretches and formats the player does not read are made ready during the build.

Left out are the audio of muted clips, of clips at a fixed time (those play only in a film) and of takes and library sounds nothing plays, the studio file, the sound library's database, notes and rehearsals.

## Script effects

Declare effects in `Deck.scriptEffects`. The launcher can prepare them
before the first cue. Include sounds that only a live action can start,
such as a cheer for a right answer.

```dart
final quizDeck = Deck(
  title: "Quiz",
  slides: slides,
  scriptEffects: const [SoundTrack("cheer"), SoundTrack("buzzer")],
);
```

The build also includes effects it hears during automatic playback and
warns about undeclared names. It cannot discover every live input.
Existing `presentor: sounds:` entries in the talk's pubspec still add
files to the bundle. You only need to declare each effect once.

## When sound is missing

The build stops, and says which clip needs which file, when audio is not there or holds something else, such as a Git LFS pointer (`git lfs pull` brings the audio), and when no one sound has a name a lane, script or declaration asks for. A pick pinned to a sound the library lacks, and merge conflicts in the studio file, are warnings.

An app that lost a file afterwards logs it when it opens and plays the rest.

## Presenting with it

- **Sound starts off**, as in the launcher: A turns it on, and E, U and V choose effects, music and voice. The choice is remembered per talk on that computer, so turn it on once before the show.
- **There is no studio**: S does nothing, and the app writes nothing into the talk.
- **The web, Android and iOS** play no studio sound; the build says so.
- **Video** plays through `presentor_video`. Use `VideoClip.asset`: a `VideoClip.file` names a path on the computer that built the app. There is no video player for Linux and Windows in that package; a clip shows its poster there, and counts as ended at once.

## Before the show

Copy the app to the computer that presents, turn off its network, and run through the talk once with sound on.
