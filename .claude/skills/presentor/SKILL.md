---
name: presentor
description: Use before writing or changing any code in a Presentor slide, scene, actor or animation (any talk or Deck), before saying a slide looks, moves or times right, and when debugging how a slide renders. For planning a new talk or changing its story, use the talk skill first.
---

# Building Presentor slides

Learn the API from the Presentor guide, `doc/guide.md` in the `presentor` package (its folder is in `.dart_tool/package_config.json`; online at https://github.com/gabber235/presentor/blob/main/doc/guide.md): Getting started, Usage, Technical details. Learn it there, never by copying another talk or reading the framework's `lib/src/`. Older talks may show an older way: `animation()`, `Performer`, `Choreographer`, `yield* ref(...)` and `ref.waitFor` are gone.

## Interactive talks

Read the relevant pages in the installed package's `doc/` folder.

- Use a **signal** for a value, a **script** for an action over time and a **binding** for a rule that holds while a script plays. In `act`, read the current values, stage the writes together and return the next script. Keep file and network calls outside the decision. See `scripts.md`.
- Use `ScriptSlide` with named `ScriptStage` stops, notes and plans, or yield the same script inside a stage block, as `yield ref.named(script, "rise")` when the studio should retime it. A live button can call `presentor.scripts.play(script)`. Give independent actions distinct keys. Test rapid presses, Back and R to resume, and Shift + R to restart. See `host.md` and `live_input.md`.
- Use `PresenterInterface` for private panels, actions and shortcuts. Keep future answers covered, including in previews. See `presenter.md`.
- Make what the presenter may tune in Studio a `Knob`, such as a place, a text, a time or a number, and list it in `Slide.controls` or `Deck.controls`. Read it as a signal. Use a `StudioPanel` for several knobs that belong together, and a `KnobKind` for a value of your own. See "Controls in Studio" in the guide.
- For a quiz, import `package:presentor/quiz.dart` and add `Quiz(players: [...])` to `Deck.extensions`. A slide asks its question `with QuestionSlide` or through `withQuestion`. Use stable player and question ids and the award scripts, and check that correcting one award leaves the others playing. See `quiz.md`.
- Choose what survives a relaunch with `recovery.md`. A Studio take records a performance for replay, editing and export (`presentor film <talk> --take <folder>`). Wrap a deck whose live input changes the picture in `TakeSignals`, so a take can show it again. See `takes.md`.
- For repeated effects, try `SoundTrack("bell", pitchSpread: 30)` or supply `alternatives` with other recording names. Rehearse rapid hits and read what `presentor check` says about frequent identical effects. Keep deliberately tuned notes at their written pitch.
- See `music.md` for loops, playlists, stems and private recorded speech (`SoundLane.voice` with a `secret: true` bed). List script effects in `Deck.scriptEffects`, including sounds reached only through live input. The desktop launcher prepares these and the standalone build includes them. Use asset videos and check the app offline with sound enabled. See `standalone.md`.

## Writing slide scripts

```dart
@override
Iterable<Script> script(AnimationRef ref) sync* {
  yield ref.stage("arrive", (ref) sync* {
    ref.say("There it is.");
    yield fork(ref.loop("glow", () => glow.pulse(1.seconds)));
    yield parallel([card.enter(), title.fadeIn(400.ms)]);
    yield wait(200.ms);
    yield ref.beat("rise", 600.ms, (time) => lift.tween(1.0, time));
  });
}
```

- **`yield` waits, `fork` does not.** `yield a` plays `a` to its end; `yield fork(a)` starts it beside the rest. An endless loop always needs a `fork`, or its stage never rests. `ref.cancel(a)` stops the fork of `a`; build a new script for each copy you fork. `yield* helper(ref)` plays the steps of a helper that returns `Iterable<Script>`.
- **Compose with functions.** `parallel`, `sequence`, `stagger`, `wait`, `waitUntil`, `nextFrame` and `steps(() sync* { ... })`, or `[a, b].all()` and `a.delayed(200.ms)`. A reusable motion is a function that returns a `Script`. One that needs the `ref` extends `ContextScript` and overrides `resolve`; give such a class no field named `duration`.
- **Words and motion together.** Every step pairs one `ref.say("...")` with the change on screen that shows it. Put `ref.plan(...)` once per stage.
- **Every stage is a named block.** Write each click as `yield ref.stage("name", (ref) sync* { ... })`, its name short, in lower case and in the language of the deck, saying what the stage shows and unique in its slide. The body gets its own `ref`, in the stage's scope: make the stage's beats and loops through it. What plays after the last block, such as a slide leaving, stays outside. A script that plays anything has at least one block. Name every loop (`ref.loop("pulse", build, times: 3)`, `ref.loopScript("orbit", (ref) sync* { ... })`, `beat.repeat("bounce")`). Every slide declares its `id`: a slide class with `@override String get id => "Launch";`, a template with `id:`, unique in its deck. Names and ids may not be empty or hold `/`, `#` or `@`.
- **What flows between slides is an actor.** Make it `enter()`, move it in later slides, make it `leave`. What it keeps doing between clicks is its `behaviour`; never restart the same loop in every slide.
- **Place actors in slots, not rects.** The page keeps room with `SlotBox`; the script names the slot. Use `Place.rect` only when no page lays out room for the actor (a deck played on one stage with no pages). Never measure a rect for something a page can lay out.
- **Strike poses, not progress signals.** Declare a stage's `Pose`s once and go to one with `yield resting(900.ms)`.
- **Hand over with a wait, never a pause.** Set the actor's signals and `yield waitUntil((read) => ...)`. A behaviour that acts every frame yields `nextFrame` in each round; a round that takes no time repeats a thousand times in one frame (Presentor warns about it).
- **Never move parts that come and go by hand.** Rows of items are an `ItemList`; a part that appears and makes its neighbours glide aside sits in a `Room`. Nothing measured, nothing stored.
- **Move, never reserve.** Never leave blank room in a step for something a later step adds. Centre what is on screen now; when the new part arrives, move and shrink the others to make room. The motion is what points the eye at the new part.
- **One loud thing per step.** When a new part takes focus, earlier loops keep running but shrink and fade into the background instead of competing at full strength. Stage it: a loop starts fast and lively, then slows down and fades as the next part comes in. Never show everything at once.
- **No pill chips.** No outlined or bordered pill shaped labels. Show the state with the visual itself (an icon, colour, a filled tile in the deck's style) or plain text.
- **Show it, don't caption it.** No explanatory subtext under a visual ("15 false alarms from the tool"); if the point needs a sentence on screen, redesign the visual. Names and counts are fine.
- **Use the theme's building blocks** ("Slide design system" in the guide, and the look ingredients of `package:presentor/style.dart` such as `SkyLook`, `SkyBackground`, `TilePlanet` and `TileStars`) before drawing your own. A deck takes its colours and page background from `Deck(colors: ..., background: SlideBackground.sky)`; in a folder made by `presentor create` they come from `presentor: style:` through `talkColors` and `talkBackground`. To change the look of a folder or talk, or to check a slide against the house style, use the `style` skill.
- **Scripts are pure.** They replay from the start on every step back: no counters in fields, no `Random()` (use `random`), no `DateTime.now()`. State that must survive goes through `ref.animator.remember`.
- **Make it inspectable.** A `debugLabel` on every signal you may inspect; `Inspect(name: ...)` around parts lint should know; `canvas.inspectAs(...)` before a painted shape. Values you will tune are `Knob`s.
- **Edit files with your editing tool**, never sed or scripted string replacement.

## Look before you report

Never call a slide done from tests alone; tests passed on scenes with covered text and packets outside their rail. Use the `presentor` command line from the talks folder. Four commands look at slides:

```sh
presentor list                          # the talks
presentor list starlink                 # every stage: place, first words, motion, plan, rehearsed time
presentor list starlink 7               # all of slide 7: notes, beats, settings, values that move
presentor check starlink                # all that can be wrong, in what changed since the last check
presentor shoot starlink 7/2..4         # pictures of those stages
presentor film starlink 7 --width 640   # a film of them, with what is wrong in its motion
```

**Where** follows the talk in each of them: `7`, `7,9` or `7..9` are slides, `7/2` or `7/2..4` stages, `TcpSlide/drops` a stage or beat by key, `"head drop"` the slide with that in its title, `122.8s` or `96s..128s` a moment or stretch of the whole talk. Commands count slides and stages from 1, code from 0. Every line they print names its place both ways, `7/3 BandwidthSlide/pressure`: copy it into the next command.

**`presentor check` is the one check.** It looks at the folder, the build, settings and sounds, the layout at rest and in motion in both themes, words against their plan, and the motion: flicker, jumps, pictures that stand still. It draws only what changed, also where an earlier slide changed what a later one shows.

- **problem** is wrong: fix it. It ends the command with exit code 1, also when it was there before your change.
- **look at** may be meant that way. Look at the place it names, and say what you found.
- **not checked** names what it skipped and why. Say so in your report.
- **The picture** it names shows each changed stage as it was and as it is. Open it and look; two blank pictures are the same too.
- Run `presentor check <talk> --all` before a show.

- **Keep secrets secret.** In a deck with `secrets: true`, content in a `Secret` (photos, answers) is hidden in every picture unless you pass `--reveal`. Use `--reveal` only to check such content yourself, and never show those pictures, or describe what they reveal, to the presenter.

| To check | Run |
| --- | --- |
| What a value is at a moment | `presentor list <talk> 7/3 --at 1.3s,1.4s` |
| How it looks | `presentor shoot <talk> 7/2..4 --theme both`, then open the PNG and look at it |
| How it moves | `presentor shoot <talk> 7/3 --every 250ms`, or `presentor film <talk> 7/3`; `--after 2s` lets stages run on as when the presenter talks |
| Which setting | `presentor shoot <talk> 7/3 --try gap=4,8,12 --at 2s,6s` plays with other values without writing them, one column each. A knob goes by its name, a stage or beat by its key: `--try TcpSlide/drops:hold=6s` |
| A new scene | `presentor shoot burst.dart`; see "Sketch in Dart, not HTML" |
| The whole loop of a deck with autoplay | `presentor film <talk> --theme dark --output tour-dark.mp4`: one loop as autoplay plays it, every frame piped to ffmpeg (needed on PATH); `--fps` divides 60 (60, 30, 20, 15, 12 or 10), so every film frame is a frame of the talk; check the first and last frame match for a seamless loop; `--output loop.mkv` keeps every frame lossless, to encode into an animated image without the mp4's artifacts; a film that was stopped goes on where it was; with clips in the studio, the film carries their voice, sounds and music, and `report.json` lists each under `audio` with its key, round, start and, for music a later piece took over, where it fades out |
| Retime a stage, beat or mark for the video | `presentor studio set <talk> <key> <setting>=<value> [<key> <setting>=<value>]...`, naming the setting: `hold` of a stage key, `speed` of a stage key (such as `1.5x`: all that moves in it plays that much faster until it rests; a hold shorter than the motion does nothing by itself), `length` of a beat key, `wait` of a beat key (how long it waits before it starts, in place of the `wait:` its code gives; write a pause before a beat as that `wait:`, not as `yield wait(...)`, so the studio can shorten it too), `at` of a `beat@mark` key, such as `<stage key> hold=6s`; a loop key without `#round` sets every round. Give every cell in one call: one play checks them all. `presentor studio unset <talk> <key>[:<setting>]...` restores the talk defaults; `presentor check <talk>` names settings no play reaches and choices left. If more than one version looks intentional, leave the choice to the presenter. They can compare versions in Studio. Later merges keep the versions available until someone chooses. An open launcher plays each change at once. Never edit `studio.db` by hand; when a command says it is damaged, restore it with the `git checkout` it prints. |
| Sounds a beat hits by kind | mark the beats of a talk as you write them, so its video has its everyday sounds by itself: what moves or lands gets a kind, what only fades or dims gets none; give the beat `sounds: [Sounds.whoosh]` (each at its start, `.at("mark")` or `.atEnd`, one kind to a moment). Cue the moment it is seen to happen, which is seldom the beat's start: mark the fastest point of a move (halfway for an ease in and out), the landing of a label, the moment a light is on (`marks: {"lands": .6}`, `sounds: [Sounds.pop.at("lands")]`), and check it on pictures around it, such as `presentor shoot <talk> 12.2s`. The loudest moment of the sound falls on the cue by itself, so never shift a cue to make up for a slow sound; a kind that goes along with something (a line that draws, a tank that fills) takes `landing: SoundLanding.start` and is cued where that starts, and `ending: SoundEnding.beat` to stop with it. Make each kind a constant such as `static const whoosh = SoundKind("whoosh", importance: SoundImportance.low)`; the folder's library (`sounds/library.db`) picks a sound of the kind's group, the same one for the same beat, at its evened loudness plus its importance (low -6 dB, normal 0, high +3 dB). `presentor sounds starter` adds about 20 CC0 sounds; `presentor sounds add <kind> <file> source=.. license=.. author=..`, `list`, `rm` and `prune` keep the library, and `sounds/CREDITS.md` is written from it. `presentor studio pin <talk> <key> <sound>` gives a beat, mark or end key any sound of the library (it names the library's sound, with no copy), `presentor studio unpin <talk> <key>` frees it; only these two set a pick's sound, while `clip set` gives it an offset, gain, cut, `fit=cut\|stretch\|whole` or mute. A beat cues its marks and its end (`<beat>@end`), so a plain clip can be keyed by them too. A kind without sounds stays silent; `presentor check` names it, and warns when one kind is given two importances across the folder. Never add test sounds to a talk. |
| Edit timings and voice by hand | the presenter presses S in `presentor run <talk>` on a desktop for the studio: a timeline of stages, beats, voice, sounds and music, played with sound, edited by drag, with undo and a voice take recorded on a stage. It writes `studio.db` as the commands do, and shows an agent's change live, so both can work at once. |
| Voice and sounds for the film | `presentor studio clip add <talk> <key> <file> [track=voice\|sound\|music] [offset=-40ms] [gain=-6dB] [in=..] [out=..] [fadein=1.5s] [fadeout=3s] [loop=yes] [until=<key>] [handover=2s] [id=..]` copies the audio into the `audio` folder of the talk's own folder, next to its `studio.db`, as `audio/<sha256>.<ext>` (Git LFS; the same audio is one sound), measures it as a sound, and places a clip of it: a voice on a stage, keyed by the stage (a second voice replaces the first), a sound or music on a stage or beat; a stage holds until its voice ends unless it has a hold; a loop key without `#round` plays every round; music starts once, at the first start of its key, and plays on across stages until it ends or the next music takes over, with a 300 ms fade. `presentor studio clip set <talk> <id> <field>=<value>... [<id> ...]` and `clip rm <talk> <id>...` change and remove clips, all or none; a sound and its audio stay when no clip plays them, until `presentor studio sound prune <talk>` removes them (`presentor check` names them as a note); `presentor list <talk>` shows the clips of a slide and `presentor check` names clips on keys no play reaches. After a merge, rebase or cherry pick, run the command it prints per conflict (such as `clip put` or `clip rm`), then its closing step; never edit `studio.db` by hand. |
| Sounds the presenter asked for | the presenter presses M in the studio to leave notes: a sound to replace, or a moment or part where one is missing. Notes with the same words were left on several sounds at once: answer each with its own sounds, and make them fit together as one set. `presentor studio notes <talk>` lists them with their slide, beats, the sound there and a ready made `presentor shoot` command: run it and look at the picture before choosing. Add each candidate with `presentor sounds add - <file> source=.. license=.. author=..` (`-` is a sound for one place, in no kind's group), then `presentor studio note offer <talk> <note> <best> <runner up> <runner up> [reply=..]`: the best plays in place at once, and the presenter keeps it, takes a runner up or sends the note back with a new remark. Offer sounds made with code next to found ones where they suit the note: make ticks, blips, sweeps, whooshes, hums and lines being drawn yourself, timed to the length of the beat (such as numpy and scipy through `uv run --no-project --with numpy --with scipy python make.py`, written as a 48 kHz WAV), and look for recordings of real things and places. Cut, layer, stretch, filter or repitch a found sound with ffmpeg when it is nearly right. Credit a made one with `source="code written for this talk" license=CC0-1.0 author="an agent"`; an edited one keeps the license and author of the original, with `source="<its address> (edited)"`, and only when its license allows changes. Say in the reply which are made or edited, and never claim to have heard a sound: check its peak, length and spectrum, and leave the judgement to the presenter. A note that is back lists what was offered before; offer something else. A note answered in another way, such as with a volume or a timing, is removed with `presentor studio note done <talk> <note>...`, so no note stays once its work is done. |
| Sound while presenting | off until the presenter presses A in the launcher (E effects, U music, V voice, remembered per talk). Only clips keyed to a stage, beat or mark and the picks of the beats play; one at `/time`, or that follows such a clip, stays silent, so key music to a stage, with `loop=yes` when it should last as long as the presenter talks. |

Results land in `build/check/<talk>/`, `build/shoot/<talk>/` and `build/film/<talk>/` at the root of the talks folder. Run one of these commands per talk at a time. `presentor <command> help` lists the options.

For the folder itself: `presentor create <folder>` makes one with a launcher and a starter talk, `presentor generate` writes the launcher's list of talks and each talk's `lib/style.g.dart` from `presentor: style:` in the pubspecs, `presentor upgrade` brings the folder to the latest Presentor and prints notes to follow (`--check` only looks; run it at the start of a session), and `presentor setup sync [--agent <name>]` writes these skills and the Presentor part of `AGENTS.md`. A runner or skill file the folder changed is kept on upgrade, with the new template next to it as `<file>.presentor-new` to merge; delete that file once merged.

To see a talk live, `presentor run <talk>` opens the launcher straight into it (extra flags go to `flutter run`, such as `-d macos`); `presentor run` alone opens the picker. `presentor build <talk> [platform]` builds an app that opens straight into one talk and copies it to `build/apps/<talk>/<platform>`, named after the talk. Both pass `--dart-define=TALK=<talk>` to Flutter.

## The loop for one change

1. Edit.
2. `presentor check <talk>`; read each finding.
3. Look at the picture it names, and `presentor shoot` the moments in between that matter.
4. Run the slide's tests and commit. When golden images change, look at the new images before accepting them, and redraw them the way the folder's instructions say.

## Sketch in Dart, not HTML

Draft a new scene as a sketch file in the scratchpad that declares `sketch` (a `Slide`, `List<Slide>` or `Deck`), and give that file in place of the talk: `presentor shoot burst.dart`, `presentor check burst.dart`. When the presenter picks one, move it into the deck as it is. Never mock a scene in HTML; it is a second implementation that drifts.

## Tests

A visual rule a scene must keep ("every packet stays inside the rail") belongs in its test, with `package:presentor_test/presentor_test.dart`: `take.frame().within("rail")`.
