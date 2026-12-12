# The Presentor tour: story

A short show off deck that makes people want to try Presentor. It shows the look and the motion, and it ends with the one line setup. It is filmed for the README.

This file holds the brief, the story spine and the scenes and transitions plan. Spine A with its scene list was chosen; this file is now the single source of the story.

## Decisions

- **Spine:** A, one talk from a sentence to the stage, with the scene list below.
- **Film:** A silent looping film. Every step advances on a timer, so the deck plays by itself and loops from the last scene back into the first. The visuals carry everything; the spoken lines below are presenter notes only, and nothing on screen relies on them.
- **Agents:** Several official agent logos together (Claude, OpenAI Codex, Gemini), from official vectors only. Their source URLs are recorded in a NOTICE next to the assets.
- **Setup line:** `Set up Presentor for me: https://github.com/gabber235/presentor/blob/main/SETUP.md`

## 1 Brief

- **Message:** You say what you want; your agent writes a deck that looks this good and moves this well, and you can present it tonight.
- **Audience:** Developers and semi technical people landing on the README or a demo link. They know slide tools and AI agents; they do not know Presentor, Flutter is optional knowledge. They watch the film muted and looping.
- **Length:** 8 slides, about 90 to 120 seconds when filmed. Each scene is one idea; no scene needs a sentence of reading.
- **Hard requirements:**
  - The Sky look with its default colours; every scene must read in light and dark.
  - Look and motion at the Starlink talk's level: one stage, no cuts, every slide begins from the picture the last one ended on.
  - The house slide rules: content centred under the heading; no room reserved for later parts (move aside instead); no captions or subtext; older parts slow, shrink and fade when a new part takes focus, staged; no bordered pills or chips; real logos from official vectors only; a step's first motion starts the moment next is pressed.
  - Ends with the one line setup: a line you paste into your AI agent that points it at `SETUP.md`.
  - Built only from what the public `presentor` package ships (`package:presentor/presentor.dart` and `package:presentor/style.dart`), so the deck can live in the public repo as a demo and every effect in it is one a new user can have.

## 2 Story spine

### Spine A: one talk, from a sentence to the stage (recommended)

The brand mark unpacks itself and its pieces become the cast. We follow one small talk through its life: asked for in words, written as code, moving, restyled, checked by the agent, presented, handed out. The end returns to the sentence from the start, now as the setup line.

| Beat | Why it stands here |
| --- | --- |
| 1 The mark | Hook. The first second must already show the look and the motion; the logo assembling itself does both and introduces the cast. |
| 2 Ask in words | The promise. Before any feature, show who does the work: you write one sentence, your agent writes the code. Plants the prompt card the ending returns to. |
| 3 Code that moves | The consequence of beat 2: the code is the slide. One edited value changes the live slide, so code defined reads as a feature, not a chore. |
| 4 Actors between slides | Now that a slide exists, show what no other slide tool does: parts that travel across the page turn, a heading that retypes, focus that moves. The motion peak. |
| 5 Every look | After the motion, the look: the same moving slide in every colour preset, light and dark, sky and paper. Needs beat 4's slide to have something worth restyling. |
| 6 The agent can see | Beat 5 just put eight versions of a slide on screen that the agent wrote without a window; the question is planted there (who checked all of these?). This beat answers it: the agent shoots, films and lints its own slides. |
| 7 On stage and on paper | The payoff for the presenter: presenter window, web and desktop, a handout. Closes the life of the talk. |
| 8 One line | Returns to beat 2's prompt card, now holding the setup line. The ask to the viewer. |

### Spine B: a tour around the planet

The camera orbits one turning `TilePlanet`. Each feature lives on its own patch of the planet's sky, and the camera flies from stop to stop: the look, an actor flight, the style picker, the presenter window, the agent's contact sheet, then pulls out to the whole planet for the setup line.

- **Pro:** very flashy, one continuous camera move; works best as a muted loop.
- **Con:** a parade, not a story. Nothing explains why the features come in this order, and the AI agent appears only at the end, so the main promise lands last.

**Recommendation:** Spine A. It leads with the promise (you ask, the agent writes), every beat is caused by the one before, and the ending is a callback the viewer already understands. Spine B's best part, the camera flight, can live inside A as the move from scene 4 into scene 5.

## 3 Scenes and transitions (Spine A)

### World

- **Stage:** One open stage on the sky background (`SkyBackground`), no footer, `TileStars` twinkling behind everything for the whole deck. Stars step aside for whatever passes through them.
- **Heading:** The deck's `RunningHeading`, short and only from scene 2 on: it retypes per scene ("Ask", "It moves", "Every look", "It sees", "Present", "One line"). Content always sits centred in the room below it.
- **How things come and go:** recurring actors glide and shrink to a new pose; they never fade out and back in. Parts of one scene pop in where they stand and shrink back into their centre when they go. Several parts in one step come one by one, pushing the earlier ones aside (`Room`, `ItemList`). When a new part takes focus, the older loop slows, shrinks and fades a little, staged over the step.

### Cast

The cast is the brand mark (`assets/brand/favicon.svg`) taken apart: two stacked slide cards, a mint tile and a sun disc.

- **Window** (scenes 1 to 8): the mark's front card (white, blue edge; navy when dark). It is the slide inside the slide. Poses: part of the mark; the prompt card (scene 2); the live slide beside the code (scene 3); full stage (scene 4); a tile in the style grid (scene 5); a frame on a film strip (scene 6); the audience screen (scene 7); back in the mark (scene 8). Behaviour: always shows a real, playing slide when it is a slide.
- **Back card** (scenes 1, 3, 7, 8): the mark's grape card behind the window. Poses: behind the window in the mark; the code card (scene 3); the presenter window (scene 7). Behaviour: steady.
- **Sun** (scenes 1 to 8): the mark's sun disc. Inside the example talk it is the sun that lights the planet. Poses: in the mark; arcing over the planet (scenes 3 and 4); the agent's focus light that lands on what it checks (scene 6). Behaviour: a slow glow pulse at rest.
- **Tile** (scenes 1 to 8): the mark's mint tile. Poses: in the mark; the agent's caret that types (scenes 2, 3, 6, 8). Behaviour: blinks at rest, taps while typing.
- **Planet** (scenes 3 to 5, 8): a `TilePlanet` with shimmering sea (`tileWaveAt`), the star of the example talk. It lives inside the Window. Behaviour: turns on its sky clock and never restarts; its speed follows the code value from scene 3.
- **Agent logos** (scenes 2, 6, 8): the official logos of Claude, OpenAI Codex and Gemini, side by side beside the prompt; any of them can take the line. Steady.

The example talk inside the Window is a two page talk about day and night: the planet turns under the sun, the lit side and the night side.

### Scenes

Every step names what is said (presenter notes only; the film is silent and every step advances on a timer), what changes on screen, and what keeps moving until the next click.

#### 1 The mark (about 8 s)

1. **Say:** This is Presentor.
   **Show:** On next, the pieces fly in from four directions on arcs and click into the mark at the centre: back card, then window, then the tile tumbling in, then the sun dropping onto the corner with a small bounce. The word Presentor types in beside it.
   **Until the next click:** Loop: the sun's glow pulses, the stars twinkle.

**Into scene 2:** The word erases. The tile and sun hop off the mark (anticipation, then the hop), the back card slides away right and waits off stage, and the window grows to a wide card in the centre: the prompt card.

#### 2 Ask in words (about 12 s)

1. **Say:** You tell your agent what you want.
   **Show:** The heading types "Ask". The three agent logos pop in one by one at the prompt card's left; the tile becomes the caret and the sentence types in: "Make a short talk on why we have day and night."
   **Until the next click:** Hold; the caret blinks.
2. **Say:** And it writes the deck.
   **Show:** The prompt card shrinks up into the room under the heading; below it, lines of Dart stream in as the agent's output, scrolling fast (a `SignaledCode` card). The tile caret runs along the newest line.
   **Until the next click:** Run on: the code keeps streaming, then settles on the last lines of one slide.

**Into scene 3:** The prompt card shrinks to a small badge at the code card's top edge and the stream stops on one short slide's code.

#### 3 Code that moves (about 14 s)

1. **Say:** The slide is code, so it plays the moment it's written.
   **Show:** The code card glides to the left half; the window comes back from the right as a 16:9 slide in the right half and the slide plays inside it: the planet rolls in, the sun arcs up over it and the lit side follows.
   **Until the next click:** Loop: the planet turns.
2. **Say:** Change a number, and the slide follows.
   **Show:** One line lights up (`spin: 1`); the tile caret retypes it to `spin: 4`, and the planet speeds up with no reload. Then `colors: sky` retypes to `colors: ember` and the slide's colours wash over.
   **Until the next click:** Loop: the planet turns fast, then eases back to its normal speed as the line dims.

**Into scene 4:** The code card slides out left and slows its scroll as it goes; the window grows from the right half to the whole stage (the camera dives into the slide), so the example talk is now the deck.

#### 4 Actors between slides (about 16 s)

1. **Say:** Things on a slide are actors. They don't vanish on the next slide; they move.
   **Show:** The heading retypes "It moves". Page turn inside the example talk: the planet glides from the centre into the left slot and shrinks, while a night side panel (moon, city lights on the dark tiles) pops in on the right and pushes into place. The stars step aside as the sun crosses.
   **Until the next click:** Run on: the planet keeps turning through the turn, never restarting.
2. **Say:** And the one thing you talk about is the one thing that moves.
   **Show:** The night panel's lights twinkle on in a wave; the planet's spin slows, it shrinks a step and fades a little, staged over the line.
   **Until the next click:** Loop: city lights flicker; the planet turns slowly in the background.

**Into scene 5:** The camera pulls out: the stage becomes the window again, shrinking into the centre of the room, still playing.

#### 5 Every look (about 12 s)

1. **Say:** Pick a look in one click.
   **Show:** The heading retypes "Every look". The window splits into a grid of copies, one by one from the centre outwards: the four colour presets (sky, ocean, ember, graphite) across, light and dark down, every copy playing the same moment.
   **Until the next click:** Loop: all copies turn in step.
2. **Say:** Your whole deck changes with it.
   **Show:** The sun drops onto one tile (ocean, dark) and it grows back to the centre while the others shrink into it; the whole stage, stars and heading included, washes into that preset, then back to sky as the step settles.
   **Until the next click:** Hold on the sky look.

**Into scene 6:** The window tips back and its frames peel off to the left and right into a film strip.

#### 6 The agent can see (about 14 s)

1. **Say:** Your agent doesn't guess how it looks. It films every slide.
   **Show:** The heading retypes "It sees". A strip of frames from the slide fans out across the room (what `presentor deck shoot --film` makes); the agent logos pop in at its left and the sun, now a focus light, slides along the frames.
   **Until the next click:** Loop: the light sweeps the strip slowly.
2. **Say:** It finds what's wrong, and fixes it.
   **Show:** The light stops on one frame and the strip zooms to it: a label sits half behind the planet and its outline turns tangerine (what `presentor deck lint` finds). The tile caret nudges a value; the label glides clear and the outline turns mint. The strip zooms back out.
   **Until the next click:** Hold.

**Into scene 7:** The strip folds back into one frame, the window, which rises and grows into an audience screen on the right; the back card slides in from where it waited and becomes the presenter window on the left.

#### 7 On stage and on paper (about 14 s)

1. **Say:** Present it on a second screen, with your notes beside it.
   **Show:** The heading retypes "Present". The audience screen plays the example talk; the presenter window shows the notes, the next slide and a running clock. A click advances both together.
   **Until the next click:** Run on: the clock ticks, the planet turns.
2. **Say:** On the web or as a desktop app.
   **Show:** The audience screen gains a browser frame, then the platform logos pop in one by one under the screens and push each other aside (web, macOS, Windows, Linux).
   **Until the next click:** Hold.
3. **Say:** And hand it out after.
   **Show:** The logos shrink away; the presenter window shrinks back; the audience screen drops its pages one per break point into a fanned stack of handout pages, the last one carrying the Made with Presentor credit.
   **Until the next click:** Hold.

**Into scene 8:** The pages gather back into one card, the window, and fly to the centre. The back card, tile and sun come back on their arcs, and the mark assembles again (the opening, reversed in place).

#### 8 One line (about 12 s)

1. **Say:** Want one? Give your agent one line.
   **Show:** The heading retypes "One line". The window steps out of the mark and grows into the prompt card from scene 2, the agent logos at its left; the tile caret types the setup line: `Set up Presentor for me: https://github.com/gabber235/presentor/blob/main/SETUP.md`.
   **Until the next click:** Hold; the caret blinks.
2. **Say:** (nothing)
   **Show:** The prompt card settles; the mark sits small above it and the Made with Presentor credit fades up at the bottom edge (`ClosingSlide` with `PresentorCredit`).
   **Until the next click:** Loop: the sun pulses, the planet turns in the window, the stars twinkle. This is the frame the film can loop from back into scene 1.

### Features per scene

| Scene | Presentor features shown |
| --- | --- |
| 1 The mark | Actors with arcs and anticipation, `SkyBackground`, `TileStars`, motion starting on the click |
| 2 Ask in words | The AI agent workflow, `SignaledText` typing, `SignaledCode`, `RunningHeading` |
| 3 Code that moves | Code defined slides, live slide in a card, edits that land without a restart, `Deck(colors: ...)` presets |
| 4 Actors between slides | Actors across page turns, slots and `Room`, behaviours that run on, staged focus, `TilePlanet` |
| 5 Every look | The style picker: `SlideColors` presets, light and dark, sky and paper |
| 6 The agent can see | `presentor deck shoot` and `lint`, headless rendering for agents |
| 7 On stage and on paper | Presenter window with notes and clock, web and desktop builds, handouts, `PresentorCredit` |
| 8 One line | `presentor create` through `SETUP.md`, `ClosingSlide` |

### Reused and new

- **Reused from the package:** `SkyBackground`, `SkyLook`, `TileStars` (stepping aside), `TilePlanet` and `tileWaveAt`, `TileCanvas` strokes (`drawTile`, `drawBeam`), `RunningHeading`, `SignaledCode`, `SignaledText`, `Room`, `ItemList`, `SlotBox`, actors and poses, `ClosingSlide`, `PresentorCredit`, `SlideColors`.
- **Reused from the Starlink talk as reference only:** the title planet's dive into the next scene (`lib/sky/title_planet.dart`, `lib/slides/flight_slide.dart`) for scene 4's camera move, and its "start from the picture the last slide left" rule. Its satellite and flight art stay in that talk.
- **New:** the mark as four actors drawn from the brand SVG; a window that hosts a playing slide (the style picker's live preview may already do this); a film strip and a presenter window drawn as pictures of the real ones, built from the launcher's own widgets where they can be.

## As built

The deck lives in `examples/presentor_tour`. Where it differs from the scenes above, the build wins; each change came from looking at the frames and films:

- **Pages turn in a blink.** The page is only the heading's row over the same sky, so it fades in 100 ms and the cast moves the moment a step starts. The word in scene 1 erases inside scene 2's first step, not in the turn, which had held the cast back by half a second.
- **Scene 2:** the back card and the sun gather round the prompt card instead of leaving, so the prompt card reads as the mark grown large. Scene 8 ends on the same picture.
- **Scene 3:** the prompt card itself turns into the playing slide (the request becomes the slide) instead of a second card coming in from the right. The code types itself, so the tile stays out of it. The colour retype is gone: scene 5 shows every look, and doing it twice weakened both. The planet keeps its fast spin until scene 4 eases it back.
- **Scene 4:** the window grows to the room under the heading, not the whole stage, so the heading stays readable over it.
- **Scene 5:** the whole stage no longer washes into the picked preset. The picked card grows into the middle while the others go, and the window fades back in the deck's own look.
- **Scene 6:** when the window zooms in, the agent logos step up and the sun moves to the window's corner, so neither sits on the planet.
- **Scene 7:** no platform logos. A browser's bar on the audience screen and a desktop title bar on the presenter window show web and desktop, without logos nobody sourced.
- **Scene 8:** the final picture is the large mark round the setup card; the credit is the deck's `PresentorCredit` at the bottom edge rather than a `ClosingSlide`.
- **The loop:** after the last step the deck starts over from the empty sky, as it opens. `Autoplay` is a new core feature for this: `Deck(autoplay: Autoplay())` presses next once a step has been up for its `ref.plan`.

## Review notes

A fresh reviewer read the brief and Spine A only. What changed and what stays:

- Beat 6 answered a doubt nothing had raised; its reason now plants the question in beat 5's grid of eight looks.
- Beat 1's pieces carry no meaning yet when muted. Intended: the hook is the look, and each piece earns its role in the scene where it first acts.
- Actors and the presenter window are named in the notes, not shown before their beat. Intended: each is shown from the ground up in its own scene.

## Parking lot

- A camera flight around the planet between scenes (the best part of Spine B).
- A golden test frame flipping against its stored image in scene 6.
- Rehearsal timings from `presentor rehearsals` shown in the presenter window.
