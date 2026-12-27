# presentor_test

Test helpers for [Presentor](https://github.com/gabber235/presentor) decks: golden screenshots of every stage, takes of a slide at a moment, lint for covered, cut off or unreadable parts, probes of named signals, and the Flutter side of `presentor deck`.

```dart
import "package:presentor_test/presentor_test.dart";
import "package:presentor/presentor.dart";

void main() {
  final deck = Deck(
    title: "Weather",
    slides: [BigTextSlide(id: "rain", text: "Rain tomorrow?")],
  );
  deck.testGoldens(directory: "goldens/weather", stages: true);
}
```

See [checks](https://github.com/gabber235/presentor/blob/main/doc/checks.md).
