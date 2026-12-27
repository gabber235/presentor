# Contributing to Presentor

Thanks for helping. Bug reports, ideas, documentation and code are all welcome. By taking part you agree to the [code of conduct](CODE_OF_CONDUCT.md).

## Before you start

- **A bug**: open an issue with the bug template; a small deck or slide that shows it helps most.
- **A feature or a larger change**: open an issue first, so the design can be agreed before the code.
- **A security problem**: do not open an issue; see [SECURITY.md](SECURITY.md).

## Development setup

Use the [pinned Flutter release](https://github.com/gabber235/presentor/blob/main/.flutter-version) for CI and golden images. A newer release can work for everyday edits.

```sh
git clone https://github.com/gabber235/presentor
cd presentor
flutter pub get
```

The repository is a [pub workspace](https://dart.dev/tools/pub/workspaces): one `flutter pub get` at the root resolves every package into one `pubspec.lock`, and `flutter analyze` at the root checks all of them.

### Optional: devenv

[devenv](https://devenv.sh) gives the pinned Flutter, every tool (such as `ffmpeg`, which the studio clip tests make and measure audio with, and `git-lfs`, which the setup tests install hooks with), and git hooks that keep commits formatted, conventional and free of secrets. Run `devenv shell`; it lists its commands:

```sh
check         # locked dependencies, formatting, analysis, every test (what CI runs)
tests         # the tests of every workspace package
fmt           # format every Dart file
presentor     # the presentor command line, run from source
run           # the launcher with the example decks; run starlink for one
deck          # render and inspect a deck's slides headless: deck help
goldens       # redraw the golden images on CI for the pushed branch
```

To move to another Flutter release, change `.flutter-version`, run `devenv update flutter-overlay` when the release is new, and `flutter pub get`.

### Without devenv

Use the release in `.flutter-version`. Put `ffmpeg`, `ffprobe` and `git-lfs` on the path for the Studio and setup tests. For Linux video see [GStreamer](doc/video.md). Linux users can install `secret-tool` to store a Freesound key.

```sh
dart format .
flutter analyze
flutter test                                        # the framework
(cd packages/presentor_cli && dart test)
(cd packages/presentor_launcher && flutter test)
(cd packages/presentor_test && flutter test)       # needs ffmpeg, as on CI
(cd packages/presentor_timing && dart test)
(cd packages/presentor_studio && dart test)
(cd packages/presentor_video && flutter test)
(cd examples/fold_in_half && flutter test)
(cd examples/moon_thief && flutter test)
(cd examples/traffic_jam && flutter test)
(cd examples/starlink && flutter test)
(cd examples/presentor_tour && flutter test)
(cd examples/presentor_banner && flutter test)
(cd apps/launcher && flutter test --exclude-tags guard)
dart run packages/presentor_cli/bin/presentor.dart help
```

## Repository layout

| Path | What it is |
| --- | --- |
| `lib/`, `test/` | The `presentor` package |
| `packages/presentor_cli/` | The `presentor` command: `create`, `add`, `talks`, `run`, `deck`, `rehearsals`, `studio`, `sounds`, `build`, `generate`, `setup`, `upgrade`, `doctor` |
| `packages/presentor_launcher/` | The launcher: a picker with every talk, the presenter stage and handout export; `runLauncher(talks)` |
| `packages/presentor_studio/` | A talk's studio file (`studio.db`): the SQLite store of its settings that the launcher, the deck tool and the command line read and write |
| `packages/presentor_test/` | Golden tests, takes, frame inspection, lint, probe and the Flutter side of `presentor deck` |
| `packages/presentor_timing/` | Pure Dart: script keys, the settings a key can take and `Overrides`, the one map of cells a deck plays with in place of its code |
| `packages/presentor_video/` | Video on slides with the `video_player` plugin, kept out of the framework so it stays free of plugins |
| `apps/launcher/` | The launcher app of this repository, which runs the example decks |
| `examples/moon_thief/` | A mystery with a live decision |
| `examples/traffic_jam/` | A traffic simulation with a clock you can scrub |
| `examples/fold_in_half/` | A folding poster you can drag |
| `examples/presentor_tour/` | A short deck that plays by itself |
| `examples/presentor_banner/` | A banner example with one slide filmed in a seamless loop (`tool/render.sh`) |
| `examples/starlink/` | The demo talk: a 15 minute paper talk |
| `examples/simple_presentation/` | A standalone app using `Deck.run()` |
| `.claude/skills/` | The skills every talks folder gets for its coding agent |
| `doc/guide.md` | The guide and links to recipes |

The framework is organised by feature under `lib/src/`. Start with `package:presentor/presentor.dart` for slides. Optional libraries include `quiz.dart`, `style.dart`, `recovery.dart` and `takes.dart`. Tools that drive the animator directly need the unstable `engine.dart` library.

| Folder | What it holds |
| --- | --- |
| `core/` | Signals, `Knob`s, `Slide`, `ConsumerWidget`, `random` |
| `script/` | `Script`, its combinators and the `ScriptPlayer` that runs everything that moves |
| `animation/` | `Animator` and its `AnimationRef`, stages and beats, the play through of a deck |
| `quiz/` | The optional `Quiz` extension: players, awards, scores and celebrations |
| `presentation/` | `Presentation`, `Presentor`, `Deck`, `SlideAtStage`, windows, presenter view, `TalkClock`, rehearsals, keys, timer |
| `theme/` | Slide design tokens and fonts |
| `world/` | The world, its actors and places, page turns, item lists and rooms |
| `widgets/` | Primitives, transition and spotlight, graph, pager, layout, effects |
| `templates/` | Ready made slides |
| `debug/` | The debug HUD and `Inspect` |
| `extensions/`, `hooks/` | Small helpers |

## Making a change

1. Branch from `main`.
2. Keep the change focused; add or update tests next to it. Every `expect` carries a `reason`.
3. Update [doc/guide.md](doc/guide.md) when the public API or a command changes.
4. Changed a skill in `.claude/skills/`? Run `dart run tool/bundle.dart` in `packages/presentor_cli`.
5. Changed how a slide looks? Push, then redraw the goldens on CI (the `update goldens` label on the pull request, or `goldens` in the devenv shell). Golden images only match on Linux, so never commit images drawn elsewhere.
6. Run `check` (or the commands above) before you open the pull request.

### Commit messages

Commits follow [Conventional Commits](https://www.conventionalcommits.org): `feat: ...`, `fix: ...`, `docs: ...`, `test: ...`, `chore: ...`, with a scope where it helps (`feat(cli): ...`). Releases, version numbers and changelogs are made from them by release-please, so the type matters: `feat` is a new feature, `fix` a bug fix, and `!` or a `BREAKING CHANGE:` footer a breaking change.

### Style

The [agent guide](https://github.com/gabber235/presentor/blob/main/AGENTS.md) has the full rules. Use guard clauses, double quotes and durations like `500.ms`. Skip comments that narrate code. Avoid dashes as punctuation in prose.

## Releases

The packages share one version. release-please (`.github/workflows/release-please.yml`, configured in `release-please-config.json`) keeps one release pull request open from the conventional commits on `main`. Merging it tags every package, and each tag publishes its package to pub.dev (`.github/workflows/publish.yml`). [doc/releasing.md](doc/releasing.md) has the details, the one-time setup and what a new package needs.
