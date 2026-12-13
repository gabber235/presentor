# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.1.3](https://github.com/gabber235/presentor/compare/presentor-v0.1.2...presentor-v0.1.3) (2026-12-13)


### Bug Fixes

* draw the Android and maskable web icons too, and say how to settle an image ([df59bb7](https://github.com/gabber235/presentor/commit/df59bb7ccf61476f25d25e1de60e1516370ad3d3))
* give every launcher Presentor's icon instead of Flutter's ([ccf39d2](https://github.com/gabber235/presentor/commit/ccf39d2d49e66b8cb4a566c46d22a8e195968d9e))
* give every launcher Presentor's icon instead of Flutter's ([92aec6b](https://github.com/gabber235/presentor/commit/92aec6b904f07eb20fcbe7fcb71fac445484b27e))

## [0.1.2](https://github.com/gabber235/presentor/compare/presentor-v0.1.1...presentor-v0.1.2) (2026-12-13)


### Features

* animated README banner, made with Presentor ([450a004](https://github.com/gabber235/presentor/commit/450a0040a087735b8cac8b71620c43da6d97fd91))
* **examples:** a README banner filmed from one looping slide ([6ed52d2](https://github.com/gabber235/presentor/commit/6ed52d2bcc573c7f8802dd583992ee5b3b31b8ff))
* **examples:** each banner theme sets the name in its own font ([dc720fc](https://github.com/gabber235/presentor/commit/dc720fcf6f0057d144b70785452583567b81a3e3))


### Bug Fixes

* **examples:** banner glow fades out inside its edges, clean ball run ([2d652da](https://github.com/gabber235/presentor/commit/2d652da2ec66359feef78707f34390070dd5f6ae))
* **examples:** banner glow fades out inside its edges, clean ball run ([c1749cb](https://github.com/gabber235/presentor/commit/c1749cb6749eb4e7f874a0aec5258e6864818db2))
* **examples:** banner keeps the brand icon, stays inside its edges and loops cleanly ([c1cc824](https://github.com/gabber235/presentor/commit/c1cc8244568050495774b3ecc601b0cb0cd217d5))

## [0.1.1](https://github.com/gabber235/presentor/compare/presentor-v0.1.0...presentor-v0.1.1) (2026-12-13)


### Miscellaneous Chores

* **presentor:** Synchronize presentor versions

## 0.1.0

The first public release of the `presentor` package.

### Added
- **Letter width**: `LetterLook.width` draws a letter wider or narrower on the font's width axis (`wdth`), as `weight` does on its weight axis, and `LetterEffect.stretch` brings letters in condensed and light, stretching out to their full width on a spring and claiming their room as they go. IBM Plex Sans, the slide font, has the axis
- **Spinning thread warning**: in debug and profile builds, a thread or behaviour that plays 1000 steps in one frame without time passing is reported once through `FlutterError.reportError`, naming the slide and the actor. It catches a loop that ends a `waitUntil` and yields without time passing, which repeats its step a thousand times every frame; the timing itself is unchanged
- **Talks folders that stay current**: a coding agent can set up, check and upgrade a folder made by `presentor create`
  - `presentor setup sync [--agent claude|codex|gemini|cursor|all]` writes the `talk` and `presentor` skills for each agent the folder uses, a Presentor part of `AGENTS.md` between `<!-- presentor:begin -->` and `<!-- presentor:end -->`, and an `@AGENTS.md` line in `CLAUDE.md` and `GEMINI.md`; `presentor create` runs it. A new agent is one entry in the agent table
  - `.presentor/managed.json` records the sha256 of each runner and skill file; upgrades replace untouched files and keep changed ones, with the new template next to them as `<file>.presentor-new`
  - `presentor upgrade` bumps hosted Presentor packages to the latest on pub.dev, runs `flutter pub get`, refreshes the managed files and skills, runs `presentor generate` and `dart fix --apply`, then prints notes for the agent from `migrations/<version>.md`; `--check` only reports
  - `presentor doctor` checks the Flutter version, the workspace, the launcher, the talks, the generated files, the managed files and the skills, prints a fix for each problem and exits non zero on one
  - Other commands check pub.dev at most once a day and print one line when a newer Presentor is out; silent without network
- **Autoplay**: `Deck(autoplay: Autoplay())` and `Presentation(autoplay: ...)` press next by themselves, so a deck plays on its own as a film or a loop
  - Every stage stays up for its `ref.plan`, or `Autoplay.step` without one; a stage still in motion moves on once it rests
  - After the last stage the deck starts over from the world it opens on; `loop: false` stops there
- **presentor deck film**: `presentor deck film <talk> [--theme light|dark] [--fps 60] [--output path.mp4]` films one loop of a deck as its autoplay plays it, through the real presentation on a fixed frame grid, and pipes every frame to ffmpeg into an mp4
  - The film starts on the first frame and stops on the frame before the deck starts over, so a looping player makes the same cut the loop does; the report lists when each stage starts
  - Says so and stops when ffmpeg is not on PATH; a deck without autoplay films with the default `Autoplay`
  - `Deck.withAutoplay` gives a copy of a deck that plays on its own
- **presentor deck film**: `presentor deck film <talk> [--theme light|dark] [--fps 60] [--output path.mp4]` films one loop of a deck as its autoplay plays it, through the real presentation on a fixed frame grid, and pipes every frame to ffmpeg into an mp4
  - The film starts on the first frame and stops on the frame before the deck starts over, so a looping player makes the same cut the loop does; the report lists when each stage starts
  - Says so and stops when ffmpeg is not on PATH; a deck without autoplay films with the default `Autoplay`
  - `Deck.withAutoplay` gives a copy of a deck that plays on its own
- **Style picker**: A Style button on the launcher's stage previews the selected talk in every colour preset, light and dark, on the sky or the paper, and picks one for the talks folder
  - Saves the pick into the root pubspec's `presentor: style:` with `yaml_edit`, keeping every other key and comment; then `presentor generate` applies it
  - `presentor run` passes `--dart-define=TALKS_ROOT=<folder>` so the launcher knows where to save; on the web or without it the picker shows the YAML to paste and copies it
- **presentor create**: `presentor create <folder>` makes a talks folder that is ready to present in one command
  - A pub workspace with a launcher app from `flutter create` (desktop and web), the multi window runner files written over it, and a first talk made of the slide templates with a lint test
  - `--style sky|ocean|ember|graphite` and `--talk <name>`; `--framework <path>` or `--framework-git <url>[#ref]` until the packages are on pub.dev
  - Runs `flutter pub get` and `presentor generate`, then prints the next step
- **Folder style**: `presentor: style:` in the root pubspec with `colors: <preset>` and `background: sky|paper`, overridable per talk; `presentor generate` writes it to `lib/style.g.dart` in each talk as `talkColors` and `talkBackground`. New folders get sky colours on the sky background; folders without `background` keep the paper
- **Your own look**: a talks folder can have colours of its own, such as brand colours, and every talk follows them
  - `colors:` in `presentor: style:` may be a map: `from: <preset>` plus `shapes` (two to five), `paper`, `raised`, `ink` and `muted` as `"#RRGGBB"`, and `dark:` with the same keys; the plain preset name still works
  - `SlideColors.custom(from:, light:, dark:)` with `CustomPalette` builds it: dark slides take slightly lighter light shapes, and accents are the shapes shaded with `readableShade` until text reaches WCAG AA
  - `presentor generate` and `presentor doctor` warn when a given colour leaves text below WCAG AA on its paper or cards, or white text on the title slide's panel; bad hex, a wrong number of shapes and unknown keys stop with a message
  - The launcher's style picker shows the folder's own look first and picked, and asks before a preset replaces it
  - Setup asks whether the person wants a ready made look or their own, and the `style` skill covers taking colours from a logo or website
- **Slide backgrounds**: `Deck(background: SlideBackground.sky)` paints every page with the sky's gradient instead of the plain paper; `SlideBackground` is a theme extension, so thumbnails, handouts and the presenter view show it too. Decks without one look as before
- **Made with Presentor credit**: People who see a deck know which tool made it
  - `PresentorCredit`, the project mark and the words "Made with Presentor" in the muted text colour, at the bottom edge of a `ClosingSlide` and of the last page of an exported handout (unless that page is a `ClosingSlide` already); no other slide shows it
  - On by default; `Deck(credit: false)` turns it off everywhere, through `PresentorCreditScope`
- **Style basics**: A deck looks finished with no styling of its own and restyles in one line
  - `SlideColors`, a light and a dark `SlidePalette` as one preset: `sky` (the default, the colours of the sky ingredients), `ocean`, `ember` and `graphite`; every preset passes the contrast checks
  - `buildTheme(brightness, colors: ...)` and `Deck(colors: ...)` build the themes from a preset
  - `SlideTheme.numbers`, a text style for figures with digits of one width
  - `ContentSlide`, a template with a heading and one body centred in the room below it
  - `SlidePalette.onSecondaryShape` for text on a fill of the second shape colour
- **Web builds**: `flutter build web` of a launcher app compiles and presents a deck in the browser, in one window
  - `package:presentor/presentor.dart` no longer imports `dart:io` on the web; `HandoutRenderer` and the handout PDF exist only where `dart:io` does
  - On the web the launcher hides handout export and does not record rehearsals; the theme mode and the debug position are not remembered
- **Style ingredients**: New library `package:presentor/style.dart` with pieces of a sky look to compose per talk
  - `SkyLook` gathers the sky's colours from the slide theme
  - `SkyBackground` and `SkyPainter` paint the sky's gradient
  - `TileCanvas` strokes: `drawSky`, `drawTile`, `drawMosaic` and `drawBeam`
  - `TilePlanet`, a turning mosaic planet of sea and land, and `tileWaveAt` for shimmering sea tiles
  - `TileStars`, a seeded field of twinkling tile stars that step aside for what passes
- **Derived Signals**: New reactive signal type that recalculates only when dependencies change
  - `signals.derive()` method for creating derived signals
  - `ref.derive()` method available in animations
  - Automatic dependency tracking and cleanup
  - More efficient than computed signals for stable relationships
- **Computed Signals**: Enhanced signal type that recalculates on every tick
  - `signals.compute()` method for creating computed signals
  - Debouncing support with `debounceTime` parameter
  - Access to old value in compute function for accumulation patterns
  - Automatic tick-based recalculation
- **Signal System Enhancements**:
  - `DerivedSignalData` class for dependency-based computations
  - `ComputedSignalData` class for time-based computations
  - Improved dependency tracking and cleanup
  - Better performance characteristics for different use cases
- **Animation Features**:
  - Loop choreographer for repeating animations
  - Staggered performer for sequential animations with delays
  - Enhanced Matrix4 signal support with transformation utilities
- **Examples and Documentation**:
  - Derived signal example showing opacity inversion
  - Staggered animation examples
  - Loop animation examples
  - Comprehensive signal documentation

### Changed
- **Faster late starts**: A `Presentor` opened without a `playthrough`, on signals that hold nothing yet, shares `Playthrough.shared` of its slides and knobs, so opening the same list of slides again at any position, and the thumbnails and previews next to it, play the deck through only once. Signals that already hold a world still get a play of their own
  - `Playthrough.forgetSharedInReload()` forgets every shared play once per hot reload; `Presentation` and `SlideAtStage` call it from `reassemble`
- Reading and writing signals no longer allocates per write: a signal without dependents keeps no empty set, and nothing is notified without listeners
- `SlideTheme.of` makes the fallback tokens of a theme without its own once per theme

### Fixed
- **Code line numbers keep their room**: `SignaledCode` sizes its line numbers for the last line a typing or a morph reaches, so the code no longer shifts right when the typing reaches line 10 (`CodeText.reserve`, `CodeText.lastLineNumber`)
