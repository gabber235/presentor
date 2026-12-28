# Compare two values

Suppose a walk took 12 minutes before a shortcut and 8 minutes after it. Use the original walk as the baseline. Both bars start at zero. Each unit of length means one minute on both bars.

## Add notes and a time to a template

Extend the template and call `ref.say` and `ref.plan` before `yield* super.script(ref)`. This keeps the built in animation. The same pattern works for other templates such as `BigTextSlide`.

Run `presentor add walks` and replace `talks/walks/lib/walks.dart` with this file. The bars grow from zero and label themselves. Keep the space before the unit.

```dart
import "package:presentor/presentor.dart";

final walksDeck = Deck(title: "Walking time", slides: [Walks()]);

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

Check the speech and the 20 second plan with `presentor deck script walks`. Run `presentor deck check walks --theme both`. Check the scale and the printed numbers. Close values such as `0.125` and `0.126` keep their third decimal. A repeating fraction can round to `0.333`. Below `0.0001` in magnitude or from `1e15`, labels use powers of ten such as `3e-7`.

## Show a trend

Give `ChartSlide.lines` one entry per label in each series. Write `null` for a missing reading. Zero is a measurement.

```dart
import "package:presentor/presentor.dart";

final times = ChartSlide.lines(
  id: "routes",
  title: "Walking time",
  labels: ["Mon", "Tue", "Wed", "Thu", "Fri"],
  series: {"Park": [12, 10, null, 9, 8], "Canal": [9, 9, 9, 8, 8]},
  unit: " min",
);
```

The park line breaks on Wednesday. An isolated value appears as a dot. The scale uses only recorded values. A series without readings disappears with its name.

The series names stay beside the plot even when lines meet. Each bottom label gets up to two lines in a third of the width, then an ellipsis. Shorten labels if the missing words matter. An empty set of bars or lines leaves the plot blank. Add a message of your own if the audience needs to know why.

## Paint your own labels

`ChartSlide.bars` takes one value per label. For grouped bars, draw the groups yourself. Use `painter.paintWords(canvas, offset)` so lint can check the letters. A plain `TextPainter.paint` leaves them unchecked.

For a custom plot, take the text style from `context.slide`. A bare `TextStyle` may fall back to the test font and draw white blocks in a headless picture. This slide draws the original first, then grows the second bar on the next click.

```dart
import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";

final walksDeck = Deck(
  title: "Walking time",
  designSize: const Size(1920, 1080),
  slides: [Walks()],
);

class Walks extends Slide {
  final progress = Signal.constant(0.0);

  @override
  String get id => "walks";

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("before", (ref) sync* {
      ref.say("The original walk took twelve minutes.");
    });
    yield ref.stage("after", (ref) sync* {
      ref.say("The shortcut saves four minutes.");
      yield progress(1.0, 800.ms);
    });
  }

  @override
  Widget build(BuildContext context) => Center(
    child: ConsumerBuilder(
      builder: (context, ref) => CustomPaint(
        size: const Size(1200, 420),
        painter: WalkPlot(context.slide, ref.watch(progress)),
      ),
    ),
  );
}

class WalkPlot extends CustomPainter {
  WalkPlot(this.theme, this.progress);

  final SlideTheme theme;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()..color = theme.ink;
    canvas.drawRect(const Rect.fromLTWH(300, 30, 4, 360), ink);

    void label(String text, double x, double y) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: theme.title.copyWith(fontSize: 46)),
        textDirection: TextDirection.ltr,
      )..layout();
      painter.paintWords(canvas, Offset(x, y - painter.height / 2));
      painter.dispose();
    }

    void bar(String name, int minutes, double y, double fraction) {
      final width = (size.width - 520) * minutes / 12 * fraction;
      label(name, 0, y);
      canvas.drawRect(
        Rect.fromLTWH(304, y - 45, width, 90),
        Paint()..color = theme.accent,
      );
      if (fraction == 1) label("$minutes min", 330 + width, y);
    }

    bar("Before", 12, 120, 1);
    if (progress > 0) bar("After", 8, 300, progress);
  }

  @override
  bool shouldRepaint(WalkPlot old) =>
      progress != old.progress || theme != old.theme;
}
```

Replace the same file with this version. Run `presentor deck check walks --theme both` and `presentor deck shoot walks --stage 2 --every 200ms`. Read both labels in the pictures. Check the left edges, the ratio of the finished lengths and the moment the second value appears.
