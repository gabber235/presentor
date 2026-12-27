# Choose colours

`colors` takes `sky`, `ocean`, `ember` or `graphite`. `background` takes `paper` or `sky`. To match a brand, start from the nearest preset and override its colours. Quote hex values so YAML keeps the leading #.

```yaml
presentor:
  style:
    colors:
      from: graphite
      shapes: ["#0B5FFF", "#FFB020", "#12B886", "#7C4DFF", "#FF6B3D"]
      ink: "#101828"
      dark:
        paper: "#0B1020"
    background: sky
```

Use two to five `shapes`. Put a deep colour first for white type. `paper` is the page, `raised` a card, `ink` text and lines, `muted` secondary text. The same keys work under `dark`. A talk's colour map replaces the folder's whole palette.

Use the supplied brand values or sample the original vector. Resolve contrast warnings from `presentor generate`. Aim for at least 4.5 to 1 for text. Use `context.slide.textOn(fill)` for text on a coloured surface.

For fonts, start with `buildTheme(Brightness.light, colors: talkColors)` and its dark counterpart. Give both to `Deck` as `theme` and `darkTheme` after your changes. Explicit themes take precedence over generated colours.
