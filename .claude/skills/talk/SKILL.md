---
name: talk
description: Use when asked to make a new talk, presentation or Presentor deck (from a paper, lesson material, notes or a loose idea), when asked to rework the story, order or flow of an existing deck, or when the presenter sends feedback from a run through. Use before writing any slide code for a new talk.
---

# Making a talk

The slides make visible what the presenter says while they say it. Work from coarse to fine and never commit early: each phase is cheap to redo until the next one starts. Build and check slides with the `presentor` skill.

## Phases

Finish each phase with the presenter's approval. Before showing anything, check it against the phase's bar yourself.

Each phase writes its result to a Markdown file in `docs/<talk>/` of the talks folder, with `<talk>` the talk's package name: `brief.md` for the brief, `story.md` for the spine and later the scenes. These files are the single source; the presenter edits them too. An older talk may keep them in `docs/drive/<talk>/` instead; use the folder that already exists. An agent that can publish shared editable pages may also share one for review, but changes made there go back into the file.

| Phase | Make | Bar |
| --- | --- | --- |
| 1 Brief (`brief.md`) | Source read in full; length, audience level, hard requirements | The presenter confirms them |
| 2 Story spine (`story.md`) | One message; beats in order, each with why it stands there | A fresh reviewer can follow the story |
| 3 Scenes and transitions (`story.md`) | Shared world and cast; per scene, steps of say, show, between clicks and the move into the next | Each step shows its words; the deck is one world |
| 4 Polish | One scene at a time | Looked at, readable, on theme, paced, every lint judged |
| 5 Rehearse and ship | Fixes from the presenter's run throughs | The presenter can give it |

Never propose a slide list, a "slides first, animation later" step, or a polished scene before the scenes and transitions are approved.

**1 Brief.** Find the expectations where they live (course pages, assignment, earlier deck) or ask, and write them to `docs/<talk>/brief.md`. A loose brief shrinks the phases but never skips the spine. What the audience knows gets a quick reminder; what is new is explained from the ground up.

**2 Story spine.** Show the whole talk early: which beats, and why in this order (a hook, a consequence, something the next beat needs, an ending that returns to the opening). Keep it scannable, details folded away. Check:
- everything a beat needs is explained before it, for this audience, and not long before;
- related things stay together, and each move to the next beat has a clear reason;
- findings come in the order they are shown, and no number is quoted before the beat that shows where it comes from.

Give the spine to a fresh reviewer (another agent or a person who gets only the spine and the audience) and fix where it lost the thread before showing it. Write the spine to `docs/<talk>/story.md`, where the presenter can reorder beats and leave notes, with a parking lot for cut ideas and never keep, maybe or cut marks. Sharing it as an editable page is optional; without one, show the file or a rendered page each round.

**3 Scenes and transitions.** A deck is one world of actors and one script; a scene is a chapter of that script that begins where the last step left the world. Fix the world for the whole deck first: one open stage or pages with slots, rooms and a running heading, the layout language, and the cast of recurring actors with their main poses and behaviours. Then break each scene into steps: what is said, the change in the world that shows it (actors entering, moving, changing state or leaving), and what keeps moving until the next click (hold at rest, loop in the scene, or run on as an actor's behaviour or clock continues into later steps). Design the transitions now: how the world moves from the end of one scene into the next, with actors gliding to a new pose or to a new slot beside a page turn while unneeded ones leave, never a plain fade or a jump to a new layout. Add the world, cast, steps and transitions to `story.md` under its beats, and have the presenter approve them before any scene is built.

**4 Polish.** Per scene: check facts against the source, build, look at it yourself, film it, show it. The presenter's approval closes it. For a big batch, give builders their own scenes plus the transitions into them and `story.md` as the brief, and have a fresh reviewer check each.

**5 Rehearse and ship.** Feedback often comes as screen recordings with the presenter's voice: read the frames and transcript before changing anything, and turn every remark into a fix or a question.

## Behave

- **Ask about direction, then build.** Ask at decisions that shape the work (message, spine, look, riskiest scene) with rendered options and a recommendation, one question per round. Once direction is set, stop asking about small things.
- **"Go ahead" before they have read the page is not approval.** Wait.
- **Never show unchecked work.** Look at every picture, film or plan yourself first.
- **Say how good it is:** which bar it meets, where you are least sure, and what stills cannot show (pacing, feel) that they should check.
- **Keep one living file per phase**, updated in place. Report what changed per slide and what is open; no process essays.
- **Report honestly.** A bug that did not reproduce is not fixed.

## What makes it good

- **Show what is said, do not write it.** Listening while reading is hard; listening while watching is easy. Draw what the words describe at the moment they say it; cut labels and charts that only restate them.
- **Animate with the twelve principles** (staging, anticipation, timing, slow in and out, arcs, follow through and overlapping action, secondary action, pose to pose, exaggeration, solid drawing, appeal) to direct the eye.
- **One thing at a time.** Groups land in turn; a loop never pulls the eye from the new change; nothing moves while the audience reads. Big things move less than small ones.
- **Pace with the words.** Motion finishes inside its spoken line, fast parts slow enough to read, no dead pauses. A step is one new idea; motion that only completes the last one plays on without a click.
- **Accurate and coherent.** As accurate as the source while easy to follow: add realism where the point or the sense needs it, simplify where it gets in the way. The usual mistake is too abstract; every picture must make physical sense.
- **Normal case first**, so the odd one stands out; refer back to pictures the audience knows.
- **Readable when it matters.** What is talked about now is big; zoom to it. Never keep space empty for later; hide what does not matter yet.
- **The deck's look:** its theme and building blocks, colourful, playful, professional, light and dark.

## Notes and timing

Notes are read aloud, so write them as a presenter talks: spoken openers ("So", "Now", "Here's the trick"), a chain of reasons from the human problem to the name, a question then its answer, "we" and "you", contractions, units in full. Never colon lists, captions, quiz lines or tacked on metaphors. Question every line, including the ones that seem fine.

Timing comes from rehearsal; estimates are rough and the presenter speaks slower live. Leave slack, trim after rehearsal, and add extras (such as a critique) only when the brief requires them.
