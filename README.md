<p align="center">
  <img src="assets/brand/icon-1024.png" alt="Presentor" width="120">
</p>

# Presentor

**Talks your coding agent builds with you: every slide is Flutter code, animated step by step with the words you say.**

<!--
  Demo films go here once the showcase supplies them. Each slot is one image or
  film; uncomment it and fill in the check and the picture.

  ![The Presentor tour](https://fearlezz.seamlezz.net/showcase/gabber235/presentor/<check>/<picture>)
  ![A scene of the Starlink talk](https://fearlezz.seamlezz.net/showcase/gabber235/presentor/<check>/<picture>)
  ![The presenter view](https://fearlezz.seamlezz.net/showcase/gabber235/presentor/<check>/<picture>)
-->

## Get started

Paste this one line into your coding agent (Claude Code, Codex, Gemini, Cursor or another):

```text
Set up Presentor for me: https://github.com/gabber235/presentor/blob/main/SETUP.md
```

The agent checks Flutter, installs the `presentor` command, makes a talks folder, lets you pick a look and starts planning your first talk with you. [SETUP.md](SETUP.md) holds the steps it follows; you can also follow them by hand.

## What you get

- **A talks folder** that is ready to present: one launcher app for all your talks on macOS, Windows, Linux and the web.
- **Slides as code**: each slide is a Flutter widget with a script of steps. Things move, morph and stay on stage across slides, so a talk flows like one scene.
- **Your words next to the motion**: each step carries what you say, so the presenter view shows your notes, the next step and the time.
- **Rehearsals** that record how long each step takes, so you know where the time goes.
- **A finished look without design work**: colour sets for light and dark, a sky or paper background, and ready made slide templates.
- **Handouts** as a PDF, one page per step that matters.
- **Checks your agent can run**: headless screenshots, films and lint of any slide (`presentor deck`), and golden tests that catch a moved pixel.
- **Skills for your agent** that teach it to plan a talk, build slides and keep the folder up to date (`presentor upgrade`, `presentor doctor`).

## Working with your agent

- **Start from the story, not the slides.** Tell the agent who the talk is for, what they should leave with, and how long you have. The `talk` skill turns that into a brief and a story before any slide code.
- **Give it your material.** A paper, old slides, notes or a link: the agent reads them and proposes the scenes.
- **Review in the launcher.** Run `presentor run <talk>` and click through. Say what feels off in plain words ("this step is too busy", "the chart should arrive before I explain it").
- **Ask for pictures, not promises.** The agent can render any slide and step headless with `presentor deck shoot` and look at it before it says a slide is done.
- **Rehearse, then trim.** Rehearse with the presenter view, then ask the agent where the time went; `presentor rehearsals <talk>` shows it per step.
- **Keep it current.** Start a session with `presentor upgrade --check`, and run `presentor doctor` when something is off.

## Examples

- [**Presentor tour**](examples/presentor_tour): a short deck that plays by itself and shows the look and the motion.
- [**Dissecting the Starlink**](examples/starlink): a full 15 minute paper talk, thirteen scenes on one stage.
- [**Simple presentation**](examples/simple_presentation): a standalone Flutter app with one `Deck.run()`.

From a checkout, `presentor run` in this repository opens the examples in the launcher (`apps/launcher`).

## Documentation

- [The Presentor guide](doc/guide.md): talks folders, the API, theming, testing and the headless tools.
- [SETUP.md](SETUP.md): the setup steps a coding agent follows.
- [CHANGELOG.md](CHANGELOG.md): what changed per release.

## Packages

| Package | What it is |
| --- | --- |
| [`presentor`](.) | The framework: slides, signals, animation, the world and its actors, themes and templates |
| [`presentor_cli`](packages/presentor_cli) | The `presentor` command: create, run, check, build and upgrade a talks folder |
| [`presentor_launcher`](packages/presentor_launcher) | The launcher app of a talks folder: talk picker, presenter view, style picker, handouts |
| [`presentor_test`](packages/presentor_test) | Golden tests, lint, probes and the Flutter side of `presentor deck` |

## Contributing

Issues and pull requests are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md) to get a development setup and for how changes are made, and [SECURITY.md](SECURITY.md) to report a vulnerability.

## License

[MIT](LICENSE). Bundled fonts and the logos in the examples keep their own licenses; see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
