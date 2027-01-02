<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/readme/banner-dark.webp">
  <source media="(prefers-color-scheme: light)" srcset="assets/readme/banner-light.webp">
  <img alt="Presentor: beautiful animated presentations, made by your AI coding agent." src="assets/readme/banner-light.webp">
</picture>

Tell Claude Code, Codex, Gemini or Cursor what your presentation is about, or give it a paper or your notes, and it builds the slides for you. Things on screen move from one slide to the next instead of cutting, and every deck comes with a designed look in light and dark. Presentor is free and open source, and everything runs on your own computer.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/readme/tour-dark.webp">
  <source media="(prefers-color-scheme: light)" srcset="assets/readme/tour-light.webp">
  <img alt="Animated tour of Presentor: the brand mark assembles, a presenter asks an AI coding agent in one sentence for a presentation on day and night, the agent writes the slide code, changing a number speeds up the spinning planet, parts move smoothly across slides, the same slide previews in every light and dark colour theme, the agent inspects every frame headless, the presentation runs in a presenter view and exports PDF handouts, and the clip ends on the one line setup prompt." src="assets/readme/tour-light.webp">
</picture>

**[Watch the full Starlink demo on YouTube (9:26)](https://youtu.be/3xwn3u7WIt4)** · [Explore the slide code](examples/starlink)

## Do I need to know how to code?

No. You talk to your agent the way you would brief a designer: who the audience is, what they should remember, how long you have. It plans the story with you first, then builds the slides and looks at the result itself before showing you. When something is off, say so in plain words, like "this step is too busy" or "bring the chart in before I explain it".

## Start in one line

Paste this into your coding agent:

```text
Set up Presentor for me: https://github.com/gabber235/presentor/blob/main/SETUP.md
```

The agent installs the `presentor` command, makes a folder for your presentations, lets you pick a look and starts on your first presentation with you. If you prefer to do it yourself, [SETUP.md](SETUP.md) has the same steps.

## What people make with it

- Conference presentations where a diagram builds up step by step while you explain it.
- A presentation from a research paper. Give the agent the PDF and it proposes the story before any slide exists.
- Lectures and workshops, with your notes on a second screen and a PDF handout for the audience.
- Product and code demos, with charts that animate and code that changes in place between steps.

## How it differs from PowerPoint, Keynote or Google Slides

You don't place boxes by hand. The agent writes each slide, and the motion carries the story: parts of a slide stay on stage, glide, grow and change shape as you click through, so the audience follows one picture instead of a series of separate pages.

You get a finished look without manual layout. During setup you pick one in the style picker: four colour themes (sky, ocean, ember and graphite), each in light and dark, on a sky or paper background. If none of them fits, ask your agent for your own colours and background, for example your brand colours. The themes have checked text contrast.

The agent checks its own work. After every change it runs one check (`presentor check`) that finds text that is cut off, covered or too small and motion that flickers or jumps, and it looks at pictures and short films of the slides (`presentor shoot`, `presentor film`), before you see it.

When you present, the presenter view shows your notes for the current step, the next step and a clock, and it has a laser pointer and a pen. Rehearse with it and `presentor list <talk>` shows how long each step usually takes, next to your plan.

There is no account or subscription. Your presentations are plain files on your computer that you can keep in git.

## Agents and platforms

It works with Claude Code, Codex, Gemini, Cursor and other agents that read `AGENTS.md`. Setup gives your agent skills for planning a presentation, building slides, choosing a style and upgrading (`presentor upgrade --check`, `presentor doctor`).

You can present from the desktop app on macOS, Windows or Linux, with the presenter view on a second screen and a clicker. You can also build a web version to present in a browser, or export a PDF handout.

Presentor is free under the [MIT license](LICENSE).

## Examples

- [Presentor banner](examples/presentor_banner): the animated banner at the top of this page, one slide filmed in a seamless loop.
- [Presentor tour](examples/presentor_tour): the presentation playing near the top of this page.
- [Dissecting the Starlink](examples/starlink): a 15 minute presentation of a research paper, thirteen scenes on one stage.
- [Simple presentation](examples/simple_presentation): a small standalone app started with `Deck.run()`.

In a checkout of this repository, `presentor run` opens the examples in the launcher (`apps/launcher`).

## For developers

Presentor is a Flutter framework. Each slide is a widget with a script of animation steps, and the steps carry the presenter's words.

- [The Presentor guide](doc/guide.md): talks folders, the API, theming, testing and the headless tools.
- [SETUP.md](SETUP.md): the setup steps your coding agent follows.
- [CHANGELOG.md](CHANGELOG.md): changes per release.

| Package | What it is |
| --- | --- |
| [`presentor`](.) | The framework: slides, signals, animation, actors and the world, themes and templates |
| [`presentor_cli`](packages/presentor_cli) | The `presentor` command: create, run, check, build and upgrade a talks folder |
| [`presentor_launcher`](packages/presentor_launcher) | The launcher app: presentation picker, presenter view, style picker and handouts |
| [`presentor_studio`](packages/presentor_studio) | A talk's studio file: the SQLite store of the holds, lengths and times it plays with over its code |
| [`presentor_test`](packages/presentor_test) | Golden tests, layout lint and the Flutter side of `presentor list`, `check`, `shoot` and `film` |
| [`presentor_timing`](packages/presentor_timing) | Pure Dart: script keys, settings and `Overrides`, the one map of cells a deck plays with in place of its code |
| [`presentor_video`](packages/presentor_video) | Video on slides: a clip frozen on its first frame until the script plays it, with sound, looping and an end to wait for |

## Contributing

Issues and pull requests are welcome. [CONTRIBUTING.md](CONTRIBUTING.md) explains the development setup and how changes are made. To report a vulnerability, see [SECURITY.md](SECURITY.md).

## License

[MIT](LICENSE). Bundled fonts and the logos in the examples keep their own licenses; see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
