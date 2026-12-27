# presentor_launcher

The launcher app of a [Presentor](https://github.com/gabber235/presentor) talks folder: a picker with every talk, the presenter stage and view, the style picker and handout export.

A talks folder made by `presentor create` already uses it. Its app is one call:

```dart
import "package:presentor_launcher/presentor_launcher.dart";

import "package:presentor/presentor.dart";

final talks = {
  "weather": Deck(
    title: "Weather",
    slides: [BigTextSlide(id: "rain", text: "Rain tomorrow?")],
  ),
};

Future<void> main() => runLauncher(talks);
```

`LauncherApp(talks: talks)` takes a `Map<String, Deck>` keyed by package id. In a talks folder, import the map from `talks.g.dart`. `presentor generate` writes `talks.g.dart` from the talks of the folder. See the [Presentor guide](https://github.com/gabber235/presentor/blob/main/doc/guide.md).
