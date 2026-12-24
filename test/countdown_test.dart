import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// Waits one stage, starts a 10 second countdown, plays a one minute
/// animation and then waits two stages.
class _WorkBlockSlide extends Slide {
  _WorkBlockSlide({this.signal});

  @override
  String get id => "_WorkBlockSlide";

  final Signal<Duration?>? signal;

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {});
    yield* ref.stage("two", (ref) sync* {
      yield* ref.countdown(10.seconds, signal: signal);
      yield* ref.waitFor(1.minutes);
    });
    yield* ref.stage("three", (ref) sync* {});
  }

  @override
  Widget build(BuildContext context) => const SizedBox();
}

class _PlainSlide extends Slide {
  @override
  String get id => "_PlainSlide";

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {});
  }

  @override
  Widget build(BuildContext context) => const SizedBox();
}

/// A presentor on the countdown stage of a [_WorkBlockSlide] at time zero.
Presentor _startedCountdown({Signal<Duration?>? signal}) =>
    Presentor(
        signals: Signals(),
        slides: [
          _WorkBlockSlide(signal: signal),
          _PlainSlide(),
        ],
      )
      ..tick(Duration.zero)
      ..nextStage()
      ..tick(Duration.zero);

extension on Presentor {
  Duration? get remaining => signals.read(presentationCountdown);
}

void main() {
  group("Duration.clockLabel", () {
    test("shows minutes and padded seconds", () {
      expect(
        (const Duration(minutes: 9, seconds: 5)).clockLabel,
        equals("9:05"),
        reason: "Times under an hour should read as m:ss",
      );
      expect(
        (const Duration(hours: 1, minutes: 2, seconds: 3)).clockLabel,
        equals("1:02:03"),
        reason: "Times of an hour or more should read as h:mm:ss",
      );
    });
  });

  group("ref.countdown", () {
    test("is empty until a countdown starts", () {
      final presentor = Presentor(
        signals: Signals(),
        slides: [_WorkBlockSlide()],
      )..tick(Duration.zero);

      expect(
        presentor.remaining,
        isNull,
        reason: "Without a countdown the signal should be null",
      );
    });

    test("counts down in real time in whole seconds", () {
      final presentor = _startedCountdown();
      expect(
        presentor.remaining,
        equals(10.seconds),
        reason: "A new countdown should start at its full duration",
      );

      presentor.tick(3500.ms);
      expect(
        presentor.remaining,
        equals(7.seconds),
        reason: "The remaining time should round up to whole seconds",
      );

      presentor.tick(1.minutes);
      expect(
        presentor.remaining,
        equals(Duration.zero),
        reason: "The countdown should stop at zero",
      );
    });

    test("does not run down while stages are skipped", () {
      final presentor = _startedCountdown()
        ..tick(2.seconds)
        ..nextStage()
        ..nextStage();

      expect(
        presentor.position.value,
        equals(const PresentationPosition(0, 2)),
        reason: "Setup: the one minute animation should have been skipped",
      );
      expect(
        presentor.remaining,
        equals(8.seconds),
        reason: "Fast forwarding to the next stage should not use up time",
      );
    });

    test("keeps running when going back a stage", () {
      final presentor = _startedCountdown()
        ..tick(2.seconds)
        ..nextStage()
        ..nextStage()
        ..tick(4.seconds)
        ..previousStage();

      expect(
        presentor.remaining,
        equals(6.seconds),
        reason: "Rewinding should keep the countdown at its real time",
      );

      presentor.tick(5.seconds);
      expect(
        presentor.remaining,
        equals(5.seconds),
        reason: "The countdown should keep running after the rewind",
      );
    });

    test("stands still while a stage before its start is reviewed", () {
      final presentor = _startedCountdown()
        ..tick(3.seconds)
        ..previousStage();

      expect(
        presentor.remaining,
        isNull,
        reason: "Before the countdown started there should be none",
      );

      presentor
        ..tick(4.seconds)
        ..nextStage();
      expect(
        presentor.remaining,
        equals(7.seconds),
        reason:
            "Returning should go on from the time that was left, neither "
            "restarted nor run down by the review",
      );
    });

    test("keeps running on the next slide", () {
      final presentor = _startedCountdown()
        ..nextStage()
        ..nextStage()
        ..nextStage()
        ..tick(1.seconds);

      expect(
        presentor.currentSlideIndex,
        equals(1),
        reason: "Setup: the presentor should be on the next slide",
      );
      expect(
        presentor.remaining,
        equals(9.seconds),
        reason: "A countdown should continue across slides",
      );
    });

    test("can count down in a custom signal", () {
      final signal = Signal<Duration?>.constant(null, debugLabel: "custom");
      final presentor = _startedCountdown(signal: signal)..tick(1.seconds);

      expect(
        presentor.signals.read(signal),
        equals(9.seconds),
        reason: "The countdown should run in the given signal",
      );
      expect(
        presentor.remaining,
        isNull,
        reason: "A custom countdown should leave the shared one alone",
      );
    });

    test("reset removes the countdown", () {
      final presentor = _startedCountdown();
      presentor.animationRef.reset([presentationCountdown]);

      expect(
        presentor.remaining,
        isNull,
        reason: "Resetting should remove the countdown",
      );
    });
  });

  group("TimerOverlay", () {
    testWidgets("T shows and hides the timer", (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Presentation(
            slides: [_WorkBlockSlide()],
            positionMemory: PositionMemory.none,
          ),
        ),
      );
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.keyT);
      await tester.pump();
      expect(
        find.text("0:00"),
        findsOneWidget,
        reason: "Without a countdown the timer should show the elapsed time",
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      await tester.pump(2.seconds);
      expect(
        find.text("0:08"),
        findsOneWidget,
        reason: "The timer should show the running countdown",
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.keyT);
      await tester.pump();
      expect(
        find.byType(TimerOverlay),
        findsNothing,
        reason: "Pressing T again should hide the timer",
      );
    });
  });
}
