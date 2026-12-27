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

## Supply missing letters

For a `font` finding, choose a licensed font that covers the letters. Put the file and licence in the talk's `fonts/`. In its `pubspec.yaml` register the family under `flutter` and run `flutter pub get`.

```yaml
flutter:
  fonts:
    - family: LakeJP
      fonts:
        - asset: fonts/NotoSansJP.ttf
```

On the affected text use `context.slide.body.copyWith(fontFamilyFallback: const ["packages/relay/LakeJP"])`. Replace `relay` with the talk package and `LakeJP` with the registered family.

In the talk's `test/flutter_test_config.dart` use `await loadAppFonts(package: "relay");` so tests see the same font names as the launcher. Run the tests and check the pictures again.

## Change the theme

For a custom `ThemeData`, run `flutter pub add material_ui` in the talk and import `package:material_ui/material_ui.dart`. Start with `buildTheme(Brightness.light, colors: talkColors)` and its dark counterpart. Give both to `Deck` as `theme` and `darkTheme` after your changes. Explicit themes take precedence over generated colours.
