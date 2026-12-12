# Presentor tour

A short deck that plays by itself as a silent loop, for the README film: the brand mark comes apart, its pieces act out one small talk from a sentence to the stage, and it ends on the one line setup.

```sh
presentor run presentor_tour              # play it in the launcher
presentor deck shoot presentor_tour --film  # film it headless
```

It plays on its own with `Deck(autoplay: Autoplay())`: every step stays up for the time its `ref.plan` gives it, and after the last step the deck starts over.

- `lib/world.dart`: the places and signals the scenes share
- `lib/cast.dart`: the cast, the brand mark's four pieces and what joins them
- `lib/mini_slide.dart`: the small talk about day and night inside the window
- `lib/boards.dart`: the grid of looks, the film strip and the handout
- `lib/scenes.dart`: the eight scenes
- `assets/logos`: the agents' official logos and where they come from (`NOTICE.md`)

The story, and how the build differs from the first plan, is in [`STORY.md`](STORY.md).
