<p align="center">
  <img src="assets/brand/icon-1024.png" alt="Presentor" width="120">
</p>

# Presentor

**A Flutter framework for presentations that a coding agent builds with you.**

Every slide is Flutter code, animated step by step with the words you say. Tell your agent the story you want in plain words, and it builds the slides, applies a finished look in light and dark, checks every frame for layout issues, and keeps your presentations ready for desktop, web and handouts. Parts move smoothly across slides instead of jumping cut to cut, so you spend your time on the story rather than nudging boxes.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/readme/tour-dark.webp">
  <source media="(prefers-color-scheme: light)" srcset="assets/readme/tour-light.webp">
  <img alt="Animated tour of Presentor: the brand mark assembles, a presenter asks a coding agent in one sentence for a presentation on day and night, the agent writes Flutter slide code, changing a number speeds up the spinning planet, parts move smoothly across slides, the same slide previews in every light and dark colour theme, the agent inspects every frame headless, the presentation runs in a presenter view and exports handouts, and the clip ends on the one line setup prompt." src="assets/readme/tour-light.webp">
</picture>

## Get started

Paste this one line into your coding agent (Claude Code, Codex, Gemini, Cursor or another):

```text
Set up Presentor for me: https://github.com/gabber235/presentor/blob/main/SETUP.md
```

Your agent checks Flutter, installs the `presentor` command, creates a talks folder, lets you pick a look, and starts planning your first presentation with you. [SETUP.md](SETUP.md) lists every step it follows, and you can also run them yourself.

## What you get

- **One talks folder for every deck**: a single launcher app that runs your presentations on macOS, Windows, Linux and the web.
- **Slides as Flutter code**: each slide is a widget paired with a script of animation steps. Actors move, morph and stay on stage across slides, so a presentation flows as one scene.
- **Speaker notes next to the motion**: write what you say beside the step it explains. The presenter view shows your notes, the next step, a live preview and the clock.
- **Rehearsal timing**: record practice runs and see how long each step takes, so you know what to trim before going on stage.
- **A finished look out of the box**: four colour presets in light and dark (`sky`, `ocean`, `ember` and `graphite`), sky gradient or plain paper backgrounds, and ready made slide templates.
- **PDF handouts**: export one page per speaking step, ready to share after the presentation.
- **Visual checks for your agent**: headless screenshots, films and layout lint (`presentor deck`), plus golden tests that catch unintended pixel changes.
- **Built in agent skills**: bundled skills teach your agent how to plan a presentation, build and inspect slides, pick a style, and keep the folder current (`presentor upgrade`, `presentor doctor`).

## Working with your agent

- **Start with the story, not the slides.** Say who the audience is, what they should take away, and how much time you have. The `talk` skill shapes that into a brief and a story before any code is written.
- **Share your source material.** Hand over notes, old slides, a paper or a link, and let the agent propose the scenes.
- **Review in plain words.** Run `presentor run <talk>` and click through. Ask for changes the way you think about them ("this step feels crowded", "bring the chart in before I explain it").
- **Let the agent check its own work.** With `presentor deck shoot` and `presentor deck lint`, the agent renders any slide headless and inspects it before calling it done.
- **Rehearse, then adjust.** Practice in the presenter view and check `presentor rehearsals <talk>` to see which steps run long.
- **Stay up to date.** Run `presentor upgrade --check` when you start a session, and `presentor doctor` if anything seems wrong.

## Examples

- [**Presentor tour**](examples/presentor_tour): the self playing deck shown at the top of this page.
- [**Dissecting the Starlink**](examples/starlink): a full 15 minute paper presentation, thirteen scenes on one stage.
- [**Simple presentation**](examples/simple_presentation): a standalone Flutter app launched with `Deck.run()`.

From a checkout of this repository, `presentor run` opens the examples in the launcher (`apps/launcher`).

## Documentation

- [The Presentor guide](doc/guide.md): talks folders, the API, theming, testing and headless tools.
- [SETUP.md](SETUP.md): the setup steps your coding agent follows.
- [CHANGELOG.md](CHANGELOG.md): changes per release.

## Packages

| Package | What it is |
| --- | --- |
| [`presentor`](.) | The framework: slides, signals, animation, actors and the world, themes and templates |
| [`presentor_cli`](packages/presentor_cli) | The `presentor` command: create, run, check, build and upgrade a talks folder |
| [`presentor_launcher`](packages/presentor_launcher) | The launcher app: presentation picker, presenter view, style picker and handouts |
| [`presentor_test`](packages/presentor_test) | Golden tests, layout lint, probes and the Flutter side of `presentor deck` |

## Contributing

Issues and pull requests are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md) for the development setup and how changes are made, and [SECURITY.md](SECURITY.md) to report a vulnerability.

## License

[MIT](LICENSE). Bundled fonts and the logos in the examples keep their own licenses; see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
