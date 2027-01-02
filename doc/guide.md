# The Presentor guide

The full guide to the `presentor` package and its tools: how a talks folder
works, the API, and how talks are tested. The [README](../README.md) is the
short introduction.

Presentor builds slide presentations in Flutter. A **signal** holds a value,
a **script** describes what to do, and a **binding** supplies a value while
its script is active. The same script can play from a stage or a control,
since one player runs everything that moves: slides, actors and live input.

## Live scripts

Private recorded speech can use `SoundLane.voice` with a
`SoundBed.once(SoundTrack("voice"), secret: true)`.
It follows the live Voice mixer and the host's secret lock. A `syncTo`
clock joins the recording at the current word when it becomes audible.
Clear the lane at the passage's authored end so a failed load cannot hold
navigation. See [music.md](music.md) for recording balance and export.

The following script brightens a light and sends a bell cue halfway through.
While the light moves, the gauge follows it. A button can play the same
script again. Each call returns its own handle.

```dart
import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";

final light = Signal.constant(0.0, debugLabel: "light");
final gauge = Signal.constant(0.0, debugLabel: "gauge");

final flash = light
    .tween(1.0, 400.ms, from: 0.0)
    .at(0.5, cue("bell"), name: "halfway")
    .withBinding(gauge.bind((read) => read(light) * 100));

void onPressed(Presentor show) {
  show.scripts.play(flash);
}
```

The string cue announces a moment to the player’s listeners. To hear a live
effect in the desktop launcher, use `cue(const SoundTrack("bell"))` with
a sound named bell in the talk or library. List the tracks in
`Deck.scriptEffects` to include them in a standalone app and make the
effects slider available before the first cue plays.

For repeated sounds, try `const SoundTrack("bell", pitchSpread: 30,
alternatives: ["soft_bell", "glass_bell"])`. Either option works alone.
The launcher rotates through the recordings and varies the pitch within
30 cents above and below the original. A semitone is 100 cents. Muted
hits do not advance the rotation. These settings apply to script cues
only. A standalone build prepares the same versions for offline use.

`presentor check` uses `LiveSounds.of` with the timeline of each talk.
It suggests variation for three identical effects within four seconds,
six within thirty seconds or a direct award cue for three or more players.
Interactive paths outside that play can still need a rehearsal.

Use `SoundBed.once(track, syncTo: (signals) => signals.read(elapsed).seconds)`
to join an opening score at the same time as a recording on a live return.
The position in `SoundDesk.show` and `BedLane.select` is measured from the
trimmed start when switching beds.

For a cue that follows a motion, attach it to the motion with
`lift.tween(1.0, 400.ms).at(0.5, bell)`, where `bell` is the cue script. A
`Question` can set `landing: bell` to play it with each accepted award. The
gauge returns to its underlying value when the script finishes or is
cancelled. Use `act` for a decision based on the
current state. It stages signal writes and returns the next script.
Reading a binding or building a widget must never award a point or play
a sound.

To play the same script from a slide, list the places where the
presenter can stop. Each waits for Next after its script finishes.

```dart
class Lights extends ScriptSlide {
  @override
  String get id => "Lights";

  @override
  List<ScriptStage> get stages => [
    const ScriptStage("ready"),
    ScriptStage("shine", script: flash),
  ];

  @override
  Widget build(BuildContext context) => SignaledOpacity(
    signal: light,
    child: const Text("On"),
  );
}
```

In a slide that writes its `script` as a generator, use `yield flash;` inside
a stage, or `yield ref.named(flash, "shine");` to give it a key the
studio can retime. To hear cues from both the stage and live controls, register
one `show.addScriptListener((player, event) { ... })` and handle
`ScriptCueReached`. The returned callback stops listening.

Read [Scripts](scripts.md) for composition, timing and cancellation, and
[Playing scripts](host.md) for stages, live controls and navigation. The
[live input example](live_input.md) lets a presenter take over a simulated
download while it runs. The same tools drive [quiz awards](quiz.md),
[presenter controls](presenter.md) and [background music](music.md).
Use [recovery](recovery.md) to keep selected values across launches and
[takes](takes.md) to record and edit one performance in Studio.

## Features

- `Presentation` widget to host a list of `Slide`s
- Keyboard and swipe navigation between slides and animation stages
- `Signal` objects for fine grained animated state
- Built‑in widgets like `SignaledOpacity`, `SignaledTransform`, `SignaledText`, `SignaledNumber`, `SignaledColor`, `SignaledWipe`, `SignaledCode` and `Transition`
- Declarative animation utilities (tweens, loops, staggering, waiting for input)
- An optional fixed design canvas that scales to any screen
- `Deck` and `Deck.run()` to run a presentation in one call
- Quizzes: players, questions, scores kept across restarts and a `Scoreboard`
- Video on slides with the `presentor_video` package
- Secrets: photos and answers the presenter runs the deck with, hidden until revealed
- Example application under [`examples/simple_presentation`](../examples/simple_presentation)
- A full demo talk under [`examples/starlink`](../examples/starlink)

## Getting started

Paste this one line into your coding agent (Claude Code, Codex, Gemini,
Cursor or another):

```text
Set up Presentor for me: https://github.com/gabber235/presentor/blob/main/SETUP.md
```

The agent checks Flutter, installs the `presentor` command, makes a talks
folder, lets you pick a look and starts planning your first talk.
[`SETUP.md`](../SETUP.md) holds the steps it follows. The sections below are
for doing it by hand.

### A new talks folder

`presentor create` makes a folder that is ready to present: a pub workspace
with a launcher app (from `flutter create`, for desktop and web) and a first
talk made of the slide templates, then runs `flutter pub get` and
`presentor generate`.

```sh
# From a checkout of this repository; in its devenv shell plain
# `presentor create ...` does the same.
dart run packages/presentor_cli/bin/presentor.dart \
  create ../my_talks --style ocean --talk intro --framework .
cd ../my_talks
presentor run intro
```

`--style` picks a colour preset (`sky`, the default, `ocean`, `ember` or
`graphite`), `--background` the page (`sky`, the default, or `paper`) and
`--talk` the first talk's package name. The folder uses the packages
published on pub.dev. To work on Presentor itself, pass `--framework <path>`
for a checkout on this computer, or `--framework-git <url>[#ref]`.

The folder's style lives in its root `pubspec.yaml`, and a talk may set its
own keys in its `pubspec.yaml`:

```yaml
presentor:
  style:
    colors: ocean
    background: sky
```

`presentor generate` (which `run`, `build` and `deck` also do) writes it to
`lib/style.g.dart` in each talk as `talkColors` (`SlideColors.ocean`) and
`talkBackground` (`SlideBackground.sky`, or `null` for `paper`), and the
starter deck reads `Deck(colors: talkColors, background: talkBackground,
...)`. Without a `background` key a folder keeps the plain paper. A key in the
root pubspec rather than a file of its own keeps the folder to the files
pub already reads, and the talk override sits next to `presentor: deck:`.
Folders without a `style` key get no file.

For a look of the presenter's own, such as brand colours, `colors` is a map
of a preset to start from and the colours that differ: `shapes` (two to
five, the first behind the title slide's white text), `paper`, `raised`,
`ink`, `muted`, each `"#RRGGBB"`, and `dark:` with the same keys for dark
slides. It becomes `SlideColors.custom(from: ..., light: CustomPalette(...),
dark: CustomPalette(...))`: keys left out keep the preset's, dark slides take
slightly lighter light shapes, and the accents are the first four shapes
shaded with `readableShade` until they reach WCAG AA on the paper and the
cards. `presentor generate` and `presentor check` warn when a given colour
leaves text below that.

```yaml
presentor:
  style:
    colors:
      from: graphite
      shapes: ["#0B5FFF", "#FFB020", "#12B886", "#7C4DFF", "#FF6B3D"]
      ink: "#101828"
```

### Keeping a talks folder current

A talks folder is meant to be looked after by the presenter's coding agent
(Claude Code, Codex, Gemini, Cursor or another that reads `AGENTS.md`).
`presentor create` ends with `presentor setup sync`, which writes:

- the `talk`, `presentor`, `style` and `upgrade` skills for each agent the folder uses (or for
  all of them in a new folder): `.claude/skills/`, `.agents/skills/`,
  `.gemini/skills/` and `.cursor/rules/`. `--agent claude|codex|gemini|cursor|all`
  adds one. The skills ship inside the command line, generated from this
  repository's `.claude/skills/` by `dart run tool/bundle.dart` in
  `packages/presentor_cli` (a test fails while they differ);
- a Presentor part of `AGENTS.md` between `<!-- presentor:begin -->` and
  `<!-- presentor:end -->`: the commands, where talks live, the skills, and
  to run `presentor upgrade --check` at the start of a session and
  `presentor check` when something is off. Text outside the markers is
  never touched;
- `CLAUDE.md` and `GEMINI.md` with a line `@AGENTS.md`, or that line added
  to an existing one that does not mention `AGENTS.md` yet;
- in a git repository, the git setup of studio files (see
  [Studio timings](#studio-timings)): the `studio.db` lines of
  `.gitattributes` and `.gitignore` and the local git config of their merge
  driver, clean filter and diff; and the audio of the talks in Git LFS (see
  [Studio clips](#studio-clips)): a `<folder>/**/audio/**` line of
  `.gitattributes` for each top folder that holds talks, such as `talks`,
  the local git config of the LFS filter, and the pre-push hook that
  uploads the audio a push needs, in the folder's hooks folder. A pre-push
  hook of the folder's own is left as it is: setup sync and `presentor
  check` name it and the line `git lfs pre-push "$@"` to add to it, since
  that line reads the refs git gives the hook on its input, as the own hook
  may too.

`.presentor/managed.json` records the sha256 of every file Presentor
manages (the launcher's runner files and the skills). `presentor upgrade`
replaces a file whose content still matches its record, and leaves a
changed one alone with the new template next to it as
`<file>.presentor-new`, to merge and then delete.

```sh
presentor upgrade --check   # is there anything to upgrade?
presentor upgrade           # bump, pub get, refresh managed files, skills,
                            # generate, dart fix, then notes for the agent
presentor check             # check the folder and its talks; exits 1 on a
                            # problem
```

`presentor upgrade` sets hosted Presentor packages to the latest version on
pub.dev; a folder on a checkout or a git repository keeps its source and is
re-synced. When pub.dev has a newer release than the command line, it asks
to update the command line first, since the templates, skills and notes
come with it. The notes come from `packages/presentor_cli/migrations/<version>.md`,
one per release, printed for every release the folder skipped.

Every other command checks pub.dev at most once a day (cached in
`.presentor/update-check.json`, never committed) and prints one line when a
newer Presentor is out. It never waits for the network and stays silent
without it; `PRESENTOR_NO_UPDATE_CHECK=1` turns it off.

### Presentor in an app of your own

Add Presentor to your `pubspec.yaml`:

```yaml
dependencies:
  presentor: ^0.1.0
```

The examples in this repository use a path dependency, `path: ../../`.

Create slides by extending the `Slide` class. A slide provides a widget tree via
`build(BuildContext context)`, its page, and says what happens on it with the
`script()` method. Each `yield` plays a script to its end before the next
line runs.

```dart
final opacity = Signal(defaultOpacity);
final transform = Matrix4Signal();

class MySlide extends Slide {
  const MySlide();

  @override
  Widget build(BuildContext context) => SignaledTransform(
        signal: transform,
        child: SignaledOpacity(
          signal: opacity,
          child: Container(width: 200, height: 200, color: Colors.blue),
        ),
      );

  @override
  Turn turn(AnimationRef ref) => const Turn.slide();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("still", (ref) sync* {});
    yield ref.stage("slide", (ref) sync* {
      yield transform.translate(x: 200, 1.seconds);
    });
  }
}
```

Describe the presentation with a `Deck` and run it with `run()`:

```dart
void main() {
  Deck(
    title: "My talk",
    theme: buildTheme(Brightness.dark),
    slides: const [MySlide()],
  ).run();
}
```

A `Deck` holds the title, slides, a light and a dark theme (`theme` and
`darkTheme`, both the Presentor look by default) and an optional
`designSize`. Its `builder` wraps the presentation, for example with providers.
For full control, place a `Presentation` widget yourself. It builds a
`Scaffold`, so it needs a `MaterialApp` above it.

Inside your widget tree you can access signal values using
`ConsumerWidget` and `WidgetRef`:

```dart
class MyWidget extends ConsumerWidget {
  const MyWidget({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(opacity);
    return Text("Current opacity: $value");
  }
}
```

During a presentation, the arrow keys (or swipe gestures) move between stages and
slides. Each stage block (`ref.stage`, see "Stages and beats") the script
reaches is a stage.

| Key | Action |
| --- | --- |
| Right, Space, Page Down | Next stage |
| Left, Page Up | Previous stage |
| Shift + Right, Shift + Page Down | First stage of the next slide, skipping the stages left on this one |
| Shift + Left, Shift + Page Up | First stage of the slide before |
| 1 to 9, on a slide with a question | Mark or unmark that player as right (see "Quizzes: players and scores") |
| Shift + Backspace, twice | Clear every score of the deck |
| Shift + H, twice | Reveal the secrets of a deck with secrets; once more hides them again (see "Secrets") |
| B or `.` | Black screen |
| W or `,` | White screen |
| Any key or a tap while blank | Back to the slides |
| F | Toggle fullscreen; with a second screen, the presenter view fills the other one (macOS) |
| X | Swap the screens of the slides and the presenter view |
| F5 or Shift + F5 | Enter fullscreen |
| Escape | Put the laser or pen away, or leave fullscreen |
| T | Show or hide the timer |
| A | Sound of the talk on or off, in the launcher on a desktop ([Sound while presenting](#sound-while-presenting)) |
| E, U, V | Effects, music or voice on or off, while the sound is on |
| P | Presenter view in its own window: the script of the slide, this step and the next, the clocks and every slide (desktop) |
| R | Return to the live step after going back |
| Shift + R | Start this step again and continue from here |
| M | Light, dark or system slides (with `run()` or the launcher) |
| A slide number, then Enter | Go to that slide (numbers start at 1) |
| O | Overview of every slide: arrows or digits pick one, Enter goes there, Escape closes |
| L | Laser pointer on or off |
| D | Draw on the slide on or off (mouse, pen or touch) |
| C | Clear the drawing of this slide |
| H | Debug HUD: slide, stage, a slider to scrub the stage, live signals (not in release builds) |

Move the pointer to the bottom edge, or tap there on a touch screen, to show
the presenter dock: the slide number and a button for each of these actions,
with its key.

These cover the keys presentation clickers send: Page Up and Page Down to
navigate, F5 and Escape from the start button and `.` or B from the blank
button. Fullscreen works on macOS, Windows and Linux when the app starts with
`runPresentor` (as `Deck.run` does), and does nothing on other platforms.

`runPresentor` runs the app on Flutter's experimental windowing API, so it can
open more windows, such as the presenter view. Its native runner must start
without a window of its own: see `macos/Runner/AppDelegate.swift`,
`windows/runner/main.cpp` and `linux/runner/my_application.cc` in
`apps/launcher` or `examples/simple_presentation`.

### Speaker notes

Write what you say in the slide's script, next to the motion it explains,
with `ref.say`. Each note belongs to the step in which the script reaches it,
and the presenter view (P) shows the notes of every step of the slide, the
current step large:

```dart
Iterable<Script> script(AnimationRef ref) sync* {
  yield ref.stage("frame", (ref) sync* {
    ref.say("A frame starts at the left computer.");
    yield message.enter(Entrance.pop);
  });
  yield ref.stage("mac", (ref) sync* {
    ref.say("The switch reads the MAC address, not the IP.");
    yield message.to(Place.beside(bigSwitch), 600.ms);
  });
}
```

Several notes in one step, with animation between them, are each due at
the moment the script reaches them. In the current step the presenter view
lights up each note as it comes due, counts down to the next one, and fades
finished notes slowly; the bar under the live slide is cut at each note.

The presenter view takes the same keys as the slides, so a clicker works in
either window. Its live picture of the slides takes the pen, the laser and a
tap on a blank screen like the slides do. It also shows what the audience
sees, the time of day, the time on this slide and step, and a strip of every
slide to jump to. Give a slide a `label` to name it in that strip and in the
rehearsal report.

On macOS with a second screen, F opens the presenter view and puts each
window fullscreen on a screen of its own: the slides on the biggest screen
(by physical size), the presenter view on the next. X swaps them until the app
quits. When the AeroSpace window manager runs, the app asks it to place and
fill the windows, since AeroSpace moves back windows an app moves itself;
otherwise each window enters macOS fullscreen on its screen. Release builds
run without the app sandbox so they can reach AeroSpace's command line.

### Stages and beats

A stage block names a stage of the script: it starts where the block opens
and ends where it closes, and then waits, live for the presenter to press
next. Every stage of a slide is a stage block with a name of its own, short
and in lower case, that says what the stage shows. The block's body gets a
`ref` of its own, in the stage's scope, so write it as `(ref) sync* { ... }`
and make what belongs to the stage through that `ref`. What the block says,
plans, plants and pays off belongs to its stage.
Inside it, a beat names a stretch of time: it hands its length to the move
it plays and ends exactly at that length.

```dart
Iterable<Script> script(AnimationRef ref) sync* {
  yield ref.stage("liftoff", (ref) sync* {
    ref.say("Up it goes.");
    yield ref.beat("climb", 1.2.seconds, (time) => rocket.moveTo(orbit, time));
    yield ref.beat("turn", 400.ms, (time) => rocket.turn(0.25, time));
  });
  yield ref.stage("orbit", (ref) sync* {
    ref.say("And it stays up.");
    yield fork(
      ref.loop("spin", () => Beat("lap", 2.seconds, (time) => earth.spin(time))),
    );
  });
}
```

`yield` waits for what it plays. `yield fork(...)` starts it beside the
script and goes on at once, so a loop without an end always needs a `fork`:
yielded by itself, it keeps its stage from ever coming to rest.

A move longer than its beat plays on beside the script, and the next beat
still starts on time. `Beat("drop", 300.ms, (time) => ...)` is the same beat
as a script of its own, for sequences and simulations:
`sequence([Beat("drop", 300.ms, fall), bounce])`. Stage blocks follow one
another at the top of a slide's script, not inside each other, a loop or a
fork; a Dart `for` over the stages is fine. A script
that plays anything needs at least one stage block: a script that plays
without one throws a `StateError` that says to wrap it in `ref.stage`. A
slide whose `script` yields nothing shows as it is.
What the script plays after its last stage block, such as a slide leaving,
is the slide's exit: it plays when the presenter presses next on that
stage.

A pause before a beat is its `wait`:
`ref.beat("land", 200.ms, land, wait: 1.5.seconds)`. The studio can then make
it longer or shorter, where a pause of the script itself
(`yield wait(1.5.seconds)`) stays as it is.

A beat's `marks` name moments of it as a share of its length:
`ref.beat("climb", 1.2.seconds, fly, marks: {"arrive": 0.42})`. Moving a mark
to another time (see `Overrides` below) plays the whole beat on a bent clock: a
monotone cubic through the start, every mark and the end. The moment of the
move at 42 percent then plays at the mark's new time, the speed never jumps,
and nothing inside the move changes.

A loop that holds beats has a name: `ref.loop("spin", build)`,
`ref.loopScript("orbit", (ref) sync* { ... })` and, on a script,
`Beat("drop", 300.ms, fall).repeat("bounce")`, with `times: 3` for a loop that
ends. Each round plays in a scope of its own, the name and the round counted
from 1, so a beat in the third round is `.../orbit#3/lap`. A loop script
gets the `ref` of its round, as a stage body does. `script.loop(times: 3)`
repeats a script without a name, for motion that has no keys to tell apart.

#### Keys

Every stage, beat and mark has a key that names it from its slide down:

| What | Key |
| --- | --- |
| Stage | `Launch/liftoff` |
| Beat | `Launch/liftoff/climb` |
| Mark | `Launch/liftoff/climb@arrive` |
| Beat in round 3 of the loop `orbit` | `Launch/liftoff/orbit#3/lap` |
| Beat in the behaviour of the actor `queue` | `@queue/drop#4/fall` |

A key comes from the `ref` its stage, beat or loop is made with, so it
follows from where the code is written. The script of a slide gets a `ref`
in the slide's scope, a stage body one in the stage's scope and a loop's
round one in the round's scope. Whatever is made through a `ref` keeps its
scope when it plays later, such as the next step of a sequence or a script
forked inside a stage, so a beat in it is keyed in that stage.

The first part is the slide's `id`, which every slide declares: a slide
class names it in a getter, `@override String get id => "Launch";`, and
every template takes one, `BulletPointSlide(id: "goals", ...)`. A slide
class without one does not compile (the analyzer reports the missing
`Slide.id`). The id is never taken from the class name, which a rename or a
web release build changes. Every slide of a deck needs an id of its own,
or the deck throws an `ArgumentError` naming the id. To play one slide
twice, or to join decks whose slides share ids, play it under another id with
`slide.withId("again")`: it draws and plays as before, keyed by the new id.
Reaching the same
key twice in one play of a slide throws a `StateError` naming it; the rounds
of a loop are not duplicates. The keys are built, read and matched in one
place, `ScriptKey`.

The behaviour of an actor plays in the scope of the actor, `@` and its
`name`, not in a slide's: the actor plays the same behaviour in every slide
it is on stage in, so its beats get one key wherever they play, such as
`@queue/drop#4/fall`, and one recorded time or sound retimes them in every
slide. The name is the actor's own, which its signals' labels already use,
so it stays put when the slides around it change. An actor whose behaviour
plays beats needs a name no other actor on stage with it has. A behaviour
that starts again, when its actor comes back on stage, reaches its keys
again.

Names are part of keys, so a slide id, actor name, or stage, beat, mark or
loop name may not be empty or hold `/`, `#` or `@`: each throws an
`ArgumentError` naming the text where it is made.

The steps of a play list the keys it reached with their times:
`ScriptStep.key`, `start` (from the start of the slide's script),
`duration` (when it comes to rest), `length` and `end` (when the next press
comes as the slide plays by itself), `hold`, and `beats`, each a
`ScriptBeat` with its `key`, `start` in the stage, `length`, `wait` and
`marks`.
The last step also has the slide's `exit`, a `ScriptExit` with its `start`
(the press on the last stage), `duration`, `notes`, `beats` and `moves`.
Every time of the exit is on the clock of the last stage, from the press
that started it, and its notes and beats are also listed with the step's
own.

#### Controls in Studio

A `Knob` defines a setting you can change in Studio without editing the talk's
code. For example, you can give the presenter control over a title, its
position, and the depth shown beside it.

List the settings for one slide in `Slide.controls`. Read each setting like any
other signal, with `ref.watch` in a widget.

```dart
final title = Knob.text("title", "Dive");
final place = Knob.position("titlePlace", const Offset(120, 300));
final depth = Knob.number("depth", 40, min: 0, max: 200, unit: " m");

class Dive extends Slide {
  @override
  String get id => "Dive";

  @override
  List<StudioControl> get controls => [title, place, depth];

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) => Stack(
      children: [
        Positioned(
          left: ref.watch(place).dx,
          top: ref.watch(place).dy,
          child: Text("${ref.watch(title)}: ${ref.watch(depth)} m"),
        ),
      ],
    ),
  );
}
```

Open **Settings** in Studio. **This slide** shows settings for the slide on
screen. **Whole talk** shows settings from `Deck.controls`. Under **Other
slides**, select a slide to see its settings. In a long list, use **Find a
setting** to search by label.

Try dragging the title on the slide or typing a new depth. The slide updates as
you work. Studio saves the change when you finish. One **Undo** reverses the
whole drag. A dot marks a change. Click the arrow beside it to reset the setting
to the talk default.

If Studio can't read what you typed, it leaves the text in the field and
explains why. Press Escape to restore the previous value. In a time field, a
number on its own uses the unit shown in the field.

In a script, read the setting with `ref.read(depth)`. While you drag, Studio
previews the slide you're editing. When you finish, Presentor updates the
timeline from the first slide whose script reads the setting. If only widgets
read it, no script needs to run again.

Give each setting a unique, stable name within the talk. Studio saves its value
under that name in `studio.db`. Use `label` to change what people see without
losing the saved value. If you omit `label`, Studio turns `skySpeed` into **Sky
speed**.

The talk default comes from the code, including any override on the deck. If a
saved value can't be loaded, for instance because you removed an option, the
slide uses the setting's `fallback`. Studio and `presentor list <talk> <where>` explain
the problem. A bad field in a row can fall back on its own. If a slide reads an
invalid value you supplied with `presentor shoot <talk> --try name=value`, the
command fails and tells you why.

| Setting | What you can do in Studio |
| --- | --- |
| `Knob.number`, `Knob.integer`, `Knob.duration` | Type a value. With both limits and enough room, you can also drag a slider. |
| `Knob.toggle` | Turn the setting on or off. |
| `Knob.choice` | Choose an option with buttons or a menu. |
| `Knob.text` | Edit text in a field. |
| `Knob.color` | Pick a color or type a value like `#3A5BFF`. |
| `Knob.position`, `Knob.box` | Type coordinates or drag handles on the slide. A box also has a width and height. |
| `Knob.rows` | Add, reorder, edit, or remove rows. |

Studio stores a list or map as JSON in one cell of `studio.db`. Older versions
of Presentor that don't understand these values ignore them. If two people edit
the same list differently, Studio keeps each complete list as a [version to
choose from](#choosing-a-version).

**Slide handles**

Studio measures positions and boxes from the top left of the slide. If part of
the slide moves, scales, or uses a smaller area, wrap that part in `KnobSpace`
and list the settings in `knobs`. The handles will follow that part of the
slide. For coordinates from 0 to 1, use a small `step` such as `0.01`.

**Custom panels**

Use a `StudioPanel` to group settings. List them in `knobs`. In the builder,
`edit.of(knob)` gives you the edit for one setting. `KnobControl` displays its
label and control. Here, **Evening** changes both settings in one step.

```dart
final sun = StudioPanel(
  title: "Sun",
  knobs: [height, warmth],
  builder: (context, edit) => Column(
    children: [
      KnobControl(edit.of(height)),
      KnobControl(edit.of(warmth)),
      KnobButton(
        "Evening",
        onPressed: () => edit.set(
          edit.value.having(height, 8).having(warmth, 0.9),
        ),
      ),
    ],
  ),
);
```

Pass a `child` to `KnobControl` to draw your own control. You can reuse
`KnobSlider`, `KnobNumber`, `KnobEntry`, `KnobSwitch`, `KnobChoice`,
`KnobColor`, `KnobRows`, and `KnobButton`. Use `KnobKeys` for arrow keys and
`KnobGrip` for a handle you can drag. `StudioColors` provides the colors Studio
uses. A panel's `handle` draws over the slide.

If you build the widget yourself, call `edit.change(value)` as the value changes
and `edit.done()` when the gesture ends.

**Blocks on the timeline**

Give a panel a `track` to drag times on the timeline. Each block is a `KnobSpan`
in the seconds of the `clock` you choose. Studio places it where the talk is
when that clock gets there.

```dart
final rain = StudioPanel(
  title: "Rain",
  knobs: [from, until],
  builder: (context, edit) => KnobControl(edit.of(from)),
  track: (read, edit) => KnobTrack(
    clock: story,
    spans: [
      edit.part(
        (values) => KnobSpan(values.read(from), values.read(until)),
        (values, span) =>
            values.having(from, span.start).having(until, span.end),
        label: "Shower",
      ),
    ],
  ),
);
```

The clock may stop, run backwards, or start again. When it reaches the same
second more than once, the block is at the time nearest to the playhead, on the
current slide if possible.

You rarely need your own `StudioControl` class. If you write one, it doesn't
have to know about the timeline. Implement `TimelineControl` instead when it has
blocks there.

**Custom values**

A lamp has a position and a glow. To save and edit them as one setting, define a
`KnobKind<Lamp>` and pass it to `Knob("name", value, kind: ...)`. Use
`edit.part` to edit one part while keeping the rest.

```dart
class LampKind extends KnobKind<Lamp> {
  const LampKind();

  @override
  Lamp load(Object saved) => switch (saved) {
    [final num x, final num y, final num glow] =>
      Lamp(Offset(x.toDouble(), y.toDouble()), glow.toDouble()),
    _ => throw const FormatException("A lamp has a place and a glow"),
  };

  @override
  Object save(Lamp lamp) => [lamp.at.dx, lamp.at.dy, lamp.glow];

  @override
  Widget control(BuildContext context, KnobEdit<Lamp> edit) => KnobControl(
    edit.part(
      (lamp) => lamp.glow,
      (lamp, glow) => Lamp(lamp.at, glow),
      label: "Glow",
      kind: const NumberKind(min: 0, max: 1),
    ),
    beside: true,
  );

  @override
  Widget handle(BuildContext context, KnobEdit<Lamp> edit) => KnobGrip(
    edit,
    at: (lamp) => lamp.at,
    move: (lamp, to) => Lamp(to, lamp.glow),
  );
}
```

`save` converts the value to a form Studio can store. `load` reads it back. If
it can't, throw a `FormatException` with a message a presenter can understand.
You can override `show` to format the value and `problemIn` to report a problem
in a value that loaded.

If `save` returns a map of independent parts with lasting keys, such as the
moves of a camera, override `hasParts` to return `true`. When two people change
different parts at the same time in Studio, both changes stay. If they change
the same part, Studio [asks which version to keep](#choosing-a-version).

`control` builds the control in Settings. The optional `handle` lets the
presenter drag the lamp. `at` gives its position on the slide, and `move`
returns a lamp at the new position. In a 3D scene, project the point onto the
slide in `at` and map the new position back into the scene in `move`. For a
custom handle, `KnobHandle.of(context)` gives you the size of a screen pixel in
local coordinates and tells you whether the handle is active.

**Recorded results**

To change one occurrence of an action in a [recording](takes.md), list its
result fields in `PresenterInterface.outcomeFields`. These controls apply only
to that occurrence. For example, the presenter can change who received something
and how much in one `give@1` result.

```dart
final owner = Knob.choice("owner", "blue", {"blue": "Blue", "red": "Red"});
final amount = Knob.integer("amount", 2, min: 1, max: 10);
final tools = PresenterInterface(outcomeFields: {"give@1": [owner, amount]});
```

Use `TakeReplayScope` to read the edited result during replay. An extension can
implement `TakeOutcomeEditor` to supply controls, check the change against the
rest of the performance, and explain its effects. Both APIs accept
`StudioControl` entries, so you can reuse a setting or a whole panel.

#### Overrides

An `Overrides` value sets a deck's knobs and retimes it by these keys, for
example to a recorded voice. It is one map of cells, `(key, setting) ->
value`, each a `StudioSetting` of a key:

```dart
final overrides = Overrides({
  StudioSetting.knob.on("gap"): 8,
  StudioSetting.length.on("Launch/liftoff/climb"): 1400.ms,
  StudioSetting.at.on("Launch/liftoff/climb@arrive"): 500.ms,
  StudioSetting.hold.on("Launch/liftoff"): 6.seconds,
});

Deck(title: "Launch", overrides: overrides, slides: [...]);
```

`knob` sets a `Knob` by its name in place of its fallback, `length` how long
a beat lasts, `wait` how long it waits before it starts, `at` when a mark lies within its beat, and `hold` how long a
stage stays up, from its press to the next, when the deck plays by itself;
a stage whose motion takes longer stays up until it rests. `speed` says how
many times as fast as written a stage plays until it rests, from 0.1 to 10:
its beats, waits, marks and all that moves along with them, while the times
set for its beats and marks stay those of the script. A cell that is
missing keeps the value of its code. `ref.plan` stays a rehearsal budget;
holds come only from overrides. `overrides.valueOf(setting, key)` reads one
value, and a value of the wrong kind, such as milliseconds for a hold, is
refused when the value is made.

A key without the rounds of its loops, such as `Launch/fall/bounce/drop`,
sets the beat or mark in every round, also of a loop without an end; a key
with a round, such as `Launch/fall/bounce#2/drop`, wins over it.
`overrides.unreachedIn(play)` lists the cells no stage, beat or mark of a
play reaches, such as a misspelled key, and `presentor check` names
each.

The value is immutable, keeps a copy of the cells it is given and compares
by them, so two plays with equal overrides share one play of the deck.
`a.merge(b)` gives one value with the cells of both, those of `b` winning.
`toJson` and `Overrides.fromJson` carry it as JSON, per key each setting's
name and value. `Deck`, `Presentation`, `SlideAtStage`, `Playthrough`,
`deck.buildSlide` and the takes and stills of
`presentor_test` all take one; `deck.buildSlide` and the takes and stills
merge the one they are given over the deck's, so a knob tried in a test
keeps the deck's times, and `deck.copyWith(overrides: overrides)` copies a
deck with it.

A deck also has a studio layer, the settings of its talk's studio file
(below): `deck.withStudio(studio)` gives the deck with that layer, which
wins over its own overrides, and `deck.playedOverrides` is what it plays
with. A host app, such as the launcher or the deck tool, sets the layer;
`deck.overrides` stays what the code gives, so a report can tell the two
apart.

A new setting is one member of `StudioSetting`, with the kind of key it is
for and the kind of value it holds. `Overrides` and its JSON, the studio
file, its git merge and the `presentor studio` commands take it from that
list; only the code that plays it reads it, with `valueOf`.

#### Studio timings

A talk's timings can also live outside its code, in `studio.db` in the talk's folder:
a plain SQLite file, committed to git, with one table of settings, a row
`(key, setting) -> value` each: the cells of the deck's studio layer. The
key names a stage, a beat or a mark; the setting says what is set: `hold`
for a stage (how long it stays up when the deck plays by itself), `speed`
for a stage (how fast its motion plays, such as `1.5x`), `length`
for a beat, `wait` for the time before a beat starts, `at` for a mark (its time within its beat). The package
`presentor_studio` reads and writes it (`StudioStore`); `ScriptKey`,
`StudioSetting` and `Overrides` come from the pure Dart package
`presentor_timing`, which `presentor` exports.

An agent works with it through `presentor studio`. Every write names the
setting. The examples use keys of the starlink example talk:

```sh
presentor list starlink TcpSlide          # every stage, beat and mark of a slide, with its
                                          # start and hold, length or at, from code or studio
presentor studio set starlink TcpSlide/drops hold=6s
                                          # the hold of a stage
presentor studio set starlink TcpSlide/drops speed=1.5x
                                          # its motion, half again as fast
presentor studio set starlink TcpSlide/drops hold=6s BackOnThePlaneSlide/thanks hold=4s
                                          # many cells, one play checks them all
presentor studio unset starlink TcpSlide/drops:hold    # back to the code
presentor check starlink                  # also settings no play reaches and merge
                                          # conflicts; exits 1 on any
```

`set` takes a key, then one or more `setting=value` for it, then the next
key: `hold` and `speed` for a stage key, `length` and `wait` for a beat key, `at` for a key ending
in `@mark`, such as `Launch/liftoff/climb length=1.4s` or
`Launch/liftoff/climb@arrive at=500ms`. A key without the `#round` of its
loops, such as `Launch/fall/bounce/drop` for `Launch/fall/bounce#2/drop`,
sets every round. An unknown key is refused with the nearest keys of the
talk, a setting its kind does not take with the settings it does, and then
nothing of the call is written. `unset` takes a key, for every setting of
it, or `key:setting` for one. `presentor list <talk> <where> --json` gives the same
as JSON, with `holdFrom`, `lengthFrom`, `waitFrom` and `atFrom` per stage, beat
and mark.

The open launcher (`presentor run`) reads each talk's `studio.db` itself,
in a background isolate, and plays a change, such as an agent's `set` or a
git checkout, within a frame, from the stage it shows. `list`, `check`,
`shoot` and `film` read the file too. A built app or a web page gets its settings through
the `PRESENTOR_STUDIO` define. No Dart copy of the file is committed.

`presentor build <talk> macos` builds a [standalone app](standalone.md) under
`build/apps/<talk>/macos` with that talk's assets and Studio audio. A
missing required sound stops the build. Desktop builds can play the sound
offline. Omit the talk name to include every talk in the folder.

A file of an older Presentor is brought up to date by the next `set` or
`unset`, before anything reads it. Every command that reads the file stops
with a message and the command that fixes it when it cannot: `presentor
upgrade` for a file of a newer Presentor, `git checkout -- <file>` for a
damaged one. The store keeps the journal of a save in memory, never in a
file next to it, so a git checkout can never have an old journal played
into its file; the cost is that a process killed in the middle of a save
can damage the file, and git's last commit is the copy to restore.

#### Choosing a version

You moved the title to the left. In another copy of the talk, someone moved it
to the right. When the copies come together, Studio keeps both positions until
you choose. That's **one choice** with **two versions**.

The same happens without Git. If the title changes in the file while you're
still dragging it, for example from a second Studio window, your position becomes
the current version when you let go. The other position stays available to
choose.

Click the number in the top bar to see the choices beside the slide. **6 to
choose** means you have six choices left in the talk. A small window shows just
the number. Use the arrows to move between choices without deciding yet. Choices
for the whole talk and items with no matching slide come first, followed by the
slides in order.

1. **Compare the versions.** Pause playback. Point to an available version or
   press Tab to reach its button. Look for **In preview**. **No change here
   now** means that the slide does not use that setting at this moment. Click
   the card outside its buttons to keep previewing after you move the pointer
   away. For audio, click the headphones when available. Previewing saves
   nothing.
2. **Choose what to keep.** Click **Keep this** for the current version or **Use
   this** for another one. Studio saves your choice right away and moves to the
   next one. **Undo** restores the previous value and reopens the choice in one
   step. **Redo** applies both again.

**Want to make your own version?** If you're previewing another version, the
first click on the slide or timeline returns to the current version. Then make
your edit. Your edit becomes the current version. Studio keeps the versions you
were comparing until you choose.

If the title has moved again, you may see an **Earlier version** as well as the
**Current version** and **Other version**. The earlier version is the one that
was in use when the two edits met. Later changes from others can add **Other
version 1**, **Other version 2**, and so on. Studio shows each distinct version
once.

For a list such as **Authors**, Studio marks rows added, removed, or changed
compared with the current version. Long comparisons can hide unchanged rows and
show their count. A long text starts at the words that differ; **Show all**
gives you the rest. You choose the whole list. To combine names from two lists,
edit the current list in **Settings**, then choose **Keep this**.

**Remove clip** takes the clip off the timeline. It also clears any remaining
choices about that clip, such as its volume. Studio names those choices before
you decide. The audio file stays. If the clip is already gone, a version of its
volume may be unavailable. **Leave out** keeps the clip off the timeline.

If the same item changes before Studio saves your choice, Studio leaves the
newer work in place. If there's still a choice to make, compare the versions
again. Undo and Redo also skip changes that would overwrite newer work.

**Several choices at once**

- **Keep all current versions** keeps the talk as it is and clears all remaining
  choices.
- **Use the other version when possible** uses the single **Other version** for
  each choice. If that version is already current, Studio keeps it. The button
  is off when there is nothing it can choose. If there are several numbered
  versions or the other version is unavailable, Studio tells you how many
  choices are left and opens the first one. It never picks an **Earlier
  version** for you.

One **Undo** reverses the whole action. You can present or export before you
finish choosing. The talk and the video use the current versions. A preview
never changes what goes into the video.

**Audio**

`presentor studio sound prune` keeps audio used by any version you can still
choose. If Git removed a file, Studio tries to restore it from Git history. When
a previous copy is available, `presentor check` prints the restore
command.

The folder's sound library keeps sounds and group changes from both copies
automatically. If both copies added the same audio under different names, the
library keeps the name already in use.

**How Git combines studio files**

Run `presentor setup sync` once in each clone. It registers a merge driver,
clean filter, and diff for `studio.db` in `.gitattributes`, configures Git
locally, and adds `studio.db-journal` to the ignore rules. `presentor check`
checks the setup.

The driver brings both copies and their common base to the latest supported
schema. It combines each table row by row according to `StudioTable`. An unknown
table, column, index, view, or trigger stops the merge and leaves the file Git
calls `ours` intact. This also happens if the driver can't read a database, the
schema is too new, or the result would break a constraint.

The driver takes additions, edits, and removals made on one branch and keeps
identical changes once. Different edits to the same cell, or an edit on one
branch and a removal on the other, need a choice. Sometimes two changes to
different fields can't work together. For example, a cut may start past the end
of the sound chosen on the other branch. In that case you choose between whole
clips.

Sounds are identified by their audio. A sound that one branch pruned stays in
the database if a clip or a version still under review needs it. See [Studio
clips](#studio-clips).

The driver keeps the changes it can combine. For a new disagreement it normally
keeps `ours` as the current version. Each choice gets a row in the `conflicts`
table. A `StudioConflict` records the table, row key, column (absent for a whole
row), common base, `ours`, `theirs`, and any additional versions in `more`.

A merge, rebase, or cherry pick carries forward choices that are still open.
Another merge can add versions. If one branch made a choice and the other left
the same choice open, the decision stands. If both chose differently, both
versions are available again. Keeping the current version counts as a choice
too.

The driver exits with status 1 when the result contains a new or changed choice
compared with `ours`. If only the other branch changed the file, Git can take
that file directly without running the driver. Its choices come with it, even
though Git doesn't stop.

**Choosing from the command line**

`presentor check <talk>` lists the choices. The report explains which side
Git calls `ours` and `theirs`. During a rebase, `ours` means the branch you're
rebasing onto plus the commits already replayed. `theirs` means your commit
being replayed. When the report shows a separate `now` line, that's the current
version. `show --json` includes that value in `now` and keeps the version data
and commands under `conflicts`.

Choose in Studio or use the printed command for the version you want. Each one
works as printed and leaves the version it names. **Keep current version**
clears the choice without changing the value. Where a version is unavailable, or
no command can write it, the report says so. The report quotes the arguments for
a POSIX shell. Writing a value from the command line clears the choices for that
value and lists the versions involved. An ordinary edit in the Studio window
leaves the choice open.

- For a timing, use `presentor studio set` with `key setting=value` or
  `presentor studio unset` with `key:setting`. A setting defined by a `Knob`
  works the same way, as `name knob=value`, once the file has a value or a
  choice for it.
- For a clip, the report can give `clip set`, `clip put`, or `clip rm`. Removing
  a clip also clears choices about its fields. For a pick, the sound comes from
  `pin` or `unpin`, sometimes after `clip put`. For notes, use the printed
  `note` command.
- `presentor studio resolve <talk> <table> <row key as JSON> [<column>]` keeps
  the current version for that choice, even if it has changed since Git combined
  the files.
- If no command can write a value, such as a setting from a newer Presentor, the
  report can offer `git checkout --theirs`. This replaces the **entire file**
  with their copy while Git has that side available. Review the other changes in
  the file before using it.

`presentor check <talk>` fails while choices remain. After you review the result, run the printed `git add`
command and finish the operation.

| Git operation | Finish with |
| --- | --- |
| Merge | `git commit --no-edit` |
| Rebase | `GIT_EDITOR=true git rebase --continue` |
| Cherry pick | `git cherry-pick --continue --no-edit` |
| Revert | `git revert --continue --no-edit` |

`git merge --abort` discards the merge result, including the choices it
introduced. `git diff` and `git log -p` show one `table key column value` line
per cell, including the choices. If the clean filter can't copy the database
under a lock, it fails and Git reports the error.

#### Studio clips

The studio file also holds the talk's sounds and clips. A sound is an audio
file in the `audio` folder of the talk's own folder, next to its
`studio.db` (also for a talk in a course folder, such as
`talks/networking/routers/audio/`), which git
keeps in Git LFS, one row of the `sounds` table each (`StudioSound`). A
sound is named by its content: the sha256 of its audio, which is also the
Git LFS object id, and its file is `audio/<sha256>.<format>`. The same audio added twice, or on two branches, is
one sound and one file, so audio never conflicts in git. Its row keeps a
readable name (the name of the file it came from), its format, its length
and where it sounds, without the silence at its edges, measured when it was
added. A clip places a sound on the timeline. Each row of the `clips` table
(`StudioClip`) records its track (`voice`, `narration`, `sound`, `pick` or `music`), its key, its sound,
an offset from the start of its key (negative to start before it, such as
to land an impact on its frame), a cut (`in` and `out`, within the sound,
for a pick within the library sound it plays), a gain in dB and how long it
fades in and out (`fadein` and `fadeout`). Many clips can play one sound.

A continuous recording uses `narration`. Its length leaves the stage holds
alone. The Voice lane shows both continuous recordings and stage takes.

A stage take (`voice`) is the one voice of its stage, keyed by it: a second voice on a stage
replaces the first, and two branches that each voice one stage conflict on
that voice. The voice leads: a stage holds until its voice ends (its offset
and its cut length), unless the studio gives the stage a hold of its own,
which wins. The hold is worked out where the studio file is read
(`StudioLayer`), so the open launcher, the commands, takes and builds
all use the same hold.

A sound clip on a beat plays every time the beat plays; one on a beat of a
loop under the key without its round, such as `Launch/fall/bounce/drop` for
`Launch/fall/bounce#2/drop`, plays every round, as many as the hold of the
stage gives it. Clips are placed by playing the deck: the presentation tells
the key, kind and moment of every stage and beat as it starts
(`Presentor.addCueListener`), at the tick it plays from, and tells nothing
of what a jump plays again to show its stage. One function (`placeClips`)
places each clip on the cues its key covers. The film mixes the clips of
the deck's timeline (`StudioTimeline.filmed`), the ones `presentor
list` shows and the launcher's studio plays, on the sample the
timeline gives them; the cues the film saw only check them, and the film
fails when the two disagree by more than a frame. Music plays on: a music clip, tied to a
stage or a beat, starts once, the first time its key starts (never again
on a later loop round),
and plays across stages until it ends or the next music clip starts, where
it fades out over its `handover`, 300 ms unless you set it. With `loop=yes` it
plays again from its start until then, and `until=<key>` stops it at a stage,
a beat or a mark. The film mixes every clip
into its audio with ffmpeg, voices, sounds and music, each on the sample of
its start, cut, at its gain, with its fades. The audio lasts as long as the film; a clip that starts before the
film or runs past its end is cut there, and the report says so, as it names
a clip that lies wholly outside the film as never heard.
`report.json` lists every sound under `audio`, with its key, loop round,
the moment its key started (`atMs`), its own start (`startMs`), how long
it plays (`playsMs`) and, for music a later piece took over, where it
fades out (`fadeAtMs`), and how long a clip fades by itself (`fadeInMs`,
`fadeOutMs`). A talk without clips films as before, without
audio.

```sh
presentor studio clip add starlink /time narration.mp3 track=narration id=main
presentor studio clip add starlink /clip/main chime.wav track=sound id=ding offset=12s
presentor studio clip add starlink /time score.mp3 track=music
presentor studio clip add starlink TcpSlide/drops drops.wav
                                          # the voice of a stage
presentor studio clip add starlink BackOnThePlaneSlide/thanks chime.wav track=sound offset=-40ms
                                          # a sound with a stage, 40 ms early
presentor studio clip set starlink TcpSlide/drops gain=-3dB chime offset=-20ms
presentor studio clip rm starlink chime
presentor studio sound prune starlink     # the sounds no clip plays, and their audio
```

`clip add` copies the file into the talk's own `audio` folder, named by its
sha256 (audio the talk holds already is reused), and measures its length
and audible bounds. Short PCM WAV files use a local meter. Other inputs
use ffmpeg and the decoded sample clock so encoder padding does not shift
a cut. A stage take uses the stage key as its id. Other recordings use
`id=` or a name made from the file name. Narration, effects and music can
start on a stage, beat or mark. A beat cues
each of its marks (`Launch/fall/drop@touch`) and its end, the reserved mark
`end` (`Launch/fall/drop@end`), so a clip keyed by one plays at that moment
and moves with it. An unknown key is refused with the nearest keys. `in` and `out` cut the sound (`auto` as its
track plays it: a sound where it sounds, a voice or music whole); an `out`
past the sound's end and a gain that is not a finite number are refused.
`fadein=1.5s` and `fadeout=3s` take a clip from silence to its own volume at
its start and back at its end, in a straight line. A clip shorter than its
fades fades in first and out over what is left. Music that a later piece
takes over fades out from as loud as it is at that moment.
`fit` says how long a sound lasts (`ClipFit`): `cut` stops it with its beat,
with a short fade, `stretch` plays it slower or faster so it lasts as long as
its beat or its `length`, and `whole` lets it ring out.
`clip set` takes a clip id, then its `key`, `track`, `sound`, `offset`,
`gain`, `in`, `out`, `fadein`, `fadeout`, `fit`, `length`, `loop`, `until` or
`handover`, then the next clip; a clip that leaves the voice
track takes an id made of its sound's name, and one that comes to it may
not take a stage that has a voice. `clip put` writes a whole clip, as a
merge conflict prints it, of a sound the talk holds; `clip rm` removes
clips. Neither `clip set` nor `clip put` sets the sound of a pick, which
only a pin does (`presentor studio pin` and `unpin`, below): a `clip put`
of a pick keeps the sound of the row it replaces. Each writes all of its rows or none.

For narration, sound effects and music, `key=/time` makes the offset an absolute time
in the talk. Use `key=/clip/<id>` to follow the start of a voice, sound
effect or music clip. For instance, `key=/clip/Launch/intro offset=200ms`
plays 200 ms after the voice on Launch/intro starts. A negative offset
plays earlier. The CLI uses the offset you specify or keeps the existing
offset. The inspector calculates an offset that keeps the current start.

An effect follows every occurrence of its parent. Music starts only once.
Chains can extend through a muted clip. Removing a parent in Studio or the CLI moves children to its own anchor and preserves their start times. A missing parent after a merge silences its
descendants until you restore it or choose another placement. The editor
and CLI refuse circular links. If a merge creates one, `studio check`
lists the unreachable clips. Voice takes stay on their stages. Automatic
picks belong to their beat cues and cannot be parents.

Sounds only grow on a branch: a sound and its audio stay when no clip
plays them any more, so a merge never loses a sound a clip plays.
`presentor studio sound prune` removes the sounds no clip plays and their
audio, on purpose, such as on the main branch; `presentor
check` names them as a note, never a failure. When a prune on one branch
removed audio the other branch plays again, the merge keeps the sound and
`check` prints the `git checkout` that brings its audio back. `presentor
list <talk> <where>` shows the clips of each stage and beat with their start,
and a hold a voice gives as from `voice`; `check` fails on clips whose key no
play reaches.

#### Automatic levels

Sounds, music and picks find their own level (`SoundBalance`), worked out from
what was measured, never a fixed gain: how loud the sound itself is, how loud
the talk's voice is, how long the sound lasts and what else plays with it. An
effect of half a second or less plays 7 LU below the voice, one of 3 s or
more 10 LU, and one between somewhere between. Music plays 6 LU below it.
Effects that play over each other share that room: two that sound as one
lose 3 dB each. The voice is the recordings on the voice and narration
tracks, which play as recorded; their own gain and mute move nothing else. A
talk without a voice evens its sounds to -18 LUFS.

A level is one value for the whole clip: nothing ducks while the talk plays.
The `gain` of a sound or music clip is a change on top of it, so 0 dB leaves it
automatic. The studio, its previews and a film use the same levels, and
`levelDb` in the JSON of a timeline says what each came to. Loudness is
measured on import for every format, of the loudest 3 s or the whole of a
shorter sound; opening the studio measures sounds that have none yet. A
sound without a loudness plays as recorded.

#### Sound kinds

A beat can hit sound kinds in place of clips: a kind names what a sound
is for, such as a whoosh, and the folder's sound library picks a sound of
it. Kinds are constants, one per kind, with an importance that sets how
loud they play; a kind is its name, so declare each once (`studio check`
warns of a name given two importances):

```dart
abstract final class Sounds {
  static const whoosh = SoundKind("whoosh", importance: SoundImportance.low);
  static const pop = SoundKind("pop");
  static const impact = SoundKind("impact", importance: SoundImportance.high);
}

yield ref.beat("rise", 600.ms, (time) => _height(1.0, time),
    marks: {"fastest": 0.5},
    sounds: [Sounds.whoosh.at("fastest")]);      // when it moves the most
yield ref.beat("land", 400.ms, body, marks: {"touch": 0.25},
    sounds: [Sounds.pop.at("touch"), Sounds.impact.atEnd]); // a mark, the end
```

Cue the moment the audience should hear, which is when they see it happen.
That is seldom the start of the beat: a move that eases in and out is
fastest halfway, a label that drops in lands near its end, and a light is on
only once it has faded in most of the way. Give such a beat a mark there and
hit that; the mark stays a handle in the studio's timeline. A bare kind, at
the beat's start, is for what shows at once.

The sound then lands on that moment by itself. Each sound has a hit
(`StudioSound.hit`), measured on import: the first moment within 1 dB of its
loudest, such as 360 ms into a whoosh that swells. A pick starts that much
before its cue, so the two fall together whichever sound of the group plays,
and swapping it needs no new offset. A kind that goes along with something,
such as a line that draws or a queue that fills, starts with it instead:

```dart
static const draw = SoundKind(
  "draw",
  landing: SoundLanding.start,
  ending: SoundEnding.beat,
);
```

With `ending: SoundEnding.beat` such a sound also stops where the beat does, so
a stroke is heard for as long as the line draws.

An offset moves the moment a pick lands on, and the timeline draws a line in
the clip there; `landsMs` in the JSON of a timeline is that moment and
`startMs` when the sound starts. Only picks move to their hit: a voice, a
sound or music the presenter places starts where they put it. A sound added
before hits were measured starts on its cue until the studio opens, which
measures it.

Each sound of `sounds:` is a clip the code declares on the `pick` track,
keyed by the cue it plays at: the beat's key for its start, a mark's key,
or the end's (`Launch/intro/land@end`); one kind to a moment. The film, the
launcher's studio and a talk presented with its sound on play the pick. The library is `sounds/library.db`
at the root of the talks folder, a studio file of its own (the same row
merge in git), its audio in `sounds/audio/<sha256>.<format>` in Git LFS,
and `sounds/CREDITS.md` written from it on every change. Every sound keeps
its loudness, measured in Dart over the part that sounds, where it is from,
its license and its author, and belongs to the group of one or more kinds.

```sh
presentor sounds starter                  # about 20 CC0 sounds of Kenney
presentor sounds add whoosh swoosh.wav source=https://example.org/swoosh license=CC0-1.0 author=Example
presentor sounds list
presentor sounds rm whoosh swoosh         # out of the group; kept until a prune
presentor sounds prune                    # the sounds in no group, and their audio
```

A cue of a kind plays a pick from its group: the cue's key seeds it, so the
same beat always gets the same sound, and a kind never plays one sound
twice in a row. A kind that plays again within 300 ms shifts its pitch by
10 to 30 cents, so a quick run of pops does not sound like a machine gun. The shift
is rendered once in Dart, by resampling the sound, and kept in the talk's
`build/pitched` folder by the sound's hash and the cents, out of git; the
studio and the film play the same rendered samples at their own speed.
Each pick plays at the level of an effect ([Automatic levels](#automatic-levels))
plus its importance: low -6 dB, normal 0, high +3 dB. That whole
level never lifts the sound's peak above -1 dBFS, so a quiet sound with a
loud peak, or an important one, stays a little under. The studio and the
film also limit their whole mix to -1 dBFS, so sounds that play together
never clip. A kind with no group, or
an empty one, stays silent. `presentor check` plays the talk and names the
kinds it hits that have no sounds, those a kit package declares among them. A
kind is its name across the folder, so without a talk `presentor check` also
warns when talks or beats give one kind more than one importance; each pick
still plays at its own beat's. Loudness is measured as
ITU-R BS.1770 sums channels, a mono sound as both sides, since the studio
and the film play it whole on each.

The talk's `studio.db` keeps only the presenter's changes to picks, as it
does for any setting: a row on the `pick` track keyed by the cue of a
sound, whose sound is `auto` or the hash of a library sound it pins. A pin
names the library's sound and copies nothing into the talk; `presentor
sounds prune` keeps every sound a talk pins, and `sounds/CREDITS.md` lists
every sound of the library, so every sound a film plays is credited.
`presentor studio pin <talk> <key> <sound>` pins the pick at a key to any
sound of the library, by name or hash, and `presentor studio unpin
<talk> <key>` leaves it to the library again. A pin or unpin of one round
of a loop whose pick a row of the loop's key sets (a key without
`#round`) gives that round a row of its own, with that row's offset, gain,
cut and mute, so only the round's sound changes. A pin is refused when the
pick's cut would keep nothing of the sound, and so is a cut of a pinned
pick past its library sound's end. `check` names a pick row no sound of a
beat hits, a pin of a sound the library lacks, and a pick whose cut keeps
nothing of its sound; each plays nothing. `presentor
sounds prune` refuses while a talk's studio file holds a merge conflict of
its clips or a row it cannot read, since either may pin a sound.
`clip set` gives a pick an offset, a gain, fades or a cut (`in`, `out`,
checked against its library sound), and every clip, a pick too, can be
`muted=yes`. In the launcher's studio a pick shows
on the sounds track named by its kind. Double click it, or press Change sound
in the inspector, to choose another: the panel beside the slide lists the
kind's own sounds first, then those of the talk, of the other kinds and of
Freesound, and takes an audio file. Each plays as you select it, with the
slide when Listen with the slide is on. Use here gives this moment the sound
and no other; Also add to every one of the kind has the library pick from it
everywhere. Automatic leaves the moment to the library again and No sound
here silences it. A moment whose kind has no sound yet, or that is muted,
shows as a dashed block with the name of the kind
(`StudioTimeline.silentHits`); click it for the same panel.
To play only a part of the sound, press Edit waveform, in the inspector or in
that panel once a sound is selected. The part you choose plays at the moment
of the pick, with its hit on it while the part holds the hit and from its
start otherwise. It no longer stops with its beat; Cut under Length has it do
so again.

#### Sound while presenting

A talk presented in the launcher on a desktop is silent until you turn its
sound on, with A or the speaker in the dock. Hover over the speaker to show
the mixer above it. On a touch screen, turning on sound opens it too.
With sound on, Tab to the speaker and then to a slider. The arrow keys
adjust its volume. Escape closes the mixer.
Use the icons or keys to toggle effects (E), music (U) and voice (V).
Voice starts off. Each slider adjusts the sounds already playing and the
ones to come, from 0% to 150%. Click the percentage to restore the original
level. Muting keeps the level. The app remembers the mix for each talk on
this computer (`LiveSoundSetting`).

The launcher plays script effects, sound beds, automatic beat sounds
and clips linked to a stage, beat or mark. A clip at a fixed time of the film has no moment in a talk
you pace yourself, so it stays silent, as does one that follows such a clip. A
switch whose part has nothing linked is dim. Link a clip by dragging it onto
the timeline's stages, beats or marks.

- **Effects** land on their moment as in the film. When pressing next leaves
  no time for the run up of a whoosh, it starts part way in.
- **Back** keeps the music and ambience of the stage in view. Speech,
  effects and their waits pause with the live visit. Moving forward in
  review plays effects with the movements you see. R resumes the saved
  visit. A jump or restart discards the paused effects and voice.
- **Next** while a stage still moves ends its movement and drops the
  effects it had still to play.
- **Music** is the piece that belongs to where the talk is, also after a jump.
  It plays on through the stages and fades over to the next piece. Turn on Loop
  for a piece that should last as long as you talk, set where it stops with
  Until, and how long the change takes with Fade over.
- **Voice** stops when you go on to the next stage.

Music and ambience that a slide chooses itself, such as a fire under a shuffle
of songs or stems that follow a signal, are in [music.md](music.md).

An app of your own can play the sound too: put a `LiveSoundScope` with a
`LiveSound` around the deck, and the keys and the dock use it. Standalone
desktop builds include the sound for live playback and the same controls.

#### Studio mode

The launcher has a studio for the video of a talk: press S while a talk is
up in `presentor run` on a desktop, and again to leave it, presenting on
from the stage at its playhead. The top bar holds the talk's name, panel
buttons and a toast that names what another process changed, such as an
agent's `presentor studio set`. The slide at the playhead sits between the audio browser
and the inspector. The timeline runs below it with a ruler and the tracks of the stages (the part a hold adds after the
stage came to rest hatched), beats (each on a row of its own while beats in sight overlap), voice (with its waveform), sounds and
music (with its waveform and the fade where the next piece takes over). The timeline is a
`StudioTimeline.filmed`, the one timeline `presentor list` prints
and a film follows: stages without a hold are paced as the deck's
`Autoplay` paces them, so every stage and clip is where the film puts it
and where `list` says it is.
Drag a divider to resize a panel. Double click it to restore its default
size. The top bar toggles the audio browser, timeline and inspector.
Reopening a panel keeps its size and selection until you leave Studio.
With the inspector hidden, selecting a clip puts its controls below the
tracks. The strip and inspector share the same undo and redo history.

The playback controls above the tracks stay available when the timeline
is collapsed. The clock runs continuously across every slide. Use the
outer arrows to jump between stages and the inner arrows to step by frame.
Click the ruler to seek. Drag the ruler or red playhead to scrub with sound.
Drag empty track space left or right to pan without moving the playhead.
Click the clock or press G to enter a time such as `02:13.480`, `4s` or
`250ms`. With nothing selected, the inspector lists the stage, beat and
audio at the playhead. Click a row to edit it. Select a stage to jump to
either boundary or set its end at the playhead while listening to narration.

Drag with the right mouse button anywhere on the timeline to select an
interval, or hold Shift and drag along the ruler. A right click without a drag
still opens the menu of a clip. During the drag the slide shows the side you
move, and the playhead stays where it is. Drag a grip
to change just one end, or press Escape during the drag to cancel. Loop starts
playing at its beginning and repeats it until you switch looping off.
Range fits the selection to the window. Fit shows the entire talk.
Scroll to pan, pinch to zoom, or hold Command or Control while scrolling
to zoom around the pointer. The selection and zoom belong to this session.
Export uses the whole talk unless you choose Selection.

Hold Shift, Command or Control and click sounds, voice or music to select
several, or drag a box around them from an empty part of the tracks.
Command or Control + A selects every clip, or those that start in the selected
interval. Drag one of them to move all: they keep the time between them, and
the one you hold does the snapping. Comma, Period, mute and Delete work on all
of them too, each as one undo. Automatic sounds move and mute along, but stay
on Delete.

Press M to leave a note, also while the talk plays: it waits while you
write and plays on once you press Enter. A note is about the selected sound
(without words it asks to replace it), else about the selected interval while
the playhead is in it or has not moved since you selected it, else about the
moment at the playhead. With several sounds selected you write once and each
gets a note of its own with those words, so each is answered, checked and kept
on its own. A note hangs on its
beat or sound, so it moves along when timings change. Notes have a row of
their own above the stages, and the inspector lists them when nothing is
selected. Drag a note to move it, or one of its edges to change the part it
covers, with the snapping of clips. A note on one moment gets a length that
way, and is about one moment again once dragged shut. A note on a sound goes
to the sound it is dragged over, or to that moment, and stays put once it was
answered. Delete removes the selected note. An agent reads them with `presentor studio notes <talk>` and answers
with sounds of the library:

```sh
presentor studio notes starlink           # every note, with its slide, beats and sound
presentor sounds add - tap.wav source=https://example.org/tap license=CC0-1.0 author=Example
                                          # a library sound for one place, in no kind's group
presentor studio note offer starlink 3 tap knock reply="Softer, less high end"
                                          # the first plays in place at once
presentor studio note done starlink 4 5   # these are done: they go
```

An answered note turns blue, to check. Shift M goes to the next one and plays
it with its slide. Choose another of the offered sounds or the one from before
to hear it in place, then keep it, which removes the note, or send it back
with what is still wrong. The sound from before stays in the talk until then.

Drop files on the audio browser to keep them in the talk, or on Voice,
Sounds or Music to place them immediately. Several files dropped together
play in sequence. A single take stays whole, including pauses. Drag a sound
from Talk or Library onto a track, or use its menu to insert at the
playhead. An explicit insert copies a library source into the talk.
Automatic picks still follow the library. Reusing the same file costs one
copy. Removing a clip leaves its source available. Click a source's play
button to hear it without inserting it.

Talk lists local files imported or recorded for this talk. Library lists
shared sounds from the workspace's `sounds` folder. Neither requires an
upload. Use `presentor sounds starter` to install the bundled CC0 library.

Select a source in either tab. Its waveform opens above the insert button, or
under its row when the panel is low. Drag a handle at either end to trim it,
or drag across the waveform to choose a passage. The arrow beside the name
folds the waveform away. With the list focused, I and O mark the
pointer position. Click In or Out to enter exact times. Click the waveform
to listen from there. Drag the name onto a track,
press Enter or use the insert menu to place it. Only the marked passage plays.
The original file remains available. Marks belong to the recording for this
Studio session. Reset clears them without changing earlier clips.
Each inserted clip saves its own cut in the talk.

Open **Media** with the arrows beside Talk and Library. Each recording appears
once, including a file shared by both tabs. Search by name, track, sound kind,
tag or collection. All audio lists what Freesound has below your own matches,
and Freesound in the sidebar lists only that. Save keeps a result in the
library; Add saves and inserts it. The sidebar shows counts for tags shared by several recordings. In a narrow
window the menu beside search holds these filters. Click Recording, Track
or Length to sort. Choose Select to add tags or collections to several rows
together. Editing tags replaces the filename suggestions until you reset
them. These edits never change which
sounds a cue can pick.

While Media is open, local FFmpeg analysis indexes recordings up to 60 seconds
long. Find similar ranks whole recordings by acoustic features. Suggested
takes mark sounds separated by quiet gaps. Voice, narration and music tracks
keep their continuous recordings. A suggested take sets the source marks.
Refine the edges and save a named selection with Save range. The arrow
beside Add chooses a track. Add inserts the selection at the playhead.
The recording menu offers Show in sidebar for dragging to another time,
Find similar and collection editing. With the list focused, Up and Down
choose a recording and Space starts or stops its preview. Longer recordings
still support manual marks and saved ranges. All but the Freesound search work
offline.

Tags, collections and named selections live in the workspace under
`sounds/media/<sha256>.json`. Copies of the same recording share these edits.
The disposable analysis cache lives under `sounds/build/media`.

In the inspector, the waveform opens the clip editor
and the times below it jump to the clip edges. The headphones in
the inspector play the edited clip from the playhead, or from the clip's
start if the playhead is outside it. Press Space to stop either preview.

A search goes on to Freesound by itself: half a second after you stop typing,
what you typed is sent there. In Library, Enter searches at once. In Media only
All audio and Freesound do so, the other filters stay on this device.
The results, CC0 sounds only, show in the panel, best first: how well they
match, how well they are rated and how often they were downloaded. Sounds many
people rated poorly are left out. You can also type what happens on the slide,
such as `queue fills up`. When that finds little, Studio searches for sounds
that fit it too and shows their names above the results: choose one to see only
its sounds. On a Mac with Apple Intelligence the system's own language model
names them, on the device. Everywhere else Studio searches for each word by
itself. More like this, on a result you play, lists the sounds that sound most
like it.

Play streams an MP3 preview, so a long one starts at once, at about the level
it will have in the talk. Click its waveform to listen from there, also where
it has not come in yet.

Turn on the slide button above the search to hear sounds with the slide. Play
then runs the talk from a second before the playhead, and the sound, yours or
a Freesound result, starts at the playhead. The talk plays on for a second
after the sound, and then the playhead goes back. Where a sound is chosen for a
moment of a slide, it first plays the movement there to its end.
Nothing is placed or saved.
The bookmark beside a result saves that preview to the folder's sound library, in the group
`freesound` with its source, license and author, so every talk of the folder
has it. It is then chosen, ready to drag or insert. Inserting copies it into
the talk as any library sound. Save and insert, below a result that was played,
does both in one press.

The plus button on the row under the mouse inserts that sound at the playhead.
On a Freesound result it saves the sound first.

The menu beside Freesound keeps the results short. Studio uses
`FREESOUND_API_KEY` from the launcher's environment. API key in that menu
saves another one in the system's secure storage, which then goes first in
every project on this device, or removes it. On Linux that takes libsecret,
and building the launcher its development files (`libsecret-1-dev`).
Freesound's API terms apply separately from the sound license. Check those
terms for commercial use. Local editing and export need no key.

Click a Voice, Sounds or Music label to mute that lane in the preview.
Option or Alt click to solo it. Repeat to restore the previous mix, or
right click and choose Hear all tracks. These changes last for this session.
Export starts with all tracks and offers the preview mix as a choice.
Muting an individual clip in its menu is a saved edit and affects the film.

The ruler, stages and beats stay on top while the tracks below them scroll.
Sounds that play at the same time each get a row of their own.

| Gesture | Action |
| --- | --- |
| Two fingers left or right, or Shift and the wheel | Move through the time |
| Two fingers up or down, or the wheel | Scroll the tracks |
| Pinch, or Command or Control and scroll | Zoom the time at the pointer |
| Option or Alt and scroll | Make the rows of the track under the pointer taller or lower |

Without a trackpad or keyboard, drag an empty part of the tracks to move
through them, and drag the line below a track's name to change its height.
Double click that line to put the height back.

Select a sound or music clip and drag the white dot at either top corner
inwards to fade it in or out. Drag the dot back to take the fade away, or type
the seconds in the inspector. The wave takes the shape of the fade.

Drag the bracket outside either edge of a sound to change how long it plays,
also of an automatic one. A line below it shows the length of its beat, which
the bracket catches. Length in the inspector says how: Cut ends the sound
there, Stretch plays it slower or faster to fill the time, and Whole lets it
ring out. The fades stay with the edges.

Speed in the inspector plays a sound or music slower or faster at its own
pitch, from 0.25 to 4 times as recorded. Drag the slider, which catches the
mark at 1×, or click the number to type one. An automatic sound still hits on
its moment, and one that its beat cut off keeps the part you heard. Trimming in
the waveform keeps the speed; dragging an edge on the timeline sets it. A split
keeps the fade in on the first piece and the fade out on the last.

Drag a clip up or down to change tracks. Moving a stage take to another
track preserves the stage timing. To let a recording set the timing of a
stage, select it on Voice and use the stage take action when that stage
has no take. Use a clip's context menu to split, duplicate or mute it.
A split keeps both pieces on the same source and at the same speed. Music that
loops cannot be split. Select a range on the ruler
and press Delete to lift only that part of the selected clip. The gap stays
in place and the other tracks keep their timing.

| Key | Action |
| --- | --- |
| S | Open or close the studio |
| Space | Play from the playhead, every clip at its placed time, or stop |
| Left, Right | Pause and step back or forward one animation frame |
| G | Go to a time |
| I, O | Mark the start or end of a selection, including during playback |
| Command or Control + A | Select every clip, or those of the selection |
| M | Leave a note on the selected sounds, the selection or the playhead |
| Shift + M | Go to the next answer to check, or else the next note |
| Command or Control + I | Import audio into the talk |
| Command or Control + B | Split the selected clip at the playhead |
| Command or Control + D | Duplicate the selected clip |
| Delete or Backspace | Remove the selected note, lift a selected interval or remove the selected clips |
| Home, End | Seek to the start or end |
| N | Toggle snapping. Hold Option or Alt while dragging to bypass it |
| Escape | Return from the waveform, clear the range, or deselect an item when there is no range |
| Comma, Period | Nudge the selected stage's end, beat's end, clips or note by 10 ms |
| Z, Shift Z | Undo, redo |
| R | Record a voice take on the selected stage, or stop |

Drag a beat to the right to have it wait longer before it starts, without
a stage of its own: a thin line shows the wait, and the beats after it, the
clips that follow them and the end of the stage move along. Drag it to
the left to shorten the wait. A stage held longer than its motion
keeps its length while the wait fits. These waits line the motion up with
the voice, so they play in the studio, in a film and in a deck with
`Autoplay`. When the presenter presses next, a beat starts after the wait
its code gives it, or at once without one.

Drag a clip up onto a stage, a beat or a mark to link it, so it follows
that moment from then on. Hold Shift to link it to another audio clip. A
chain of clips moves together. Placement in the inspector offers the same choices and Fixed
time. Search longer lists by name or time. Changing the attachment keeps
the current start time. Reset offset aligns the clip with its attachment.
A horizontal drag changes only the offset. The magnet catches nearby cue times, clip edges and
the playhead.

Double click a voice, sound or music clip, or press Edit waveform for any
sound, to replace the tracks with its waveform. Drag an edge to trim while keeping the remaining samples in
sync, or drag inside to slip the audio under fixed edges. Space plays
the selected clip. Escape returns to the previous talk position. The
inspector and waveform share one undo history, and Speed works in both. Use the zoom buttons to
inspect a short passage at the playhead. The waveform ruler uses time
within the original file, as do the clock and G. Comma and Period slip by
10 ms in this view. Fit source reveals audio outside the cut.
In the waveform, the outer playback arrows jump to the clip edges.
Volume shows how loud a clip plays, in dB. The mark on the slider is its
automatic level, or 0 dB for a voice, which plays as recorded. The slider
catches there, and the line below says how much louder or softer you made it.
What is saved is that difference, so the clip still follows the voice. Click
the value to type one. The reset button goes back to the mark. Use the scissors to split at the playhead.
Press Enter to apply a typed time or volume, or Escape to discard it.

Export renders locally with ffmpeg. Wide windows show a still using the
chosen theme, at the playhead for the full talk or the opening frame for a
selection. Select 60 or 30 fps directly, or open More for lower frame rates.
Choose an MP4 for playback or a lossless MKV master. Advanced options include the slide theme and the
Voice, Sounds and Music tracks. Turn all three off for silent video.
If a recording continues beyond the talk, use Extend final stage in the
inspector to include it. While it runs, Export says which of its three steps
it is at, how much of the video is drawn and about how long that still takes.
A failed or cancelled Studio render leaves an existing movie in place.
If you still have [choices to make](#choosing-a-version), **Export video** shows
how many are left in the whole talk, even when you export a selection. Click the
message to close the window and review the first choice, or export now with the
current versions. `presentor film` prints the same message once to standard
error. Studio shows it in the window instead of printing it again. A recording
uses its own settings, so you won't see the message when you export a recording
or pass `--take`.

```sh
presentor film launch --output launch.mp4
presentor film launch 2s..12s --audio voice,sounds --output excerpt.mp4
presentor film launch --audio none --output silent.mp4
presentor film launch --take /path/to/recording --output performance.mp4
```

For a [recorded performance](takes.md#exporting-a-film), use **Export film**
in the take editor or pass its local folder with `--take`. With 3D that
[can take hours](#looking-at-slides-headless). The range then uses the edited
performance clock. Other exports use the talk clock. What comes before the range is played in full, so a
part looks as it does in the whole film. The later it starts, the longer it takes
before the first frame.
A clip already playing at the start of the
range continues from the corresponding point in its recording. The end
is exclusive. Studio and the renderer use `StudioTimeline.filmFrames` to
round the selection to output frames. A short selection always gets at
least one frame. A full export keeps the last partial frame. Voice includes
stage takes and continuous narration, and Sounds includes automatic picks.

Dragging a stage edge, beat, beat edge or clip previews the timing of the
whole talk. Release to save it as one undoable change. Cancelling the
gesture discards the preview.

Every committed edit writes `studio.db` at once, as the `presentor studio` commands
do, so `presentor list` sees it and the open launcher plays it:
dragging the end of a stage sets its `hold`, and shorter than its motion
also its `speed`, so all that moves in it plays faster and still ends with
the stage; dragging it out again first slows it back to its own speed. With
Shift held only the border with the next stage moves and everything after that
one stays in place: the next stage gives up what it is held at rest first and
then plays faster, or is held longer. The
end of a beat sets its
`length` (for every round of a loop), the beat itself its `wait`, and a
clip its `offset`; the inspector sets a hold, a speed, a length or a wait by value or gives it back to the code,
and a clip's offset, volume, fades and cut (`in` and `out`). Each edit is one
change written in one transaction (`StudioStore.update`, the one way
anything writes the file: every `presentor studio` command writes through
it too), which works out the change from what the file holds as it
writes. A command that changes a clip, such as `clip set`, so never writes
over a studio edit made in between, and an edit of a clip writes only the
fields it changes, as a patch of those columns (`RowEdit.patch`): a nudge
of its offset keeps a gain an agent just set, and a patch whose row no
longer reads, such as a cut past the end of a sound an agent just set,
is skipped. What writing a change does is one pure function
(`StudioRows.apply`), which the store writes in its transaction and the
studio shows before the file gives it back, so the studio never shows an
edit or an undo the file then skips. What the rows hold as a deck plays
it is read one way (`StudioRows.layer`), by the store, the commands and
the launcher alike. A studio opened before the file's first read shows
the layer the talk's build carries and plays its edits on the rows of
that layer (`StudioRows.of`), so the first read is no outside change
unless the file holds something else. A command whose edit the file
skips says what it wrote, then names the skipped edit and exits with 1.
The launcher writes on the isolate that reads the file, one store per
talk, so the UI thread never waits for a write, and each edit comes back
in the order the file changed: the studio's own edit, such as while a
nudge key repeats, is never shown as another process's change, and a
change another process made in between still gets its toast. Undo and
redo write a cell or clip back only where the file still holds what the
edit wrote; what another process changed since stays, and a toast names
what was skipped. An undo or redo that cannot be written keeps its place.
The studio plays its clips live with
flutter_soloud on the mix plan a film's ffmpeg mix follows (`ClipMix`):
each clip of a play starts on its own sample, from its cut, at its gain,
and fades as the film fades it, from as loud as it is where the
playhead starts inside a fade. A sound whose audio file is missing or not
pulled stays silent while the other clips play, is named once in a toast,
and plays, and shows its waveform, once its file is there.

R records a voice take on the selected stage with the microphone (the
launcher's macOS runner asks for it with the reason in its `Info.plist`).
The take is a WAV, measured in Dart by the file's owner in the background
isolate (a minute of take is about a tenth of a second of work, kept off
the frames), added as a sound by its content into
the talk's `audio` folder, as `clip add` does, and placed as the stage's
voice; a stage that has a voice asks before the take replaces it, and
undo brings the old voice back (its sound stays until a prune). Closing
the studio while it records (S, its button, leaving the talk, quitting the
app, or the app going away) keeps the take as the stage's voice and turns the microphone
off; the studio opens its audio and microphone on S and lets go of them
only after that, each even when another fails to (the failure goes to the
log, and the studio still closes and the app still quits). A take that cannot be written, such as while a checkout
replaces `studio.db`, stays in the talk's `build/studio_takes`, and the
top bar says where and the `clip add` command that adds it. A recorder
that does not start says why in the top bar.

Only a launcher run from a talks folder on a desktop (`presentor run`) has
a studio, and `presentor run <talk>` opens one for that talk alone: a built app and a web page have no studio file to write, so S
does nothing there.

### Timing and rehearsals

Plan the time of a talk in code, next to its notes: the whole deck with
`plannedDuration`, and any step with `ref.plan`, from the press that starts
the step to the next one. Steps without a plan share what the deck's time
leaves.

```dart
final deck = Deck(
  title: "Switches",
  plannedDuration: const Duration(minutes: 45),
  slides: [...],
);

Iterable<Script> script(AnimationRef ref) sync* {
  yield ref.stage("frame", (ref) sync* {
    ref
      ..plan(const Duration(seconds: 40))
      ..say("A frame starts at the left computer.");
  });
}
```

The talk clock starts when you first move on from the step the deck opened
at, so waiting for the audience does not count. Press it in the presenter
view to pause, resume or restart it. The presenter view says next to it how
far the talk is ahead or behind its plan, and shows the time on the current
step against that step's plan. A paused clock stops all of these.

To rehearse, pick Start rehearsal from the clock in the presenter view. A
red dot shows while it records, from the next step on, until Stop
rehearsal; a pause leaves time out. Talks started with `presentor run` record into
`rehearsals.json` in their folder: the time spent on each step, run after
run, and the plan. Commit it with the talk. The presenter view shows the
time usually spent on each step, and `presentor list <talk>` prints for every
step its plan and its usual time (the median of the latest five runs).
`presentor check <talk>` names the steps that run well over or under their
plan. Use them to decide what to cut and what to give more time.

### Playing on its own

A deck can press next by itself, for a film, a kiosk or a loop on a
screen: every stage stays up for its hold in the deck's `Overrides`. A stage
without a hold falls back to the time its `ref.plan` gives it, a rehearsal
budget autoplay borrows, or to `step` when it has neither, and after the
last stage it starts over. One rule, the `StagePacing` of the deck's play,
says when next is pressed for every stage (going back, jumping, seeking and
the steps of a `Playthrough`): the hold when there is one, else what the
pacing gives, and never before the stage rests. Time in a play is
counted in whole frames of a sixtieth of a second: a stage stays up a
whole number of frames, the next starts on that frame of the talk, and
only at the edge does a frame become time (`Animator.timeOf`, the
microsecond at or below the sixtieth), so the play, the studio's timeline,
a presentation and a film press next on the same frame however many stages
came before. A step holds its frames as counts (`ScriptStep.startFrame`,
`restFrames`, `lengthFrames` and `endFrame`, counted from the frame its
chapter starts on, `origin`); `start`, `duration`, `length` and `end` are
those frames as time. A presentation plays whole frames too: each tick
plays the frames nearest to the real time that passed, so on a screen
faster than 60 frames a second the slides still move 60 times a second,
and a press of the presenter starts the next stage on a whole frame of
the talk, within a sixtieth of a second of the press. Opening a deck at
a late stage then shows exactly what clicking through to it shows. A
presentation with autoplay plays the deck through with `autoplay.pacing`,
so autoplay presses next where each `ScriptStep.length` of its play says,
and a film never lands a frame late. Thumbnails and jumps without autoplay
use `StagePacing.afterRest()`, which presses at the rest:

```dart
Deck(title: "Tour", autoplay: const Autoplay(step: Duration(seconds: 3)), slides: [...]);
```

A stage whose motion still plays when its time is up moves on once it
rests. Next and back still work; the time then counts from the stage they
land on. `Autoplay(loop: false)` stops on the last stage.

### Starting on a slide

While working on a slide you can open the deck right there:

```dart
Presentation(initialSlide: 7, initialStage: 2, slides: [...]);
```

or without changing code: `flutter run --dart-define=PRESENTOR_START=7:2`.
Slides and stages count from 0. In debug builds the deck also remembers
where you were and continues there after a hot restart. A hot reload
replays the current slide up to the same stage, so changes to its script
show at once, and it stays on that slide when slides are added or removed
around it. Going back from any of these starts works as usual.

A deck is one script over one world: every slide is a chapter that plays on
what the slides before it left in the signals. Opening the deck at a slide,
jumping to one and going back all start from the world at the start of that
chapter, which the deck's `Playthrough` computes by playing the earlier
slides a frame at a time, as if next was pressed the moment every step came
to rest. So a slide never has to restore what an earlier slide set up, and
thumbnails, tests and the `deck` command show what the audience sees.
Nothing measured from the layout is part of that world (layouts resolve
what the signals name each frame), and a loop a script starts ends with
its slide.

The first of these that is set wins: the `--dart-define`, `initialSlide`,
the remembered position, the first slide. Pass
`positionMemory: PositionMemory.none` to turn remembering off, or
`PositionMemory.debugFile("my_talk")` to give each presentation in one app
its own memory.

Back opens a review of earlier material. Advancing to the parked stage
normally resumes the live visit at the point where it was left. Set
`reviewAdvance: ReviewAdvance.replay` on the deck to play that stage
from its start on Forward. A slide can override `reviewAdvance` with
either `ReviewAdvance.resume` or `ReviewAdvance.replay`. An explicit
`returnToLive()` still resumes the saved moment. Use `restartStage()` to play the stage anew.
A deliberate `jumpTo` abandons the parked position.

### Quizzes: players and scores

Import `package:presentor/quiz.dart` and install the optional `Quiz`
extension. The presentation host has no player, question or scoring rules.

A deck can keep score of who answers its questions right, such as in a
quiz run from a laptop with a clicker. The first nine players have digit
shortcuts. More players can use the presenter controls. Give each player
a colour and optionally a set of portraits.

```dart
Deck(
  title: "Family quiz",
  extensions: [Quiz(players: [
    Player("red", color: const Color(0xFFE5484D), faces: [
      const AssetImage("assets/red_1.jpg"),
      const AssetImage("assets/red_2.jpg"),
    ]),
    const Player("blue", color: Color(0xFF3E63DD)),
  ])],
  slides: [...],
);
```

A slide that takes answers asks a `Question`, worth one point unless it
says otherwise. A slide class asks it in a getter, and any slide, such as
a template, asks one with `withQuestion`:

```dart
class Capital extends Slide with QuestionSlide {
  @override
  Question get question => const Question(points: 2);
  ...
}

BigTextSlide(id: "riddle", text: "...").withQuestion(const Question());
```

While such a slide is shown, digit 1 marks the first player as having
answered it right, 2 the second, and so on; pressing the digit again
unmarks them. 0 and digits past the last player do nothing, and typing a
slide number to jump there is off on these slides (it stays on every
other slide). To open scoring only after a reveal, use
`Question(accepting: (read) => read(revealed))` with a boolean signal.
While it is false the player buttons stay hidden and digits do nothing.
Scores keep the points awarded at the time of each answer.
Use stable player and question IDs when labels or slide order can change.
Each award starts its own celebration. The player's portraits appear
in turn on a card with their name and the points, in the slide theme.
`Quiz(celebration: (context, celebration,
progress) => ...)` builds your own in its place; `progress` runs from 0 to
1, and `PlayerCelebration` is the default to wrap or reuse. Unmarking
shows nothing. The presenter view shows every player's face on a slide
that takes answers, lit when marked; a click there marks or unmarks them
too.

Slides read the scores with `Scores.of(context)`, which rebuilds them when
a mark changes: `totalOf(player)`, `markedOn(slide.id)`, `isMarked`, and
`ranking`, every player with their total and rank, highest first, ties
sharing a rank. `Scoreboard()` is a ready made ranking: each player on a
card with their face, name, a bar of their total and the total, gliding
to their new place and counting to their new total when a mark changes.
A still of a slide, such as a thumbnail or `presentor shoot`, shows
the deck's players with nobody marked.

The marks are written to a file on every change, so a crash or a restart
in the middle of the show keeps them: `scores/<deck title>.json` in
Presentor's settings folder (on macOS `~/Library/Application
Support/Presentor`), in debug and release builds. Shift + Backspace clears
every score, after asking: the dock asks to press it again, and only a
second press within three seconds clears them. Choose another place with
`Quiz(memory: ...)`, such as `ScoreMemory.file(path)` or `ScoreMemory.none`.
See [quiz.md](quiz.md) for awards in scripts and your own celebration.

### Video

Back shows the poster and releases the player. On return a playing clip
seeks to its last reported position before it starts again. The precision
of that position depends on the video plugin. A fresh play starts at zero.

The `presentor_video` package shows video files on slides: a `.mov` or
`.mp4` on disk or an asset, on macOS also HEVC such as the clip of an
iPhone Live Photo, with sound. It needs the `video_player` plugin, so it
is a package of its own and `presentor` stays free of plugins. Declare a
`VideoClip` once, like a signal, show it with a `VideoView` and play it
from the script:

```dart
import "package:presentor_video/presentor_video.dart";

final party = VideoClip.file(
  "/Users/presenter/Movies/party.mov",
  name: "party",
  poster: FileImage(File("/Users/presenter/Movies/party.jpg")),
);

class Party extends Slide {
  @override
  String get id => "Party";

  @override
  Widget build(BuildContext context) => VideoView(party);

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("still", (ref) sync* {});
    yield ref.stage("play", (ref) sync* {
      yield party.play();
      yield party.untilEnded(ref, atMost: 4.seconds);
      ref.say("And that was the party.");
    });
  }
}
```

The clip waits frozen on its first frame until `play()` sets its `playing`
signal, then plays from the start; `stop()` freezes it on its first frame
again, and so does going back to a stage before it played. `loop: true`
starts it over at its end; `volume` runs from 0 to 1. A clip that does
not loop sets its `ended` signal once it played to its end, or at once
when it cannot play, and `untilEnded(ref, atMost: ...)` waits for that.
Give `atMost` the clip's length or a little more: the clip only plays in
the live presentation, so the deck's play through, jumps and stills wait
the whole `atMost`. Stills of the slide (thumbnails, the presenter view,
golden tests and `presentor shoot`) never open the video: they show
the clip's `poster`, or a plain stand-in without one. Live, the poster
stays under the video until its first frame is there. `VideoView(clip,
secret: true)` makes the clip a secret: it plays on silently behind a
blur while the secrets are hidden (see "Secrets").

When a clip accompanies a timed animation, give the clip a clock such as
`syncTo: (signals) => signals.read(wordsElapsed).seconds`. The player reads
it when starting and before restoring sound on a reveal. If the clip is
more than 50 ms out of step at reveal, it seeks before restoring sound,
allowing for the startup delay measured during muted playback. Clips
without a clock keep their own playback position.

A film of a recorded take samples a bundled `VideoClip.asset` with
`syncTo` at each frame. Drive that clock from the script and let it stop
at the length of the clip to hold its last frame. `TakeVideoFrames`
supplies those pictures to `VideoView` during export. Protected video
stays on its obscured poster unless the film includes private content.
Files outside the bundle and clips without a clock use their posters.
Use a sound lane for audio that should be in the recorded mix.

### Secrets

A presenter who must not see some content yet, such as the photos of a
show or the answers of a quiz, can still run the deck to feel its flow.
Mark that content as a `Secret` and give the deck `secrets: true`:

```dart
const Deck(title: "Quiz night", slides: [...], secrets: true);

Secret(child: Text("Paris", style: theme.display))   // the answer
Secret.image(const AssetImage("photos/team.jpg"))     // a photo
Secret.blurred(child: myPicture)                       // any picture
```

Every time the app starts, the secrets are hidden. `Secret` shows a
neutral block the size of its content with a small lock mark, which suits
text; `Secret.blurred` and `Secret.image` blur the picture so heavily that
only its colours are left, with a lock mark in the middle; the blur is part
of the picture, so it holds still while the picture moves or turns. The
slide keeps its layout, and the content stays built underneath: a video
plays on, and it shows at once when revealed. A slide that wants a text
of its own in place of an answer reads `SecretMode.hiddenOf(context)`,
which rebuilds it when the secrets are revealed. The faces of players
([Quizzes](#quizzes-players-and-scores)) are secrets too, and so is a
`VideoView(clip, secret: true)`.

While the secrets are hidden, the dock shows a lit lock, and the
presenter view a "Hidden" pill. Shift + H reveals them after asking: the
dock and the presenter view ask to press it again, and only a second
press within three seconds shows them, since what is seen cannot be
unseen. One more press hides them again. Nothing remembers a reveal, so
the next start hides them again. The overview and the pictures of what
comes next in the presenter view stay hidden after a reveal too, so a
presenter who plays along does not see an answer before the room does.
Wrap a secret in a [Disclosure](presenter.md#what-previews-may-show)
to allow previews to show it once the audience has seen it. Give the
question and answer separate IDs so seeing one never unlocks the other.

Stills draw the secrets hidden: thumbnails, the launcher, golden tests,
`tester.take` and the commands. `presentor shoot <talk> --reveal`
(`list`, `check` and `film` take it too) draws them as they are, as does
`deck.copyWith(secrets: false)` in a test. A deck without `secrets`
shows every `Secret` as it is, and Shift + H does nothing there.

A note that gives an answer away is secret too: `ref.say("It was Paris!",
secret: true)`. The presenter view shows "A secret note" in its place while
the secrets are hidden, and after a reveal until its step is reached.
`presentor list` covers it as well, unless it is given `--reveal`.
The timings and the other notes are the same hidden or not.

### Actors that stay between slides

What should flow from one slide into the next is an actor: something that
can be seen, declared once like a signal, with its state in signals, a view
that draws that state, and the moves that bring it on stage and take it off.

```dart
final card = BoxActor(
  "card",
  Place.rect(const Rect.fromLTWH(200, 100, 600, 400)),
  (context) => const SlideCard(),
);

// script() of one slide
yield card.enter();

// script() of a later slide: the card is still there
yield card.to(Place.rect(const Rect.fromLTWH(0, 0, 1920, 1080)), 800.ms);
yield ref.leaveOthers([card]);
```

The deck draws one world: the actors on stage (`Cast.onStage`), in the
order they entered. Who is on stage is a signal, so it comes back with
everything else when the presenter goes back or jumps. An actor that
entered stays, over every later slide, until a script makes it leave;
`ref.leaveOthers` clears what earlier slides left without naming it.

An actor comes and goes in one of a few ways: `enter()` fades it in
(`enter(Entrance.item)` rises it in, `Entrance.pop` grows it in), and
`slideIn(place, 400.ms, offset: Edge.left.offset(40))` slides it in from
beside its place. It goes with `leave()` (a fade), `popOut` (it shrinks a
little while it fades) or `slideOut(400.ms, offset: Edge.left.offset(40))`,
the mirror of `slideIn`: it slides away while it fades, and off stage it
stands where it was again.

Where a set of actors stand is a pose. Declare the poses of a stage once
and go from one to the other in one line, so no scene keeps progress
signals of its own between two places:

```dart
final resting = Pose([card.at(byQueue), chart.at(belowQueue)]);
final zoomed = Pose([
  card.at(Place.rect(const Rect.fromLTWH(440, 330, 1410, 520))),
]);

yield zoomed(1400.ms);
yield resting(900.ms, curve: Curves.easeOut);
```

An actor a pose does not name stays where it is, and every actor moves
from where it stands, so a pose can be struck from any picture. A
`BoxActor` stands at a `Place`: a slot in a page (below) or a rect;
subclass `PlacedActor<P>` for a place of another kind, such as the head and
pitch of a rail.

#### Slots: the page says where, the script says who

An actor mostly stands somewhere in the layout of a page: left of a
network, in the right half below the title. The page keeps that room free
with a `SlotBox`, laid out like any widget, and the script names the slot.
Nobody measures a rect.

```dart
/// Where Anne stands left of the network her message crosses.
final byNetwork = Slot("anne by network");
final byComputers = Slot("anne by computers");

final anne = BoxActor("anne", byNetwork, (context) => const Anne());

// build() of the network slide: the room is as large as Anne's view
Row(children: [SlotBox(byNetwork, of: anne), const Network()])

// build() of a slide whose board fills what is left below the title
SlideFrame.titled(child: SlotBox(belowTitle))

// script(): one line, no rects
yield anne.slideIn(byNetwork, 280.ms, offset: Edge.left.offset(18));

// turn() of the next slide: Anne steps aside as the page turns
Turn turn(AnimationRef ref) => Turn.slide(beside: [anne.to(byComputers, 600.ms)]);
```

The slot an actor stands in is the state, a value in its place signal like
a rect is, so a jump and a step back restore it exactly and a deck is still
played without building a slide. The world looks up where the slot is each
time it lays out and each time it draws. What holds:

- **Who owns the size.** `SlotBox(slot, of: actor)` is as large as the
  actor's view wants to be in the constraints the page gives the box, so
  the page flows around the real thing. `SlotBox(slot)` fills the room the
  page gives it (wrap it in an `Expanded` or a `SizedBox`), for an actor
  that fills a region. For `of`, the view is built and laid out a second
  time inside the box to measure it, never drawn, so the room is kept
  before the actor enters; such a view must not hold a `GlobalKey`.
- **The view and its room agree in every frame.** The view is laid out at
  the size of its slot within the same layout that gave the slot that
  size, whichever changed: the view grew by a signal (`of`), the page
  resized the slot, or the page started showing it. No frame lags, none is
  asked for, and nothing is drawn stretched.
- **A box that is not the view's size.** On its way between two places of
  different sizes an actor stands in a box between the two. One rule, for
  that box and for any other: the view is laid out at the size of its box,
  so a card flows into a side as it grows. A view with a size of its own,
  which cannot be laid out smaller, says so with `fit`: it is laid out at
  the size it wants and drawn as one picture in its box, as a `FittedBox`
  draws it, so a number that unfolds while it walks from a small room to a
  large one is drawn scaled down for a while and never overflows. At rest
  in a room it sizes itself, it is at its own size.

  ```dart
  final byte = BoxActor("byte", writtenOut, fit: BoxFit.scaleDown,
      (context) => PlaceDigits(number: byteNumber, look: byteLook));
  ```
- **The actor is drawn on the slot in every frame**, also while the page
  under it slides, scales or lays itself out again: the place is worked out
  when the frame is put together, without asking for a frame. On its way
  from one slot to another (`to`, a `Pose`), it stands part of the way
  between where the two are at that moment, so it arrives at a slot of a
  page that is still sliding in together with that page.
- **A slot that nothing shows.** An actor whose place names a slot that no
  page on stage shows is not drawn and takes no hits; it is never drawn
  somewhere else instead. It shows again in the frame the slot does. While
  a page turns, the page before is still on stage beneath the new one, so
  an actor can leave, or walk to a slot of the new page, in the turn's
  `beside`. When two pages on stage show the same slot, the one on top
  counts.
- **Layout checks see it.** `presentor check` and `take.frame()` report the actor
  where it is drawn, in the order it is painted. The slot itself is not a
  named part.

**Who draws the actor, and so what can cover it.** One rule: an actor that
stands in a slot whose box is `SlotDepth.inPage` is drawn by that box, as
part of the page's picture; every other actor is drawn by the world, over
every page. An actor stands in a slot while its place is the slot itself,
not beside it (`shift`) and not on its way to or from it.

```dart
/// Where Anne stands left of the servers.
final byServers = Slot("anne by servers");

// build(): the table is a later child of the page, so it covers Anne
Stack(
  children: [
    Align(
      alignment: const Alignment(-0.8, 0),
      child: SlotBox(byServers, of: anne, depth: SlotDepth.inPage),
    ),
    const _DNSLookupPopup(),
  ],
)

// script(): she slides in over the page and then stands in it
yield anne.slideIn(byServers, 300.ms, offset: Edge.left.offset(16));
```

- **In the page** means all of it: what the page paints after the box is
  drawn over the actor and what it paints before under it, hits are tested
  in that order, and the actor fades, moves and is clipped with the page
  like any part of it. Without `depth` a slot is `SlotDepth.overPages`: the
  page says where, and nothing of the page covers or fades the actor.
- **The order changes when a move starts and when it ends**, never in
  between. A move lifts the actor over the pages in its first frame, and
  the box takes it into the page in the frame it arrives. An actor on the
  move belongs to no page, so a page that fades in under it does not fade
  it. In both frames the actor is on the box, so the change is seen only
  where a part of the page that covers the box is visible at that moment:
  show such a part after the actor arrived, hide it before the actor
  leaves. A part of the page cannot stand on an actor that is moving; what
  must do that during a move is an actor itself.
- **It is state free.** Who draws the actor follows from its place and the
  page's layout, so a jump and a step back draw what playing draws.
  `take.frame()` and `presentor check` list the actor where it is painted, so
  `overlap` and `contrast` know that the table covers Anne.
- When two pages on stage show the slot, the box of the page on top draws
  the actor, so it comes in with that page. An actor that should stay put
  while the page turns moves to its next slot in the turn's `beside`.
- An actor with a `parent` is always drawn with its parent.

`slot.shift(offset)` is the place that far beside a slot, for an actor that
waits next to its room or slides into it. `Place.rect` stays for an actor
that no page lays out room for, and one `to` moves between the two kinds.

A `LayerActor` has no place of its own: it fills the slide, or the actor it
stands in, as a backdrop or as marks drawn in its parent's coordinates.

What an actor does while the page turns under it goes in the turn's
`beside`, so it moves, or leaves, together with the page:

```dart
Turn turn(AnimationRef ref) => Turn.slide(beside: [card.to(corner, 600.ms)]);
Turn turn(AnimationRef ref) => Turn.slide(beside: [card.leave()]);
```

An actor can also do something by itself for as long as it is on stage,
its behaviour: a script like a slide's that plays next to every slide the
actor is in, so no slide has to start a loop to keep it going. Slides steer
it by changing the actor's signals.

```dart
final clock = ClockSignal(debugLabel: "queue clock");
final sent = Signal.constant(0, debugLabel: "queue sent");

final queue = BoxActor(
  "queue",
  Place.rect(const Rect.fromLTWH(200, 600, 1200, 120)),
  (context) => const QueueRail(),
  behaviour: (ref) sync* {
    while (true) {
      yield waitUntil((read) => read(clock) >= read(sent) + 1);
      ref.update(sent, (sent) => sent + 1);
    }
  },
);
```

A behaviour starts again from the signals when a slide starts and after
going back or a jump, so it has to pick up from them alone: keep its time
in a `ClockSignal` and wait for the clock with `waitUntil`, instead of
counting in local variables or waiting a fixed time. A behaviour that acts
every frame yields `nextFrame` in each round, which goes on at the next tick.
Presentor warns about a script that plays a thousand steps in one frame
without time passing.

A script and a behaviour hand work to each other through signals: the
script sets what the actor should do and waits for the world to get there,
and the behaviour waits for what the script sets.

```dart
// script() of a slide
ref.set(queue.traffic, const Flooding());
yield waitUntil((_) => queue.isFull(ref));
yield chart.enter();

// behaviour of the queue
yield waitUntil((read) => read(traffic) != resting);
yield* pourIn();
ref.set(moving, false);
```

Such a hand over takes no time, in either direction and at any frame
rate. What holds:

- **A wait ends at the moment the world got there.** When a step of
  another script makes the condition hold, the wait ends at the moment that
  step had reached: the exact end of the move before it, also when that
  lies between two frames. The step after the wait starts at that moment
  and plays within the same frame, as chained steps of one script do. So a
  talk on actors lasts as long at 24 frames per second as at 1000.
  `waitUntil(condition, timeout: pause)` waits for the pause at most, and
  gives way at the same exact moment.
- **A behaviour starts at the moment its actor comes on stage**, also when
  that lies between two frames, and is cancelled when the actor leaves.
- **Time itself is only as exact as the frame.** What nothing but the
  passing of time changes, such as a `ClockSignal` that passes a value or a
  move in flight that passes one, gets there at the time of the frame in
  which the condition first holds. A value a move ends on, or a signal a
  script sets, is exact.
- **A condition is looked at** when it is reached, whenever a step has
  changed a signal, and as time advances. It only reads, and once it held
  the wait has ended, also when the world moves on within the same frame.
- **The same world and the same frames always play the same way.**

A clock that is an actor's own, such as the time a chart scrolls to, goes
in its `clocks`. It stands still from the moment the actor has left the
stage, so the slide that clears the stage does not have to know it:

```dart
final chart = BoxActor("chart", slot, (context) => const Chart(),
    clocks: [clock]);
```

What a slide's `build` returns is drawn on its page, an actor too: the
ground the other actors stand on. Turning to the page is the first move of
every slide, and the slide declares it: it overrides `Slide.turn` to return
`Turn.slide()` or `Turn.fade()`, and the default is `Turn.cut()`. The page
turns before the slide's `script` plays. The turn brings the page on stage
and takes the page before it off, with every actor that stands in that
page; every other actor stays where it is, over the new page. Moves passed
as `beside` play during the turn. A slide without `build` has an empty
page. A `World` inside a view shows the `actors` it is given through a
camera of its own.

Where an actor stands in is part of its place. Give it a `parent` to stand
in another actor's box and move and fade with it, or name one in a move
with `place.inside(parent)`: the actor flows from where it is in the world
to its place in the new parent, so a computer can leave the network on
one slide for a card on the next. `inside(null)` is the world itself, and
a move that names no parent keeps the one it has. A move goes along a
quarter circle with `arc: true`.

```dart
// put the slide's board on its own page, so it turns and leaves with it
Turn turn(AnimationRef ref) => Turn.slide(
  beside: [board.to(boardSlot.inside(ref.page), Duration.zero)],
);

// a later slide: the computer flows into the card
yield computer.to(Place.align(Alignment.center).inside(card), 800.ms);
```

### Fixed design canvas

By default slides fill the window, so a deck looks different on a laptop and on
a projector. Pass a `designSize` to lay every slide out on a fixed logical
canvas that is scaled to fit the window and letterboxed:

```dart
Presentation(
  designSize: const Size(1920, 1080),
  slides: [MySlide()],
);
```

Inside the slides, layout, hit testing and `MediaQuery` sizes all use canvas
units. The color of the bars can be changed with
`letterboxColor`.

### Showing a slide at a stage

Thumbnails, previews and tests can show any slide at any stage without
presenting it. `deck.buildSlide` lays the slide out on the deck's canvas, in
its theme, and shows the deck at that slide and stage, as if next had been
pressed from the start of the deck the moment every step came to rest. A
`Playthrough(slides, hold: 1.seconds)` presses next a second after every rest
instead, so clocks and loops run on while the presenter talks; `presentor
shoot` plays with its `--after`, so no stage jumps back at a press:

```dart
FittedBox(child: deck.buildSlide(context, 7, stage: 2));
```

Leave out `stage` for the last stage.
`SlideAtStage(slides: ..., index: 7, stage: 2)` does the same inside your
own layout. Its `onSettled` reports how many stages the slide has. Pictures
of one deck shown next to each other share a `Playthrough`, so the deck is
played through only once. A `Presentor` opened on fresh `Signals()` shares
it too, so opening the same list of slides late again costs almost nothing;
a hot reload plays it again.

An editor that changes times while a pointer moves need not play the deck on
every move. `play.withOverrides(overrides)` keeps the slides before the first
one that changed, `expectedSteps` says at once what the times will most likely
come to, and `playAhead` plays the rest a few frames at a time. Give the slide
next to it a `slice`, such as `2.ms`, and it plays to another `time` over as
many frames as it needs.

### Slide design system

`buildTheme(Brightness.light)` and `buildTheme(Brightness.dark)` build the
Presentor look from a `SlidePalette`: IBM Plex Sans for text, Atkinson
Hyperlegible Mono for code and numbers, five playful shape colors (blue, sun,
mint, grape, tangerine) and neutral cards, so colored content never sits on
another color. Sizes are canvas units of a 1920 by 1080 slide.

Pick other colors with a preset of `SlideColors` (`sky`, the default,
`ocean`, `ember` or `graphite`); a deck builds its light and dark theme
from it:

```dart
Deck(title: "Oceans", colors: SlideColors.ocean, slides: [...]);
```

Paint every page with something other than the plain paper with a
`SlideBackground`, such as `SlideBackground.sky`, the soft gradient of the
sky look; the deck adds it to both its themes:

```dart
Deck(title: "Oceans", background: SlideBackground.sky, slides: [...]);
```

Slides read shared design tokens from the theme through `context.slide`:
text roles (`display`, `title`, `subtitle`, `heading`, `body`, `small`,
`label`, `caption`, `code`, `numbers`), accent colors for text and categories, shape
colors for decoration, a card decoration and a spacing scale. Register a
modified `SlideTheme` in `ThemeData.extensions` to restyle a deck.

```dart
Text("Titel", style: context.slide.title);
```

Layout and building blocks use the same tokens:

- `SlideFrame`, `SlideFrame.centered` and `SlideFrame.titled` for the outer
  layout; `SlideFrame.titled` keeps the `headingRow` above its child
  (lay it out by hand with `SlotBox(headingRow, of: runningHeading)`)
- `RunningHeading`, the one running heading of a deck: a slide only says
  `String? get heading`. As the page turns the heading stands still and
  retypes into the next heading, keeping the start both share, left to
  right: the mark before it flips, the text retypes, then the tiles after it
  flip one by one, all at a constant size. With no heading showing it types
  in once the page is there; a slide without a heading erases it during the
  turn. The body follows once the heading reads and the highlight washes
  back to ink once it has landed:
  `yield runningHeading.play(bullets.enter(Entrance.item))`, or
  `yield* runningHeading.introduce(ref, body)` for a body that is a list or
  generator of scripts, and `runningHeading.show(heading, body)` for a heading the script
  changes to while the slide plays
- `SlideHeading`, `SlideCard`, `IconBadge` and `Bullet` for card headings,
  cards, icon circles and bullet rows
- `Comparison` and `ComparisonTable` for two things side by side in a card,
  one row per property; `comparison.enter()` lands the card and brings each
  row in after the one before, so a script can time the rows to its words
- `Tile`, `TileMark`, `TileRow` and `TileWall` for the geometric shapes of
  the look. Marks are picked from a seed text, so every title and bullet gets
  its own shape and color without anyone choosing them, the same on every run

Containers follow one set of rules, so text never fades into what is
behind it:

- `SlideCard` is the only container: a raised card (white, or navy when dark)
  with a soft edge. The theme maps every Material container color to it, so
  there are no grey boxes.
- Color goes on a card, never on another color: `SlideChip` for short labels
  (a soft tint with text in a readable shade of the same color), `StepBadge`
  for numbers on a solid color, `IconBadge` for an icon in a tinted circle.
- `context.slide.textOn`, `readable` and `tintOf` pick colors with at least
  WCAG AA contrast; tests check every palette pair in light and dark.

Every slide gets a footer with the deck title and the slide number as colored
bits, unless it turns `hasFooter` off, as the title slide does.

`DeckApp` (used by `run()`) and the launcher show slides light, dark or
following the system. M or the dock button switches between them, and the
choice is remembered per computer.

A handout has one page per break point: every stage at rest, where the
script waits for the presenter. The launcher's Export handout button saves
it as a PDF and a PNG per page in `~/Downloads/<deck title> handout/`;
`presentor build <talk> pdf` makes the same handout with the same code
(`HandoutRenderer`) into `build/handout/<talk>/`. Handouts are light
unless `--theme dark` asks otherwise. A slide with live content
or one that fails to build gets a page that says so.

A small "Made with Presentor" line (`PresentorCredit`) sits at the bottom
edge of a `ClosingSlide` and of the last page of a handout, so people who
see the deck know which tool made it. `Deck(credit: false)` turns it off.

Ready made templates cover common slides: `BulletPointSlide` (with
`reveal: Reveal.perClick` to show one bullet per click), `PromptSlide` (a
question or task large next to a tile wall, with numbered steps or shape
points), `CardGridSlide` (a card per point), `BigTextSlide` (one statement
on a colored poster), `SectionSlide` (a part title under a band of tiles),
`ComparisonSlide` (two things side by side in a table, one row per
property), `ContentSlide` (a heading with one body centred below it),
`TwoColumnSlide`, `QuoteSlide`, `ImageSlide`, `CodeSlide`,
`ClosingSlide` and `SplashScreenSlide`. A template's stages are stage blocks
named `reveal`, or `reveal_1`, `reveal_2` and so on one per click. Every
template takes an `id`, such as `ContentSlide(id: "steps", ...)`. Extend a
template to give a slide its own class:

```dart
class IntroSlide extends BulletPointSlide {
  IntroSlide()
    : super(
        id: "IntroSlide",
        title: "Computer networks",
        bullets: const ["How do computers tell each other apart?"],
        reveal: Reveal.perClick,
      );
}
```

## Testing and inspecting talks

### Golden tests

A golden test keeps a screenshot of every stage of every slide of a talk, so
a change that moves a pixel on any slide shows up in CI. In this repository
`apps/launcher/test/goldens_test.dart` does it for the example decks:

```dart
deck.testGoldens(directory: "goldens/starlink", stages: true);
```

With `apart: true` as well, every stage has a test of its own, so that several
machines can share pictures that take minutes each, such as those of 3D without
a graphics card.

Each image is named after the slide's number and its `id`, such as
`03_problem_gap_slide_2.png` for the id `ProblemGapSlide` or
`03_goals_2.png` for the id `goals`; `skip:` takes slide ids. Every tool
names a slide by its `id` in the same way: the commands, the
places they take and print, and the slide a hot reload stays on.
Rehearsals keep the time of each stage under its stage key, such as
`Launch/liftoff`.

The images are drawn with `SlideAtStage`, with the date and `random` fixed and
live only content such as web views replaced by placeholders (`LiveOnly`). Use `random` from
Presentor instead of `Random()` in slides, so their goldens stay the same.

Text renders a little differently per system, so **CI on Linux is the source
of truth**. On macOS and Windows `flutter test` skips the comparison and
refuses `--update-goldens`. In this repository, when a change is meant to
look different, redraw the goldens on CI in one of these ways; each commits
the new images to the branch:

- add the **update goldens** label to the pull request,
- run `goldens` on a pushed branch, or
- start **Update goldens** from the Actions tab.

When a comparison fails, CI uploads the diff images as `golden-failures`.

### Looking at slides headless

Four commands look at a talk without a window, through the animator's own
clock, so the same moment always draws the same picture. They are made for
agents and for checking a scene before showing it:

```sh
presentor list                                # the talks
presentor list starlink                       # a line per stage: words, motion, plan, rehearsed time
presentor list starlink 7                     # all of slide 7: notes, beats, settings, values that move
presentor list starlink 7/3 --at 1.3s         # every value at a moment
presentor check starlink                      # all that can be wrong, in what changed
presentor check starlink --all                # the same, in the whole talk
presentor shoot starlink 7/2..4 --theme both  # pictures of stages
presentor shoot starlink 7/3 --every 250ms    # how it moves
presentor shoot starlink 7 --try gap=4,8,12   # one column per value
presentor shoot burst.dart                    # a draft scene outside any talk
presentor film starlink 7                     # a film of it, with what is wrong in its motion
presentor build starlink pdf                  # the handout, one page per break point
```

**Where** follows the talk and is the same for each of them:

| Where | Means |
| --- | --- |
| `7`, `7,9`, `7..9` | slides, counted from 1 |
| `7/2`, `7/2..4` | stages of a slide |
| `TcpSlide/drops` | a stage or beat, by key |
| `"head drop"` | the slide with that in its title |
| `122.8s`, `96s..128s` | a moment or stretch of the whole talk, as the film plays it |
| `burst.dart` in place of the talk | a file that declares `sketch` as a `Slide`, a `List<Slide>` or a `Deck` |

**`presentor check`** looks at everything in one run: the folder and its
versions, whether the talk builds, settings and sounds nothing plays, the
layout at rest and in motion in both themes, the words against their plan, and
every frame of the motion for flicker, jumps and pictures that stand still.

- It **ends with exit code 1** on a *problem*. What is only worth a *look* does
  not count as one.
- It **looks only at what changed** since the last time: it remembers for each
  stage what it is made of, such as the code it uses, its files, its settings
  and what the slides before it leave behind. When it cannot tell, the stage
  counts as changed. `--all` looks at everything.
- A **problem found before** is told again until it is solved.
- A picture shows each changed stage **as it was and as it is**.
- It says **what it skipped** or could not do, and why.

Results go to `build/<command>/<talk>/`. Each command rejects options it would
ignore, and `presentor <command> help` lists what it takes. The secrets of a
deck with secrets stay hidden unless `--reveal` is given. Name parts for the
layout checks with `Inspect` and `canvas.inspectAs`, and tune values with
`Knob`s, which `--try name=value` sets per run, as `--try <key>:<setting>=<value>`
does for a stage or beat; one no slide reads is reported. Several processes
share the work, by the cores of the computer, and give the same result as one
would; `--jobs 1` takes the least memory. A run that draws and succeeds says
on standard error how long its steps took. Tests get the same tools from
`package:presentor_test/presentor_test.dart`: `tester.take(deck, slide)`. The
`presentor` skill describes the loop.

A talk with 3D is drawn on the computer's graphics card, which
takes seconds where the processor takes minutes. The commands do so by
themselves on macOS, Windows and Linux:

- **First run**: it builds an app from your launcher, which takes a few
  minutes. It builds it again only after a change to more than Dart code, such
  as a picture, a model or a package. When that fails it names the file with
  what Flutter said; run the command again once that is solved.
- **No window**: the app never shows one and never comes to the front.
- **Next runs**: the app stays open for five minutes after a run, so the next
  one needs no start. One that was started while others were busy stays open for
  one minute. Every run loads your code again, so nothing of an earlier one is
  left. When a file is gone, or an older one took its place, the app starts anew,
  which takes some seconds more. The app takes a few gigabytes of memory while
  it is open.
  `presentor app close` ends the ones of this talks folder that are not
  drawing.
- **Only you**: other accounts of the same computer cannot use or end the app.
- **`--jobs`**: a run with 3D takes one app unless you ask for more. Each
  takes its own memory.
- **Linux without a desktop**, such as over ssh, or with one that refuses the
  app: install `weston`, which makes up a screen that nobody sees.
- **A recording** (`--take`) that kept the code it was made with is drawn on the
  processor, as there is no app of that code. Such a film can take hours.

Without a graphics card it draws on the processor and says so. On macOS and
Windows it leaves the choice to the system, which may draw on the processor too
when there is no card, and then it does not say so. The light that
things throw on each other can be darker in places there. Golden tests always
draw on the processor.

### Finding flicker and jumps

A still picture does not show light that flickers, and a film is easy to call
fine. A take looks at every frame for you and says what is wrong, on which
slide, in which stage and at which second:

```dart
testWidgets("the opening moves well", (tester) async {
  final take = await tester.take(deck, 0, use: DrawnFor.film);
  final findings = await take.motion();
  expect(findings, isEmpty, reason: "Nothing flickers, jumps or hangs");
});
```

```
problem flicker at slide 1 (Opening) stage 2 +1.20s to 2.50s: the light goes up
and down with every frame, at the top left, over 6% of the picture
```

| It finds | Such as |
| --- | --- |
| `flicker` | light that goes up and down with every frame or several times a second, noise over a picture that stays in place |
| `jump` | something that is there or gone for three frames or less, frames that are left out of a move |
| `frozen` | a move that stands still for a few frames; with `keepsMoving: true` also a rest of a second or more |
| `uneven` | a camera that moves in jerks, or moves at full speed and stops dead |

Cuts, waves, stars that twinkle, things that fly by and moves that ease are
fine. It rather misses a small fault than calls a good slide wrong, so a slide
without findings still deserves a look: a part that changes for one frame while
the camera turns, and sparkle in a part that moves, often go unnoticed. It draws
sixty frames for every second, so give it the `stages` you changed. For frames
from elsewhere, such as a film, there is `MotionWatch`.

## Usage

Everything that moves is a `Script`: a tween, an entrance, a beat, a pause or
any combination of them. There is one way to play one and one set of verbs to
combine them.

| In a generator | What it does |
| --- | --- |
| `yield a;` | plays `a` to its end, then goes on |
| `yield fork(a);` | starts `a` beside the script and goes on at once |
| `yield* helper(ref);` | plays the steps of another `Iterable<Script>` in place |

When a signal releases a stage and a fork together, the stage resumes
first. A tween in the fork then starts from the value the stage just set.

| Combine | On a list or script | What it does |
| --- | --- | --- |
| `parallel([a, b])` | `[a, b].all()` | run at the same time, done when all are |
| `sequence([a, b])` | `[a, b].sequence()` | run one after another |
| `stagger([a, b], stagger: 50.ms)` | `[a, b].stagger(stagger: 50.ms)` | start one after another, a fixed time apart |
| `wait(1.seconds)` | `a.delayed(1.seconds)` | pause; start after a delay |
| `ref.loop("pulse", () => a, times: 3)` | `a.repeat("pulse", times: 3)` | repeat, with a key per round; without a count forever |
| | `a.loop(times: 3)` | repeat without a name |
| `ref.beat("drop", 300.ms, (time) => a)` | `Beat("drop", 300.ms, (time) => a)` | a named stretch of time that ends at its length |
| `steps(() sync* { ... })` | | a generator as one script, to nest in the others |

`ref.loop` builds its script again for every round, so each round can
differ, and `ref.loopScript("orbit", (ref) sync* { ... })` repeats a whole
generator; each round of a named loop is a scope of its own (see "Stages and
beats"). Keep the script you fork when you mean to stop it later:

```dart
final spinning = ref.loop("spin", () => earth.spin(2.seconds));
yield fork(spinning);
yield card.enter();
ref.cancel(spinning);
```

A fork runs until it ends, is cancelled or its slide ends. A fork started
inside another script is a run of its own: cancelling the outer script leaves
it playing. Forks are told apart by the script object, so forking the same
object again starts it over. Build a new script for each copy that should
play beside the others.

A slide whose loops play on between clicks on purpose says so with
`movesWhileWaiting => true`; every other slide rests once its step has played,
so a waiting presentation draws nothing. A few more highlights:

- `signal.set(value)`, `transition.hide()` and `transition.show()`: change a
  value at once as a step inside `parallel`, `stagger` or a delay; a
  stagger of sets gives timed steps:
  `stagger([a.set(2), b.set(5)], stagger: 100.ms)`
- `ref.reset([a, b, ...transition.signals])`: put signals back to their
  default values
- `yield* ref.countdown(10.minutes)`: start a classroom countdown in
  `presentationCountdown`, which slides can show with
  `SignaledClock(presentationCountdown)` and the timer overlay (T) shows. It
  runs in real time, pauses while the live visit is parked for review and
  resumes on return. Skipping stages does not run it down.
- `ClockSignal(debugLabel: "stopwatch")`: seconds that run by themselves at
  `stopwatch.speed`. Whether it runs is state like its time, so it keeps
  running into the next slide, and a jump or going back lands on the time
  the deck's play reached. Set, read and sweep it like any number
- `yield waitUntil((read) => read(queueLength) == 8)`: wait until the world
  gets somewhere by itself. The wait ends at the exact moment a step of
  another script got it there, not at the next frame; a clock gets there at
  the time of a frame (see "Actors that stay between slides")
- `TransitionProperties.hiddenList(5, label: "card")`, `Signal.list(4, (_) => 0)`
  and the `list` methods of the other signal types: create several signals
  at once, labelled `card_0`, `card_1` and so on
- Signal helpers like `Matrix4Signal.translate()` (chain with `.translateTo()`)
- `LetterText(properties: title)` with `title.type("Hello", 900.ms)`: text
  typed and retyped where it ends, laid out once at its final size so no
  letter moves while it is typed; its effects animate single letters.
  `keeps:` picks the letters a retype keeps (`TypingKeeps.letters`, `places`,
  `shared`) and `writes:` how it writes the rest (`TypingWrites.retype`
  erases then types, `overwrite` writes each changed letter over in place)
- `RisingText("Merry Christmas", shown: ref.watch(wish))`: a text whose words
  rise from behind their line one by one as `shown` runs from 0 to 1, and
  leave upwards as it runs on to 2; `stagger: 0` moves them as one line
- `RollingNumber(ref.watch(year), style: context.slide.numbers)`: a whole
  number whose digits roll like the counter of an old car, for a year or a
  score that runs to its end
- `SignaledText(signal)`: show a string signal, keeping its line height while
  it is empty
- `Knob.number("gap", 12)`, `Knob.duration("pour", 800.ms)`: a value a slide
  is tuned with, read like any signal, that tools such as `presentor shoot --try` set
  from outside
- `Inspect(name: "rail", child: ...)` and `canvas.inspectAs("packet 3")`: name
  a part or a painted shape for layout checks such as `frame.within("rail")`

What moves around a slide is an actor too. Things that belong together
stand in one board actor, which the page keeps room for with a `SlotBox`
and which draws what joins them, such as cables with `ActorEdges`:

```dart
final _boardSlot = Slot("dns board");
final _board = BoxActor("dns board", _boardSlot,
    (context) => ActorEdges(edges: [ActorEdge(_anne, _server)]));
final _anne = BoxActor("anne", const Place.align(Alignment(-0.8, 0)),
    (context) => const Avatar(), parent: _board);
final _server = BoxActor("server", const Place.align(Alignment(0.8, 0)),
    (context) => const Server(), parent: _board);
final _message = BoxActor("message", Place.beside(_anne),
    (context) => const MessageIcon(), parent: _board);

// build()
SlotBox(_boardSlot);

// turn()
Turn turn(AnimationRef ref) => Turn.slide(beside: [
  _board.to(_boardSlot.inside(ref.page), Duration.zero),
  _board.fadeIn(duration: Duration.zero),
]);

// script()
yield [_anne, _server, _message].enter(Entrance.pop);
yield _message.to(Place.beside(_server), 600.ms, arc: true);
```

Every place names what it is relative to, and the world works the offset
out each time it lays out, from the sizes of that frame: `Place.align` the
parent's box, `Place.beside` its anchor (in the same frame, wherever the
anchor moves), a graph node its graph, index and wiring, and `ActorEdges`
paints from the boxes the world laid its actors out at. So a jump, a step
back, a resume and a headless still show every actor where playing puts
it, from the first frame.

`yield* ref.revealEach(list)` shows the items of an `ItemList` one stage at a
time, each in the spotlight when it appears (`order:` changes the order and
`then:` plays something extra for each item). Each item is a stage block
named `item_1`, `item_2` and so on by its place in the list (`name:` changes
`item`), so it follows the other stage blocks of the script. And
`transitions.spotlight([2], 600.ms)` brings any list of transitions forward
the same way.

A `GraphProperties` lays its `nodes`, actors that stand in its `board`, out
with a force directed layout, and `graph.edgeView()` is the board's view
that draws its edges. An `ItemList` is a board whose items, actors that
stand in it, follow each other along an axis and are shown by index
(`list.visibility([0, 1], 600.ms)`).

Every item stands at the next spot in its list (`ListSpot`), a place like
any other: its state is symbolic and its geometry belongs to the world. The
only thing a script changes is how much of its room each item takes (the
share of `item.room`, a `Room`, from 0 for an item that is gone to 1 for an
item that has its room); the world works out the gaps and every offset each time it lays out,
from the sizes the items have in that frame. What holds:

- **Every way to a slide paints the same.** A jump, a step back, a resume
  and a headless still show every item where playing puts it, from the
  first frame. Nothing is measured, so there is no frame to wait for.
- **Nothing measured is stored.** The world a live talk holds is the world
  the deck's `Playthrough` computes without building a widget.
- **An item only shows where it rests.** When other items are shown, room
  opens first in `visibility` and `show` while they move over, and the new
  item arrives once the room looks there (a `RoomChange`, below). With
  nothing shown, nothing moves aside, so the first items arrive at once.
- An item that changes size moves its neighbours in the same frame.

A part of a page that comes and goes, and makes what stands around it glide
aside, has a `Room` too: state with one axis or both, kept in the page by a
`RoomBox`, that knows how its part arrives (`enter`) and goes (`leave`).
`show` opens the room and lets the part arrive once the room looks there,
so the part only arrives where it rests, and straight away when the room
was open already; `hide` lets the part go while the room closes, so what
stands around it glides back:

```dart
final _tableRoom = Room("table", enter: _compare.enter());

// build(): the address stands in the middle and steps up as the room opens
Column(mainAxisSize: MainAxisSize.min, children: [
  const Address(),
  RoomBox(_tableRoom, clip: true, child: ComparisonTable(_compare)),
]);

// script()
yield _tableRoom.show(800.ms);
yield _tableRoom.hide(600.ms);
```

Several rooms that change together are one `RoomChange`, which owns the
order: the rooms move on a glide (no time when none changes), the parts
that go leave from the start, and the parts that come arrive once the
rooms look there. `[_bookRoom, _bubbleRoom].hide(900.ms)` closes two rooms
at once, and `ItemList.visibility` is a `RoomChange` of the rooms of its
items.

A horizontal room (`Room("book", axes: {Axis.horizontal})`) makes a part's
width, and one along both axes its size. Only the room's own axes collapse:
across them a `RoomBox` passes its constraints on, so a part that fills the
height of a row keeps filling it, and a closed room still takes the part's
size across its axes. With `clip` the part is cut at its room until the
room looks there, the moment its part starts to arrive, and with `fade` it
fades with the room. A room whose share follows from other state, such as
a line a code diff adds or a label that unfolds with its card, uses
`RoomBox.share(presence, axes: {Axis.vertical}, child: ...)`.

How a graph is wired is state too: its `wiring` signal holds a `GraphWiring`,
a value that names the nodes that are laid out, the edges between them and
the forces of the layout. `graph.rewire(wiring, 2.seconds)` gives the same
nodes another wiring: every node stays the same actor, the nodes glide from the
old layout to the new one, edges only the old wiring has fade out and edges
only the new one has fade in.

```dart
final board = BoxActor("network", networkSlot, (context) => graph.edgeView());
final graph = GraphProperties(
  board: board,
  nodeCount: 5,
  edges: [(0, 1), (1, 2), (2, 3)],
  node: (context, index) => NodeView(index),
);
final star = GraphWiring(
  nodes: [0, 1, 2, 3, 4],
  edges: [(0, 4), (1, 4), (2, 4), (3, 4)],
);

// script()
yield graph.visibility(graph.nodes.take(4));
yield graph.rewire(star, 2.seconds);
yield graph.visibility(graph.nodes); // node 4 and the new edges
```

Rewiring leaves visibility alone: show the nodes and edges a wiring brings
in, and hide a node before a wiring leaves it out, with `graph.visibility`.
`graph.addNode()` adds a node for a later wiring, and
`GraphWiring(from: other, ...)` starts its layout from where `other` has the
nodes, so nodes that stand together there stay neighbours and the way between
the two has few crossings.

`SignaledCode` shows code with syntax colors (`CodeLanguage.dart`, `python`,
`javascript` or `plain`) and line numbers. Its `CodeProperties` focus lines
and change the code:

```dart
final code = CodeProperties(source, debugLabel: "sum");

yield code.highlight(lines: [3, 4]);     // dims every other line
yield code.highlight(lines: []);         // every line again
yield code.morph(newSource, 1.seconds);  // lines slide, fold away and fold open
yield code.type(newSource, 1.seconds);   // types over only what differs
```

Tweens read their start value when they start, so a delayed or staggered tween
continues from wherever the signal is at that moment.

Tweens pick their interpolation from the value type, so `int`, `Color`,
`Offset`, `Size`, `Rect`, `Alignment`, `EdgeInsets`, `BorderRadius`,
`TextStyle` and `Matrix4` signals animate without a custom `builder`. Pass
`builder:` to override it, for example with a `StepTween`.

See the [simple presentation example](../examples/simple_presentation) for a full
application showcasing derived signals, looping animations and animated text.

## Technical details

### Naming

The API follows one rule, so names are easy to guess:

| Kind | Name | Example |
| --- | --- | --- |
| A single value | `<Thing>Signal`, or `Signal<T>` | `ClockSignal`, `Signal<double>` |
| A bundle of signals for one widget | `<Thing>Properties` | `TransitionProperties` |
| A widget that watches one signal | `Signaled<Thing>(signal: ...)` | `SignaledOpacity`, `SignaledWipe` |
| A widget that takes a bundle | `<Thing>(properties: ...)` | `Transition`, `PictureFrame` |
| A combinator | a function on scripts, or the same idea on a list | `parallel([a, b])`, `[a, b].all()` |

At its core the framework is composed of two building blocks that work
together to animate your widgets:

### Signals

- **What they are**: Signals are identifiers for reactive values. They do not
  store data themselves but act as keys inside the global `Signals` registry.
  Widgets subscribe to a signal and rebuild whenever its value changes.
- **When to create one**: Whenever you need a piece of state that should be
  animated or shared between different scripts or widgets.
- **How to create**: Instantiate a `Signal` with a function returning its
  default value:

  ```dart
  final opacity = Signal<double>(() => 1.0);
  final transform = Signal<Matrix4>(() => Matrix4.identity());
  ```

### Scripts

- **What they are**: A `Script` is an immutable description of what to do over
  time. Building one has no effects. A `ScriptPlayer` plays it and writes the
  signals.
- **When to create one**: Package a reusable motion as a function that returns
  a `Script`, made of the combinators above:

  ```dart
  Script land(Signal<double> height) => sequence([
    height.tween(1.0, 400.ms),
    height.tween(0.9, 120.ms),
  ]);
  ```

- **A script that needs the slide it plays in**: some motions depend on the
  signals or the scope at the moment they start. Wrap one in place with
  `contextual((ref) => ...)`, or give it a class that extends `ContextScript`:

  ```dart
  class Refill extends ContextScript {
    const Refill(this.level);

    final Signal<double> level;

    @override
    Script resolve(AnimationRef ref) {
      if (ref.read(level) >= 1) return nothing;
      return level.tween(1.0, 600.ms);
    }
  }
  ```

  `resolve` runs once per play, when the script starts, and returns what
  plays. `Script.duration` is the known length of a script, so give a time
  the class takes another name, such as `travel`.
- **When a choice writes state**: use `act`, which stages its writes together
  and remembers what it chose (see [Scripts](scripts.md)).

The typical flow is:

1. **Slides** expose signals for their animated properties.
2. `Slide.script` yields scripts, such as tweens, loops and waits.
3. The `ScriptPlayer` plays them on one clock and updates the signals.
4. Widgets rebuild when they read the updated signal values.

## Additional information

Issues and pull requests are welcome; see
[CONTRIBUTING.md](../CONTRIBUTING.md).
