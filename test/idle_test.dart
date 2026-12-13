import "package:flutter/gestures.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

final _progress = Signal.constant(0.0, debugLabel: "progress");
final _countdown = Signal<Duration?>.constant(null, debugLabel: "countdown");

/// Moves progress to 1 over a second, waits, then to 2 over a second.
class _TwoStageSlide extends Slide {
  const _TwoStageSlide();

  @override
  String get id => "_TwoStageSlide";

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {
      yield* ref(_progress(1, 1.seconds, curve: Curves.linear));
    });
    yield* ref.stage("two", (ref) sync* {
      yield* ref(_progress(2, 1.seconds, curve: Curves.linear));
    });
  }

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) =>
        Text("at ${ref.watch(_progress).toStringAsFixed(2)}"),
  );
}

/// Starts a countdown in [_countdown] and waits.
class _CountdownSlide extends Slide {
  const _CountdownSlide({required this.shown});

  @override
  String get id => "_CountdownSlide";

  final bool shown;

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {
      yield* ref.countdown(1.minutes, signal: _countdown);
    });
  }

  @override
  Widget build(BuildContext context) =>
      shown ? SignaledClock(_countdown) : const SizedBox();
}

extension on WidgetTester {
  Presentor get presentor =>
      widget<PresentationData>(find.byType(PresentationData)).presentor;

  Future<void> pumpDeck(List<Slide> slides) async {
    await pumpWidget(
      MaterialApp(
        home: Presentation(slides: slides, positionMemory: PositionMemory.none),
      ),
    );
    await pump();
  }

  /// Lets [time] pass in frames of 16 ms and counts the frames something
  /// asked for, such as a running ticker.
  Future<int> framesScheduledDuring(Duration time) async {
    var scheduled = 0;
    for (var passed = Duration.zero; passed < time; passed += 16.ms) {
      if (binding.hasScheduledFrame) scheduled++;
      await pump(16.ms);
    }
    return scheduled;
  }

  /// Plays until the presentation rests.
  Future<void> settle() async {
    await pump(2.seconds);
    await pump();
  }
}

void main() {
  testWidgets("asks for no frames once the slide waits for the presenter", (
    tester,
  ) async {
    await tester.pumpDeck(const [_TwoStageSlide()]);

    expect(
      await tester.framesScheduledDuring(500.ms),
      greaterThan(0),
      reason: "The first stage should play frame by frame",
    );
    await tester.settle();

    expect(tester.presentor.awake.value, isFalse);
    expect(
      await tester.framesScheduledDuring(10.seconds),
      0,
      reason: "A presentation waiting for input should not draw frames",
    );
  });

  testWidgets("next wakes it and plays the stage from its start", (
    tester,
  ) async {
    await tester.pumpDeck(const [_TwoStageSlide()]);
    await tester.settle();
    await tester.pump(10.seconds);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    expect(tester.presentor.awake.value, isTrue);
    await tester.pump(16.ms);
    await tester.pump(500.ms);
    await tester.pump();

    expect(
      find.text("at 1.50"),
      findsOneWidget,
      reason: "The time spent resting should not be played",
    );
    await tester.settle();
    expect(find.text("at 2.00"), findsOneWidget);
    expect(tester.presentor.awake.value, isFalse);
  });

  testWidgets("keeps real time while it rests", (tester) async {
    await tester.pumpDeck(const [_TwoStageSlide()]);
    await tester.settle();

    await tester.pump(10.seconds);
    tester.presentor.wake();
    await tester.pump(16.ms);

    expect(
      tester.presentor.elapsed.inSeconds,
      12,
      reason: "elapsed should count the time spent resting",
    );
  });

  testWidgets("writing a signal from outside the animation wakes it", (
    tester,
  ) async {
    await tester.pumpDeck(const [_TwoStageSlide()]);
    await tester.settle();

    tester.presentor.signals.set(_progress, 0.25);
    expect(tester.presentor.awake.value, isTrue);
    await tester.pump();

    expect(find.text("at 0.25"), findsOneWidget);
    expect(
      tester.presentor.awake.value,
      isFalse,
      reason: "Nothing plays after the write, so it should rest again",
    );
  });

  testWidgets("a watched countdown keeps it awake", (tester) async {
    await tester.pumpDeck(const [_CountdownSlide(shown: true)]);
    await tester.settle();
    expect(tester.presentor.awake.value, isTrue);

    await tester.pump(5.seconds);
    await tester.pump();
    expect(find.text("0:53"), findsOneWidget);
  });

  testWidgets("a countdown nobody watches lets it rest", (tester) async {
    await tester.pumpDeck(const [_CountdownSlide(shown: false)]);
    await tester.settle();

    expect(tester.presentor.awake.value, isFalse);
  });

  testWidgets("the timer overlay counts while the slides rest", (tester) async {
    await tester.pumpDeck(const [_TwoStageSlide()]);
    await tester.settle();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyT);
    await tester.pump();
    expect(
      find.text("0:00"),
      findsOneWidget,
      reason: "The clock waits until the talk moves on",
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    for (var second = 0; second < 3; second++) {
      await tester.pump(1.seconds);
    }
    expect(find.text("0:03"), findsOneWidget);

    await tester.settle();
    expect(
      tester.presentor.awake.value,
      isFalse,
      reason: "The clock counts by the wall clock, so the slides may rest",
    );
  });

  testWidgets("the laser pointer draws while the presentation rests", (
    tester,
  ) async {
    await tester.pumpDeck(const [_TwoStageSlide()]);
    await tester.settle();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await tester.pump();

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(gesture.removePointer);
    await gesture.addPointer(location: const Offset(100, 100));
    await gesture.moveTo(const Offset(200, 200));

    expect(
      tester.binding.hasScheduledFrame,
      isTrue,
      reason: "Moving the laser should draw frames on its own",
    );
    expect(tester.presentor.awake.value, isFalse);
  });
}
