# Write the steps

To try one slide, keep the generated deck and put `const Relay()` in its `slides` list. Add the imports once.

```dart
import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";

final baton = Matrix4Signal(debugLabel: "baton");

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

Put `Walks()` in the slide list. To add spoken notes and a planned time to a template, subclass it. Call `say` and `plan` before the template's script.

```dart
import "package:presentor/presentor.dart";

class Walks extends ChartSlide {
  Walks() : super.bars(
    id: "walks",
    title: "Walking time",
    values: {"Before": 12, "After": 8},
    unit: " min",
    highlight: "After",
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    ref.say("The shortcut saves four minutes.");
    ref.plan(20.seconds);
    yield* super.script(ref);
  }
}
```

Keep the leading space in the unit. Start both bars at zero. Check the labels and use `presentor deck script relay` to check the notes and time. For a second click or custom labels see `doc/charts.md` in the installed package.
