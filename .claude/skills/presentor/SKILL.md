---
name: presentor
description: Use before writing or changing any code in a Presentor slide, scene, actor or animation (any talk or Deck), before saying a slide looks, moves or times right, and when debugging how a slide renders. For planning a new talk or changing its story, use the talk skill first.
---

# Building Presentor slides

Learn the API from the Presentor guide, `doc/guide.md` in the `presentor` package (its folder is in `.dart_tool/package_config.json`; online at https://github.com/gabber235/presentor/blob/main/doc/guide.md): Getting started, Usage, Technical details. Learn it there, never by copying another talk or reading the framework's `lib/src/animation/`. Older talks may show an older way.

## Write slides this way

- **Words and motion together.** Every step pairs one `ref.say("...")` with the change on screen that shows it. Put `ref.plan(...)` once per stage and mark callbacks with `ref.plant` and `ref.payOff`.
- **Every stage is a named block.** Write each click as `yield* ref.stage("name", (ref) sync* { ... })`, its name short, in lower case and in the language of the deck, saying what the stage shows and unique in its slide. The body gets its own `ref`, in the stage's scope: make the stage's beats and loops through it. What plays after the last block, such as a slide leaving, stays outside. A script that plays anything has at least one block. Name every loop (`ref.loop("pulse", build, times: 3)`, `ref.loopScript("orbit", (ref) sync* { ... })`, `beat.loop("bounce")`). Every slide declares its `id`: a slide class with `@override String get id => "Launch";`, a template with `id:`, unique in its deck. Names and ids may not be empty or hold `/`, `#` or `@`.
- **What flows between slides is an actor.** Make it `enter()`, move it in later slides, make it `leave`. What it keeps doing between clicks is its `behaviour`; never restart the same loop in every slide.
- **Place actors in slots, not rects.** The page keeps room with `SlotBox`; the script names the slot. Use `Place.rect` only when no page lays out room for the actor (a deck played on one stage with no pages). Never measure a rect for something a page can lay out.
- **Strike poses, not progress signals.** Declare a stage's `Pose`s once and go to one with `yield* ref(resting(900.ms))`.
- **Hand over with a wait, never a pause.** Set the actor's signals and `yield* ref.waitUntil(() => ...)`. In a behaviour that acts every frame, ask the wait only while its condition is false: a loop that ends a wait and yields a bare frame takes no time and repeats a thousand times a frame (Presentor warns about it).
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

Never call a slide done from tests alone; tests passed on scenes with covered text and packets outside their rail. Use the `presentor` command line, run from the talks folder: `presentor create <folder>` makes a new talks folder with a launcher and a starter talk (`presentor create help`), `presentor talks` lists the talks (a package is a talk when its pubspec names its deck under `presentor: deck:`), `presentor deck` renders and inspects one headless (`presentor deck help` for options), `presentor generate` writes the launcher's list of talks and each talk's `lib/style.g.dart` from `presentor: style:` in the pubspecs, `presentor doctor` checks the folder and prints a fix for each problem, `presentor upgrade` brings the folder to the latest Presentor and prints notes to follow (`--check` only looks; run it at the start of a session), and `presentor setup sync [--agent <name>]` writes these skills and the Presentor part of `AGENTS.md` into the folder. A runner or skill file the folder changed is kept on upgrade, with the new template next to it as `<file>.presentor-new` to merge; delete that file once merged.

- **Read every lint finding** of every slide you changed, at rest and with `--during`, and give each a verdict: fixed, intended and why, or lint is wrong. Overlap, fades and cuts mid motion are expected. "No new findings" against a baseline is not a check.
- **Read the pictures yourself**, light and dark when colours changed. Two blank pictures are pixel identical.

| To check | Run |
| --- | --- |
| Slides and their stages | `presentor deck list <talk>` |
| Covered, cut off, too small, unreadable | `presentor deck lint <talk> --slide 7 --theme both --during` |
| Values per stage; what holds, what moves | `presentor deck probe <talk> --slide 7` |
| How it looks | `presentor deck shoot <talk> --slide 7 --stage 2..4 --theme both`, then open the PNG and look at it |
| How it moves | `presentor deck shoot ... --every 250ms` or `--film`; `--hold 2s` lets stages run on as when the presenter talks |
| Which knob value | `presentor deck shoot ... --knob gap=4,8,12 --at 2s,6s` |
| The whole loop of a deck with autoplay | `presentor deck film <talk> --theme dark --fps 60 --output tour-dark.mp4`: one loop as autoplay plays it, every frame piped to ffmpeg (needed on PATH); `--fps` divides 60 (60, 30, 20, 15, 12 or 10), so every film frame is a frame of the talk; check the first and last frame match for a seamless loop; `--output loop.mkv` keeps every frame lossless, to encode into an animated image without the mp4's artifacts; with clips in the studio, the film carries their voice, sounds and music, and `report.json` lists each under `audio` with its key, round, start and, for music a later piece took over, where it fades out |
| Words, motion and timing of the talk | `presentor deck script <talk>`, `presentor rehearsals <talk>` |
| Studio timings: every stage, beat and mark with its start, hold, length or at, and source, paced as the film and the launcher's studio pace them | `presentor studio show <talk> [--json]` |
| Retime a stage, beat or mark for the video | `presentor studio set <talk> <key> <setting>=<value> [<key> <setting>=<value>]...`, naming the setting: `hold` of a stage key, `length` of a beat key, `wait` of a beat key (how long it waits before it starts, in place of the `wait:` its code gives; write a pause before a beat as that `wait:`, not as `ref.waitFor`, so the studio can shorten it too), `at` of a `beat@mark` key, such as `<stage key> hold=6s`; a loop key without `#round` sets every round. Give every cell in one call: one play checks them all. `presentor studio unset <talk> <key>[:<setting>]...` goes back to the code; `presentor studio check <talk>` lists settings no play reaches and conflicts a merge left. An open launcher plays each change at once. Never edit `studio.db` by hand; when a command says it is damaged, restore it with the `git checkout` it prints. |
| Sounds a beat hits by kind | mark the beats of a talk as you write them, so its video has its everyday sounds by itself: what moves or lands gets a kind, what only fades or dims gets none; give the beat `sounds: [Sounds.whoosh]` (each at its start, `.at("mark")` or `.atEnd`, one kind to a moment), with each kind a constant such as `static const whoosh = SoundKind("whoosh", importance: SoundImportance.low)`; the folder's library (`sounds/library.db`) picks a sound of the kind's group, the same one for the same beat, at its evened loudness plus its importance (low -6 dB, normal 0, high +3 dB). `presentor sounds starter` adds about 20 CC0 sounds; `presentor sounds add <kind> <file> source=.. license=.. author=..`, `list`, `rm` and `prune` keep the library, and `sounds/CREDITS.md` is written from it. `presentor studio pin <talk> <key> <sound>` fixes the pick at a beat, mark or end key (it names the library's sound, with no copy), `presentor studio unpin <talk> <key>` frees it; only these two set a pick's sound, while `clip set` gives it an offset, gain, cut or mute. A beat cues its marks and its end (`<beat>@end`), so a plain clip can be keyed by them too. A kind without sounds stays silent; `presentor studio check` and doctor name it, and doctor warns when one kind is given two importances across the folder. Never add test sounds to a talk. |
| Edit timings and voice by hand | the presenter presses S in `presentor run <talk>` on a desktop for the studio: a timeline of stages, beats, voice, sounds and music, played with sound, edited by drag, with undo and a voice take recorded on a stage. It writes `studio.db` as the commands do, and shows an agent's change live, so both can work at once. |
| Voice and sounds for the film | `presentor studio clip add <talk> <key> <file> [track=voice\|sound\|music] [offset=-40ms] [gain=-6dB] [in=..] [out=..] [fadein=1.5s] [fadeout=3s] [id=..]` copies the audio into the `audio` folder of the talk's own folder, next to its `studio.db`, as `audio/<sha256>.<ext>` (Git LFS; the same audio is one sound), measures it as a sound, and places a clip of it: a voice on a stage, keyed by the stage (a second voice replaces the first), a sound or music on a stage or beat; a stage holds until its voice ends unless it has a hold; a loop key without `#round` plays every round; music starts once, at the first start of its key, and plays on across stages until it ends or the next music takes over, with a 300 ms fade. `presentor studio clip set <talk> <id> <field>=<value>... [<id> ...]` and `clip rm <talk> <id>...` change and remove clips, all or none; a sound and its audio stay when no clip plays them, until `presentor studio sound prune <talk>` removes them (`check` and doctor name them as a note); `show` lists clips and `check` reports clips on keys no play reaches. After a merge, rebase or cherry pick, run the command it prints per conflict (such as `clip put` or `clip rm`), then its closing step; never edit `studio.db` by hand. |

Results land in `build/deck/<talk>/<command>/` at the root of the talks folder. `presentor deck` counts slides and stages from 1; code counts from 0. Run one `presentor deck` command per talk at a time.

To see a talk live, `presentor run <talk>` opens the launcher straight into it (extra flags go to `flutter run`, such as `-d macos`); `presentor run` alone opens the picker. `presentor build <talk> [platform]` builds an app that opens straight into one talk and copies it to `build/apps/<talk>/<platform>`, named after the talk. Both pass `--dart-define=TALK=<talk>` to Flutter.

## The loop for one change

1. Edit.
2. `presentor deck lint` and `presentor deck probe` the slide; read the text.
3. `presentor deck shoot` the changed stages; look at the sheet.
4. Run the slide's tests and commit. When golden images change, look at the new images before accepting them, and redraw them the way the folder's instructions say.

## Sketch in Dart, not HTML

Draft a new scene as a sketch file in the scratchpad that declares `sketch` (a `Slide`, `List<Slide>` or `Deck`), and pass `--sketch path` to any `presentor deck` command in place of the talk. When the presenter picks one, move it into the deck as it is. Never mock a scene in HTML; it is a second implementation that drifts.

## Tests

A visual rule a scene must keep ("every packet stays inside the rail") belongs in its test, with `package:presentor_test/presentor_test.dart`: `take.frame().within("rail")`.
