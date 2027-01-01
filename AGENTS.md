# Agent guide

Guidance for coding agents working on the Presentor repository itself. People start with [CONTRIBUTING.md](CONTRIBUTING.md), which this file builds on. (Agents working in a talks folder get their own `AGENTS.md` from `presentor setup sync`; this one is for the framework.)

## The repository

- **The framework** is the root package `presentor` (`lib/`, `test/`). Its API is documented in [doc/guide.md](doc/guide.md); keep the guide in step with any public change.
- **The packages** live under `packages/`: `presentor_cli` (the `presentor` command, with `presentor studio`), `presentor_launcher` (the launcher app), `presentor_test` (golden tests and the headless deck tools), `presentor_timing` (pure Dart: script keys, the settings a key can take and `Overrides`, the one map of cells a deck plays with), `presentor_studio` (a talk's studio file, `studio.db`, the SQLite store of those settings) and `presentor_video` (video on slides, with the `video_player` plugin the framework itself stays free of).
- **The examples** under `examples/` are real decks and the best place to see the API at work. `apps/launcher` runs them; its goldens cover every stage of every example slide.
- **The skills** in `.claude/skills/` ship to every talks folder through `presentor setup sync`, so they hold only what is true for any talks folder. After changing one, run `dart run tool/bundle.dart` in `packages/presentor_cli`; a test fails until the bundle matches.
- **App icons** of the apps and examples are drawn from `assets/brand/icon-1024.png` by `tool/app_icons.sh <app folder>...`. After redrawing those of `apps/launcher`, run `dart run tool/bundle.dart` in `packages/presentor_cli`: the bundle carries them to every talks folder's launcher.
- **Generated files** (`talks.g.dart`, `style.g.dart`, `bundle.g.dart`, and `starter.g.dart`, the starter sounds the bundle tool writes from `packages/presentor_cli/starter_sounds`) are written by tools. Run `presentor generate` or the bundle tool instead of editing them; to change a starter sound, change `starter_sounds` and run the bundle tool.

## Commands

With the optional devenv shell (`devenv shell`), the pinned Flutter and these commands are on the path: `check` (formatting, analysis and every test), `fmt`, `presentor` (the command line from source), `run`, `deck` and `goldens`. Without devenv, use the Flutter release in `.flutter-version` and the plain commands from CONTRIBUTING.md; `tool/check.sh` is `check`.

- **After a change**, run `check changed`: formatting, analysis and the tests the change can affect, found through the imports, in one short result. `check changed --list` only tells what would run. Run `check` before the change goes to review.
- **Golden images** are redrawn on CI for the pushed branch (the `goldens` devenv script or the `update goldens` label on a pull request), never by hand: they only match on Linux.
- **Before saying a slide looks right**, render it with `presentor deck shoot` and look at the picture.

## Code rules

- No comments that narrate the code below them. Comments are for TODOs and public documentation of classes, functions and fields.
- Prefer guard clauses over nested `if` statements.
- Prefer double quotes for strings.
- Write durations with the extensions in their most readable form: `10.ms`, `500.milliseconds`, `5.seconds`, `1.minute`.
- In tests, every `expect` carries a `reason` that says what went wrong, for example `expect(result, equals(expected), reason: "the second click should reveal the chart")`.

## Writing

- Never use dashes as punctuation in prose (comments, docs, commit messages); use periods, commas, colons, semicolons or parentheses. A leading Markdown bullet is fine.
- Name roles, never people: "the presenter", "the developer".
- Commit messages follow [Conventional Commits](https://www.conventionalcommits.org); releases and changelogs are made from them.
- No AI or tool attribution in commits, pull requests or files.
