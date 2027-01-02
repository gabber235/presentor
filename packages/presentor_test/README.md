# presentor_test

Test helpers for [Presentor](https://github.com/gabber235/presentor) decks: golden screenshots of every stage, takes of a slide at a moment, lint for covered, cut off or unreadable parts, probes of named signals, and the Flutter side of `presentor list`, `check`, `shoot` and `film`.

```dart
import "package:presentor_test/presentor_test.dart";
import "package:my_talk/my_talk.dart";

void main() {
  myTalkDeck.testGoldens(directory: "goldens/my_talk", stages: true);
}
```

See "Testing and inspecting talks" in the [Presentor guide](https://github.com/gabber235/presentor/blob/main/doc/guide.md).
