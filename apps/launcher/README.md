# Launcher

One app that runs the example decks of this repository (`examples/presentor_banner`, `examples/presentor_tour` and `examples/starlink`). It holds the only platform
folders; each talk is a plain package that exports a `Deck`. The app itself is
one call to `runLauncher` from `package:presentor_launcher`, with the list of
talks that `presentor generate` writes to `lib/talks.g.dart`.

```sh
# Pick a talk from a list (Esc returns to the list)
presentor run -d macos

# Start one talk directly
presentor run starlink -d macos

# An app that opens straight into one talk, in build/apps/starlink/macos
presentor build starlink macos
```

## Adding a talk

1. Create a package with `resolution: workspace` and add it to the
   `workspace` list in the root `pubspec.yaml`.
2. Export a `Deck` from its library, for example `lib/my_talk.dart`.
3. Name it in the package's `pubspec.yaml`:

   ```yaml
   presentor:
     deck: myTalkDeck
   ```

`presentor run` and `presentor generate` add it to the launcher.

## Native runner

The platform folders are what `flutter create` makes, with the app's name and
these changes for the presenter view, which opens in a window of its own
through Flutter's windowing API. Linux needs none, since its plain runner
already runs Dart on the platform thread as that API needs.

| File | Change |
| --- | --- |
| `macos/Runner/AppDelegate.swift` | Starts the engine without a window. |
| `macos/Runner/Base.lproj/MainMenu.xib` | Has no window, so `MainFlutterWindow.swift` goes unused. |
| `windows/runner/main.cpp` | Starts the engine without a window instead of a `FlutterWindow`. |

Each change is marked with a `Presentor:` comment. Without them the app still
runs, in the one window the runner opens: there is no presenter window and no
fullscreen from the app. `runPresentor` decides at start which of the two it
has. The macOS entitlements turn the app sandbox off, so debug builds can
record rehearsals in the talk folders, and allow downloads for handouts.
