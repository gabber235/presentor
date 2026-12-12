<p align="center">
  <img src="assets/brand/icon-1024.png" alt="Presentor" width="120">
</p>

# Presentor

**Beautiful animated presentations, made by your AI coding agent.**

Turn plain words, notes or a paper into animated presentation slides with a finished look, without dragging boxes in PowerPoint, Keynote or Google Slides. Presentor is a free, open source presentation tool that runs locally on your computer with Claude Code, Codex, Gemini or Cursor.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/readme/tour-dark.webp">
  <source media="(prefers-color-scheme: light)" srcset="assets/readme/tour-light.webp">
  <img alt="Animated tour of Presentor: the brand mark assembles, a presenter asks an AI coding agent in one sentence for a presentation on day and night, the agent writes the slide code, changing a number speeds up the spinning planet, parts move smoothly across slides, the same slide previews in every light and dark colour theme, the agent inspects every frame headless, the presentation runs in a presenter view and exports PDF handouts, and the clip ends on the one line setup prompt." src="assets/readme/tour-light.webp">
</picture>

## Do you need to know how to code?

No. Describe who the presentation is for, what they should remember and how much time you have, or hand over a paper, notes, old slides or a link. Your AI agent plans the story with you, builds the animated slides, renders them to check the layout and revises them from plain feedback ("make this step calmer", "bring the chart in before I explain it").

## Start in one line

Paste this line into Claude Code, Codex, Gemini, Cursor or another coding agent:

```text
Set up Presentor for me: https://github.com/gabber235/presentor/blob/main/SETUP.md
```

Your agent checks your setup, installs the `presentor` command, creates a folder for your presentations, opens the style picker so you can choose a look, and starts planning your first presentation with you. Want to set it up by hand? Follow [SETUP.md](SETUP.md).

## What you can make

- **Conference and keynote presentations**: animated diagrams and visual scenes that move step by step with what you say.
- **Presentations from a paper or notes**: give your agent a research paper, rough outline, old deck or link, and turn it into a clear story before any slide is built.
- **Lectures and workshops**: slides with speaker notes, a countdown timer and exported PDF handouts (one page per speaking step) for your audience.
- **Product and technical demos**: animated charts, syntax highlighted code that morphs between steps, and a browser version you can present or share on the web.

## Why Presentor instead of a traditional slide editor?

- **Motion that carries the story**: elements glide, grow and stay on screen across slides instead of jumping cut to cut, so the audience follows one continuous visual scene.
- **A finished look without manual layout**: four built in colour themes (`sky`, `ocean`, `ember` and `graphite`) in light and dark mode, sky gradient or plain paper backgrounds, and slide templates with checked text contrast.
- **An agent that checks its own slides**: your agent renders screenshots and films of every slide (`presentor deck shoot`) and runs layout checks (`presentor deck lint`) to catch clipped, overlapping or unreadable text before you review.
- **Presenter view with notes and rehearsal timing**: a second window keeps your speaker notes synced to each animation step alongside the next step, a running clock, a laser pointer and a drawing pen. Record practice runs and run `presentor rehearsals <talk>` to see which steps run over time.
- **Free, local and open source**: licensed under MIT, with no account, subscription or hosted service. Every presentation stays on your computer as plain files you own and can version in git.

## Works with your agent and runs anywhere

- **Supported AI agents**: works with Claude Code, OpenAI Codex, Gemini, Cursor and any agent that reads `AGENTS.md`. Setup bundles skills (`talk`, `presentor`, `style` and `upgrade`) that teach your agent how to plan, build, style and check presentations, plus `presentor upgrade --check` and `presentor doctor` to keep your workspace healthy.
- **Present on desktop, web or paper**: run a native presentation app on macOS, Windows and Linux (with second screen presenter view and presentation clicker support), build a web version to present in the browser, or export PDF handouts.
- **Cost**: free and open source under the [MIT license](LICENSE).

## Examples

- [**Presentor tour**](examples/presentor_tour): the self playing presentation shown at the top of this page.
- [**Dissecting the Starlink**](examples/starlink): a full 15 minute paper presentation, thirteen scenes on one stage.
- [**Simple presentation**](examples/simple_presentation): a minimal standalone app launched with `Deck.run()`.

From a checkout of this repository, `presentor run` opens the examples in the launcher (`apps/launcher`).

## For developers

Under the hood, Presentor is a Flutter framework where every slide is a widget paired with a declarative animation script, signals and reusable actors.

- [The Presentor guide](doc/guide.md): talks folders, the API, theming, testing and headless tools.
- [SETUP.md](SETUP.md): the setup steps your coding agent follows.
- [CHANGELOG.md](CHANGELOG.md): changes per release.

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
