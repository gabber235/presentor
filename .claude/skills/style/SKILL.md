---
name: style
description: Use when the presenter wants to change how a talks folder or one talk looks (colours, background, light or dark, theme), when composing a talk's own look from Presentor's style ingredients, and when judging whether a slide follows the house style.
---

# Styling talks

A talk's look has two layers: the folder's style (colours and background, picked in a few keys) and the deck's own design inside that style. Change the first in the pubspecs, the second in Dart. Build and check slides with the `presentor` skill.

## Folder and talk style

The root `pubspec.yaml` of a talks folder sets the look of every talk:

```yaml
presentor:
  style:
    colors: ocean
    background: sky
```

| Key | Values |
| --- | --- |
| `colors` | `sky` (blue, sun, mint, grape, tangerine; the default), `ocean` (teal, coral, sky blue, sand, indigo), `ember`, `graphite` |
| `background` | `sky` (a soft gradient from a tint of the first colour to the paper) or `paper` (plain) |

A talk overrides key by key under the same section in its own `pubspec.yaml`, next to `presentor: deck:`; keys it leaves out come from the folder. A talk's `colors` replaces the folder's whole, preset or own.

### Colours of their own

For brand colours, or any look the presets do not give, `colors` is a map: a preset to start from and the colours that differ.

```yaml
presentor:
  style:
    colors:
      from: graphite        # the preset to start from; sky when left out
      shapes: ["#0B5FFF", "#FFB020", "#12B886", "#7C4DFF", "#FF6B3D"]
      ink: "#101828"
      dark:                 # optional: dark slides
        paper: "#0B1020"
    background: sky
```

| Key | What it colours |
| --- | --- |
| `shapes` | two to five decoration colours: tiles, marks, bullets. The first fills the title slide behind white text |
| `paper` | the slide background |
| `raised` | cards |
| `ink` | text and lines |
| `muted` | secondary text; shaded from `ink` when left out |
| `dark` | a map of the same keys for dark slides |

Every colour is `"#RRGGBB"` in quotes; YAML reads an unquoted `#` as a comment. How the rest follows:

- Keys left out keep the colours of the `from` preset, in light and in dark. Choose `from` by its dark slides, since those keep its paper and ink: `graphite` is neutral, `ocean` blue green, `ember` warm, `sky` navy.
- Dark slides take the light `shapes` (the first as it is, the others a little lighter) unless `dark: shapes:` gives their own.
- The accents, the colours of text and icons, are made from the first four shapes, each shaded toward the ink until it reads on the paper and the cards.

**Taking colours from a brand.** Use hex values the presenter gives first. From a logo file, read the colours of its vector (SVG fills) or the largest flat areas of the image; from a website, its logo and its CSS colours (`--primary`, button and link colours). Put the strongest, deepest brand colour first, since white text sits on it. Leave near white and near black colours out of `shapes`; they belong in `paper` and `ink`, if anywhere.

**Contrast.** Text must reach WCAG AA (4.5 to 1) on the paper and the cards. `presentor generate` and `presentor doctor` warn when the ink or muted text fails on its paper or cards, or when white text fails on the first shape. Fix each warning with a deeper or lighter shade; never leave one. In Dart, `context.slide.textOn(fill)` and `readable(color, on: fill)` keep text readable on a colour.

Show the result after each change: the launcher's **Style** shows the folder's own look first as **Your own**, picked, next to the presets; picking a preset there and saving asks before it replaces the own colours. Or shoot slides with `presentor deck shoot <talk> --slide 1 --theme both`.

**Folder or talk.** Put colours of their own in the folder's pubspec when every talk should have them, in one talk's pubspec when only that talk should. Use a theme in Dart (below) only for what colours cannot say, such as other fonts or text sizes.

After a change, run `presentor generate` (which `run`, `build` and `deck` also do). It writes `lib/style.g.dart` in each talk with `talkColors` (a `SlideColors` preset, or `SlideColors.custom` for colours of their own) and `talkBackground` (a `SlideBackground`, or `null` for paper). Never edit that file; the deck reads it:

```dart
final deck = Deck(
  title: "Oceans",
  colors: talkColors,
  background: talkBackground,
  slides: [...],
);
```

A deck that passes its own `colors:` or `background:` instead no longer follows the folder; keep `talkColors` and `talkBackground` unless the presenter wants that talk fixed.

**Let the presenter choose.** Never pick the look for them. Open the launcher with `presentor run` (add `-d macos`, `-d windows` or `-d linux` when Flutter asks for a device), and tell them to pick the talk and press **Style** under the preview. It shows the talk in every preset (and the folder's own colours, if any), light and dark, on the sky or the paper, and saves the pick into the root pubspec. On the web, or when the launcher was not started by `presentor run`, it shows the YAML to paste instead. Then run `presentor generate` and restart the launcher. When they cannot run it, shoot a slide in each option with `presentor deck shoot <talk> --slide 2 --theme both` and show the pictures.

Light and dark both exist for every preset; the presenter switches with M or the dock button while presenting. Check both whenever colours change.

## A look of the talk's own

Inside the folder's style a talk composes its look from building blocks. Use them before drawing anything of your own.

**Theme tokens.** Read sizes, text roles and colours from `context.slide` (a `SlideTheme`): text roles `display`, `title`, `subtitle`, `heading`, `body`, `small`, `label`, `caption`, `code`, `numbers`; `shape(i)` for the five decoration colours; `ink`; `spacing`; `textOn`, `readable` and `tintOf` for colours that keep WCAG AA contrast. Sizes are canvas units of a 1920 by 1080 slide. Never hard code a colour that a token gives.

**Layout and blocks** from `package:presentor/presentor.dart`: `SlideFrame` (`.centered`, `.titled`), `RunningHeading`, `SlideCard` (the only container), `IconBadge`, `StepBadge`, `Bullet`, `Comparison`, `Tile`, `TileMark`, `TileRow`, `TileWall`, and the templates (`ContentSlide`, `BulletPointSlide`, `SectionSlide`, `BigTextSlide`, `CardGridSlide`, `TwoColumnSlide`, `QuoteSlide`, `ImageSlide`, `CodeSlide`, `ClosingSlide`, `SplashScreenSlide`). The README's "Slide design system" describes each.

**Style ingredients** from `package:presentor/style.dart`, each a separate piece a talk takes or leaves:

| Ingredient | What it draws |
| --- | --- |
| `SkyLook.of(context)` | the colours every ingredient shares, taken from the slide theme (so dark mode follows) |
| `SkyBackground()` | the sky gradient as a widget filling its room |
| `canvas.drawSky(rect, look)` | the same gradient on a canvas |
| `TilePlanet(center: ..., radius: ...)` | a turning planet of tiles; `planet.draw(canvas, look, time: t, visible: rect)` |
| `TileStars.scatter(center: ..., area: ...)` | a drifting, twinkling field of tile stars; `stars.draw(canvas, look, time: t)` |
| `canvas.drawTile(...)`, `drawMosaic(...)`, `drawBeam(...)` | one tile, a disc of tiles, a beam of flowing dashes |

Every ingredient draws a moment as a pure function of the time it is given. Read that time from a `ClockSignal`, so playing, stepping back and golden images show the same picture; never from `DateTime.now()`.

**Theme basics, one talk only.** For more than colours give, pass full themes: `Deck(theme: ..., darkTheme: ...)` with `buildTheme(Brightness.light, colors: talkColors)` and the dark one as a start, changed with `copyWith`, or a modified `SlideTheme` in `ThemeData.extensions`. A custom page background is `SlideBackground(builder)`, with a top level function that builds a widget filling the page. Prefer the folder's style: a talk with its own theme stops following the folder.

## House style

Hold every slide to these rules, and check them yourself before showing a slide.

- **Centred under the heading.** Each step's content sits centred in the room below the heading, never bunched at the top with empty space below.
- **Move, never reserve.** Never leave empty room for something a later step adds. Centre what is on screen now; when the new part arrives, move and shrink the others aside to make room.
- **No captions or subtext.** No explanatory line under a visual. The visual shows it and the presenter says it; if it needs a sentence on screen, redesign the visual. Names and counts are fine.
- **New focus dims the old.** When a new part takes focus, earlier parts and their loops slow down, shrink and fade into the background instead of competing. Stage it in turn; never show everything at once.
- **No pills or chips.** No bordered or outlined pill shaped labels. Show state with an icon, colour, a filled tile in the deck's style, or plain text.
- **Real logos only.** Use the official logo vectors and brand colours of a product or organisation, never a hand drawn imitation. Ask the presenter for the file when it is not in the folder.
- **Motion starts on the click.** A step's first motion starts the moment the presenter presses next, with no lead in wait.
- **Colour on a card, never on colour.** Text stays readable on what is behind it, light and dark.
