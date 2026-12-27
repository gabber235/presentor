# Write the steps

To try one slide, keep the generated deck and put `const Relay()` in its `slides` list. Add the imports once.

```dart
import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";

final baton = Matrix4Signal();

class Relay extends Slide {
  const Relay();

  @override
  String get id => "relay";

  @override
  Widget build(BuildContext context) => Center(
    child: SignaledTransform(
      signal: baton,
      child: Text("Baton", style: context.slide.title),
    ),
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("start", (ref) sync* {
      ref.say("Watch the baton.");
      ref.plan(3.seconds);
    });
    yield ref.stage("pass", (ref) sync* {
      ref.say("The next runner takes it.");
      ref.plan(4.seconds);
      yield ref.beat("move", 800.ms, (time) => baton.translate(time, x: 200));
    });
  }
}
```

Use unique slide ids and stable names for stages, beats and loops. Avoid `/`, `#` and `@`. Each stage ends at a click. `yield` waits. `yield fork(script)` lets the rest continue. Give any wait for a person a timeout and a useful outcome when nobody answers.

Keep state in signals so seeking can rebuild it. For motion across slides see `doc/actors.md`. For a live decision use `act` from `doc/scripts.md`. For an accessible drawing use `SlideButton`. For keyboard controls and votes with retries see `doc/live_input.md`.

## Compare two values

Use `ChartSlide.bars(id: "walks", title: "Walking time", values: {"Before": 12, "After": 8}, unit: " min", highlight: "After")` in the generated slide list. Preserve the leading space in the unit. Use a shared zero and name the baseline. For a second click or custom labels follow `doc/charts.md` in the installed package. Check both the data and the rendered labels.
