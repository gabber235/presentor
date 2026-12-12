import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

void main() {
  group("TweenPerformerFactory", () {
    late AnimatorTime animatorTime;
    late Signal<double> signal;

    setUp(() {
      animatorTime = AnimatorTime();
      signal = Signal.constant(0.0);
    });

    test("should create factory with required parameters", () {
      final factory = TweenPerformerFactory<double>(
        animatorTime: animatorTime,
        signal: signal,
        tween: Tween<double>(begin: 0.0, end: 1.0),
        duration: 1.seconds,
      );

      expect(
        factory.animatorTime,
        equals(animatorTime),
        reason: "Factory should store provided animator time",
      );
      expect(
        factory.signal,
        equals(signal),
        reason: "Factory should store provided signal",
      );
      expect(
        factory.duration,
        equals(1.seconds),
        reason: "Factory should store provided duration",
      );
      expect(
        factory.curve,
        equals(Curves.easeInOutCubic),
        reason: "Factory should use default curve when none specified",
      );
    });

    test("should create factory with custom curve", () {
      final factory = TweenPerformerFactory<double>(
        animatorTime: animatorTime,
        signal: signal,
        tween: Tween<double>(begin: 0.0, end: 1.0),
        duration: 1.seconds,
        curve: Curves.bounceIn,
      );

      expect(
        factory.curve,
        equals(Curves.bounceIn),
        reason: "Factory should store custom curve when provided",
      );
    });

    test("should create iterator", () {
      final factory = TweenPerformerFactory<double>(
        animatorTime: animatorTime,
        signal: signal,
        tween: Tween<double>(begin: 0.0, end: 1.0),
        duration: 1.seconds,
      );

      final iterator = factory.iterator;

      expect(
        iterator,
        isA<TweenPerformer<double>>(),
        reason: "Factory should create TweenPerformer iterator",
      );
    });

    test("should handle different data types", () {
      final intFactory = TweenPerformerFactory<int>(
        animatorTime: animatorTime,
        signal: Signal.constant(0),
        tween: IntTween(begin: 0, end: 100),
        duration: 1.seconds,
      );

      final colorFactory = TweenPerformerFactory<Color?>(
        animatorTime: animatorTime,
        signal: Signal.constant(Colors.red),
        tween: ColorTween(begin: Colors.red, end: Colors.blue),
        duration: 1.seconds,
      );

      expect(
        intFactory.iterator,
        isA<TweenPerformer<int>>(),
        reason: "Int factory should create int TweenPerformer",
      );
      expect(
        colorFactory.iterator,
        isA<TweenPerformer<Color?>>(),
        reason: "Color factory should create color TweenPerformer",
      );
    });
  });

  group("TweenPerformer", () {
    late AnimatorTime animatorTime;
    late Signal<double> signal;
    late TweenPerformer<double> performer;
    final elap = 1.seconds;

    setUp(() {
      animatorTime = AnimatorTime();
      signal = Signal.constant(0.0);
      performer = TweenPerformer<double>(
        animatorTime: animatorTime,
        signal: signal,
        tween: Tween<double>(begin: 0.0, end: 1.0),
        duration: 1000.ms,
      );
    });

    group("Animation Progress", () {
      test("should start animation on first moveNext", () {
        expect(
          performer.moveNext(),
          isTrue,
          reason: "Performer should have first frame available",
        );

        final frame = performer.current;
        expect(
          frame,
          isA<SignalFrame<double>>(),
          reason: "Current frame should be a SignalFrame",
        );
      });

      test("should animate from begin to end value", () {
        animatorTime.elapsed = elap;
        expect(
          performer.moveNext(),
          isTrue,
          reason: "Performer should start animation at begin time",
        );
        var frame = performer.current as SignalFrame<double>;
        expect(
          frame.value,
          equals(0.0),
          reason: "Animation should start at begin value",
        );

        animatorTime.elapsed = elap + 500.ms;
        expect(
          performer.moveNext(),
          isTrue,
          reason: "Performer should continue animation at midpoint",
        );
        frame = performer.current as SignalFrame<double>;
        expect(
          frame.value,
          closeTo(0.5, 0.1),
          reason: "Animation should be at approximately halfway value",
        );

        animatorTime.elapsed = elap + 1000.ms;
        expect(
          performer.moveNext(),
          isTrue,
          reason: "Performer should reach end of animation",
        );
        frame = performer.current as SignalFrame<double>;
        expect(
          frame.value,
          equals(1.0),
          reason: "Animation should end at target value",
        );

        expect(
          performer.moveNext(),
          isFalse,
          reason: "Performer should finish after reaching end",
        );
      });

      test("should apply curve transformation", () {
        final curvedPerformer = TweenPerformer<double>(
          animatorTime: animatorTime,
          signal: signal,
          tween: Tween<double>(begin: 0.0, end: 1.0),
          duration: 1000.ms,
          curve: Curves.linear,
        );

        animatorTime.elapsed = elap;
        expect(
          curvedPerformer.moveNext(),
          isTrue,
          reason: "Linear curve performer should start animation",
        );
        var frame = curvedPerformer.current as SignalFrame<double>;
        expect(
          frame.value,
          equals(0.0),
          reason: "Linear curve should start at begin value",
        );

        animatorTime.elapsed = elap + 500.ms;
        expect(
          curvedPerformer.moveNext(),
          isTrue,
          reason: "Linear curve performer should continue at midpoint",
        );
        frame = curvedPerformer.current as SignalFrame<double>;
        expect(
          frame.value,
          equals(0.5),
          reason: "Linear curve should be exactly at midpoint value",
        );

        animatorTime.elapsed = elap + 1000.ms;
        expect(
          curvedPerformer.moveNext(),
          isTrue,
          reason: "Linear curve performer should reach end",
        );
        frame = curvedPerformer.current as SignalFrame<double>;
        expect(
          frame.value,
          equals(1.0),
          reason: "Linear curve should end at target value",
        );
      });

      test("should handle zero duration", () {
        final instantPerformer = TweenPerformer<double>(
          animatorTime: animatorTime,
          signal: signal,
          tween: Tween<double>(begin: 0.0, end: 1.0),
          duration: Duration.zero,
        );

        animatorTime.elapsed = Duration.zero;
        expect(
          instantPerformer.moveNext(),
          isTrue,
          reason: "Zero duration animation should still emit one frame",
        );
        expect(
          (instantPerformer.current as SignalFrame<double>).value,
          equals(1.0),
          reason:
              "Zero duration animation should jump straight to the end value",
        );
        expect(
          instantPerformer.moveNext(),
          isFalse,
          reason: "Zero duration animation should finish after its only frame",
        );
      });

      test("should clamp progress to 0.0-1.0 range", () {
        animatorTime.elapsed = elap;
        expect(
          performer.moveNext(),
          isTrue,
          reason: "Performer should start animation at normal time",
        );
        var frame = performer.current as SignalFrame<double>;
        expect(
          frame.value,
          equals(0.0),
          reason: "Animation should start at begin value",
        );

        animatorTime.elapsed = elap - 100.ms;
        expect(
          performer.moveNext(),
          isTrue,
          reason: "Performer should handle time before start",
        );
        frame = performer.current as SignalFrame<double>;
        expect(
          frame.value,
          equals(0.0),
          reason:
              "Animation should clamp to begin value when time is before start",
        );

        animatorTime.elapsed = elap + 2000.ms;
        expect(
          performer.moveNext(),
          isTrue,
          reason: "Performer should handle time after end",
        );
        frame = performer.current as SignalFrame<double>;
        expect(
          frame.value,
          equals(1.0),
          reason:
              "Animation should clamp to end value when time exceeds duration",
        );
      });

      test("should provide final frame when duration is exceeded", () {
        animatorTime.elapsed = elap;
        expect(
          performer.moveNext(),
          isTrue,
          reason: "Performer should start animation",
        );

        animatorTime.elapsed = elap + 1001.ms;
        expect(
          performer.moveNext(),
          isTrue,
          reason: "Performer should provide final frame when duration exceeded",
        );
        final frame = performer.current as SignalFrame<double>;
        expect(
          frame.value,
          equals(1.0),
          reason: "Final frame should have end value",
        );

        expect(
          performer.moveNext(),
          isFalse,
          reason: "Performer should finish after providing final frame",
        );
      });
    });

    group("Different Data Types", () {
      test("should handle integer tweens", () {
        final intPerformer = TweenPerformer<int>(
          animatorTime: animatorTime,
          signal: Signal.constant(0),
          tween: IntTween(begin: 10, end: 20),
          duration: 1000.ms,
        );

        animatorTime.elapsed = elap;
        expect(
          intPerformer.moveNext(),
          isTrue,
          reason: "Int tween performer should start animation",
        );
        var frame = intPerformer.current as SignalFrame<int>;
        expect(
          frame.value,
          equals(10),
          reason: "Int tween should start at begin value",
        );

        animatorTime.elapsed = elap + 500.ms;
        expect(
          intPerformer.moveNext(),
          isTrue,
          reason: "Int tween performer should continue at midpoint",
        );
        frame = intPerformer.current as SignalFrame<int>;
        expect(
          frame.value,
          closeTo(15, 1),
          reason: "Int tween should be approximately at midpoint value",
        );

        animatorTime.elapsed = elap + 1000.ms;
        expect(
          intPerformer.moveNext(),
          isTrue,
          reason: "Int tween performer should reach end",
        );
        frame = intPerformer.current as SignalFrame<int>;
        expect(
          frame.value,
          equals(20),
          reason: "Int tween should end at target value",
        );
      });

      test("should handle color tweens", () {
        final colorPerformer = TweenPerformer<Color?>(
          animatorTime: animatorTime,
          signal: Signal.constant(Colors.red),
          tween: ColorTween(begin: Colors.red, end: Colors.blue),
          duration: 1000.ms,
        );

        animatorTime.elapsed = elap;
        expect(
          colorPerformer.moveNext(),
          isTrue,
          reason: "Color tween performer should start animation",
        );
        var frame = colorPerformer.current as SignalFrame<Color?>;
        expect(
          frame.value,
          equals(Colors.red),
          reason: "Color tween should start at begin color",
        );

        animatorTime.elapsed = elap + 1000.ms;
        expect(
          colorPerformer.moveNext(),
          isTrue,
          reason: "Color tween performer should reach end",
        );
        frame = colorPerformer.current as SignalFrame<Color?>;
        expect(
          frame.value,
          equals(Colors.blue),
          reason: "Color tween should end at target color",
        );
      });

      test("should handle offset tweens", () {
        final offsetPerformer = TweenPerformer<Offset>(
          animatorTime: animatorTime,
          signal: Signal.constant(Offset.zero),
          tween: Tween<Offset>(begin: Offset.zero, end: const Offset(100, 50)),
          duration: 1000.ms,
        );

        animatorTime.elapsed = elap;
        expect(
          offsetPerformer.moveNext(),
          isTrue,
          reason: "Offset tween performer should start animation",
        );
        var frame = offsetPerformer.current as SignalFrame<Offset>;
        expect(
          frame.value,
          equals(Offset.zero),
          reason: "Offset tween should start at zero offset",
        );

        animatorTime.elapsed = elap + 500.ms;
        expect(
          offsetPerformer.moveNext(),
          isTrue,
          reason: "Offset tween performer should continue at midpoint",
        );
        frame = offsetPerformer.current as SignalFrame<Offset>;
        expect(
          frame.value.dx,
          closeTo(50, 5),
          reason: "Offset x value should be approximately at midpoint",
        );
        expect(
          frame.value.dy,
          closeTo(25, 5),
          reason: "Offset y value should be approximately at midpoint",
        );

        animatorTime.elapsed = elap + 1000.ms;
        expect(
          offsetPerformer.moveNext(),
          isTrue,
          reason: "Offset tween performer should reach end",
        );
        frame = offsetPerformer.current as SignalFrame<Offset>;
        expect(
          frame.value,
          equals(Offset(100, 50)),
          reason: "Offset tween should end at target offset",
        );
      });
    });

    group("Curve Behavior", () {
      test("should apply ease-in curve correctly", () {
        final easeInPerformer = TweenPerformer<double>(
          animatorTime: animatorTime,
          signal: signal,
          tween: Tween<double>(begin: 0.0, end: 1.0),
          duration: 1000.ms,
          curve: Curves.easeIn,
        );

        animatorTime.elapsed = elap;
        expect(
          easeInPerformer.moveNext(),
          isTrue,
          reason: "Ease-in performer should start animation",
        );

        animatorTime.elapsed = elap + 250.ms;
        expect(
          easeInPerformer.moveNext(),
          isTrue,
          reason: "Ease-in performer should continue at quarter point",
        );
        var frame = easeInPerformer.current as SignalFrame<double>;
        expect(
          frame.value,
          lessThan(0.25),
          reason: "Ease-in curve should be slower at beginning",
        );

        animatorTime.elapsed = elap + 750.ms;
        expect(
          easeInPerformer.moveNext(),
          isTrue,
          reason: "Ease-in performer should continue at three-quarter point",
        );
        frame = easeInPerformer.current as SignalFrame<double>;
        expect(
          frame.value,
          greaterThan(0.4),
          reason: "Ease-in curve should accelerate towards end",
        );
      });

      test("should apply bounce curve correctly", () {
        final bouncePerformer = TweenPerformer<double>(
          animatorTime: animatorTime,
          signal: signal,
          tween: Tween<double>(begin: 0.0, end: 1.0),
          duration: 1000.ms,
          curve: Curves.bounceOut,
        );

        animatorTime.elapsed = 900.ms;
        expect(
          bouncePerformer.moveNext(),
          isTrue,
          reason: "Bounce performer should continue near end",
        );
        final frame = bouncePerformer.current as SignalFrame<double>;
        expect(
          frame.value,
          isNotNull,
          reason: "Bounce curve should produce valid values",
        );
      });

      test("should handle custom curves", () {
        final customCurve = Cubic(0.25, 0.1, 0.25, 1.0);
        final customPerformer = TweenPerformer<double>(
          animatorTime: animatorTime,
          signal: signal,
          tween: Tween<double>(begin: 0.0, end: 1.0),
          duration: 1000.ms,
          curve: customCurve,
        );

        animatorTime.elapsed = elap;
        expect(
          customPerformer.moveNext(),
          isTrue,
          reason: "Custom curve performer should start animation",
        );
        var frame = customPerformer.current as SignalFrame<double>;
        expect(
          frame.value,
          isA<double>(),
          reason: "Custom curve should produce valid double values",
        );

        animatorTime.elapsed = elap + 500.ms;
        expect(
          customPerformer.moveNext(),
          isTrue,
          reason: "Custom curve performer should continue at midpoint",
        );
        frame = customPerformer.current as SignalFrame<double>;
        expect(
          frame.value,
          closeTo(0.8, 0.1),
          reason:
              "Custom curve should transform value according to curve function",
        );
      });
    });

    group("Edge Cases", () {
      test("should handle negative tween values", () {
        final negativePerformer = TweenPerformer<double>(
          animatorTime: animatorTime,
          signal: signal,
          tween: Tween<double>(begin: -10.0, end: -5.0),
          duration: 1000.ms,
        );

        animatorTime.elapsed = elap;
        expect(
          negativePerformer.moveNext(),
          isTrue,
          reason: "Negative tween performer should start animation",
        );
        var frame = negativePerformer.current as SignalFrame<double>;
        expect(
          frame.value,
          equals(-10.0),
          reason: "Negative tween should start at negative begin value",
        );

        animatorTime.elapsed = elap + 500.ms;
        expect(
          negativePerformer.moveNext(),
          isTrue,
          reason: "Negative tween performer should continue at midpoint",
        );
        frame = negativePerformer.current as SignalFrame<double>;
        expect(
          frame.value,
          closeTo(-7.5, 0.5),
          reason: "Negative tween should interpolate between negative values",
        );

        animatorTime.elapsed = elap + 1000.ms;
        expect(
          negativePerformer.moveNext(),
          isTrue,
          reason: "Negative tween performer should reach end",
        );
        frame = negativePerformer.current as SignalFrame<double>;
        expect(
          frame.value,
          equals(-5.0),
          reason: "Negative tween should end at negative target value",
        );
      });

      test("should handle reverse tweens", () {
        final reversePerformer = TweenPerformer<double>(
          animatorTime: animatorTime,
          signal: signal,
          tween: Tween<double>(begin: 1.0, end: 0.0),
          duration: 1000.ms,
        );

        animatorTime.elapsed = elap;
        expect(
          reversePerformer.moveNext(),
          isTrue,
          reason: "Reverse tween performer should start animation",
        );
        var frame = reversePerformer.current as SignalFrame<double>;
        expect(
          frame.value,
          equals(1.0),
          reason: "Reverse tween should start at higher value",
        );

        animatorTime.elapsed = elap + 500.ms;
        expect(
          reversePerformer.moveNext(),
          isTrue,
          reason: "Reverse tween performer should continue at midpoint",
        );
        frame = reversePerformer.current as SignalFrame<double>;
        expect(
          frame.value,
          closeTo(0.5, 0.1),
          reason: "Reverse tween should interpolate downward",
        );

        animatorTime.elapsed = elap + 1000.ms;
        expect(
          reversePerformer.moveNext(),
          isTrue,
          reason: "Reverse tween performer should reach end",
        );
        frame = reversePerformer.current as SignalFrame<double>;
        expect(
          frame.value,
          equals(0.0),
          reason: "Reverse tween should end at lower value",
        );
      });

      test("should handle very small durations", () {
        final quickPerformer = TweenPerformer<double>(
          animatorTime: animatorTime,
          signal: signal,
          tween: Tween<double>(begin: 0.0, end: 1.0),
          duration: 1.microseconds,
        );

        animatorTime.elapsed = elap;
        expect(
          quickPerformer.moveNext(),
          isTrue,
          reason: "Very small duration performer should start animation",
        );

        animatorTime.elapsed = elap + 2.microseconds;
        expect(
          quickPerformer.moveNext(),
          isTrue,
          reason: "Very small duration performer should handle tiny duration",
        );
        final frame = quickPerformer.current as SignalFrame<double>;
        expect(
          frame.value,
          equals(1.0),
          reason: "Very small duration should complete quickly to end value",
        );

        expect(
          quickPerformer.moveNext(),
          isFalse,
          reason: "Very small duration performer should finish immediately",
        );
      });

      test("should handle very large durations", () {
        final longPerformer = TweenPerformer<double>(
          animatorTime: animatorTime,
          signal: signal,
          tween: Tween<double>(begin: 0.0, end: 1.0),
          duration: 1.days,
        );

        animatorTime.elapsed = elap;
        expect(
          longPerformer.moveNext(),
          isTrue,
          reason: "Very large duration performer should start animation",
        );
        var frame = longPerformer.current as SignalFrame<double>;
        expect(
          frame.value,
          equals(0.0),
          reason: "Very large duration should start at begin value",
        );

        animatorTime.elapsed = elap + 12.hours;
        expect(
          longPerformer.moveNext(),
          isTrue,
          reason: "Very large duration performer should continue at midpoint",
        );
        frame = longPerformer.current as SignalFrame<double>;
        expect(
          frame.value,
          closeTo(0.5, 0.1),
          reason:
              "Very large duration should be at midpoint after half duration",
        );

        animatorTime.elapsed = elap + 1.days;
        expect(
          longPerformer.moveNext(),
          isTrue,
          reason: "Very large duration performer should reach end",
        );
        frame = longPerformer.current as SignalFrame<double>;
        expect(
          frame.value,
          equals(1.0),
          reason: "Very large duration should end at target value",
        );
      });

      test("should handle same begin and end values", () {
        final constantPerformer = TweenPerformer<double>(
          animatorTime: animatorTime,
          signal: signal,
          tween: Tween<double>(begin: 0.5, end: 0.5),
          duration: 1000.ms,
        );

        animatorTime.elapsed = elap;
        expect(
          constantPerformer.moveNext(),
          isTrue,
          reason: "Constant value performer should start animation",
        );
        var frame = constantPerformer.current as SignalFrame<double>;
        expect(
          frame.value,
          equals(0.5),
          reason: "Constant value should remain the same at start",
        );

        animatorTime.elapsed = elap + 500.ms;
        expect(
          constantPerformer.moveNext(),
          isTrue,
          reason: "Constant value performer should continue at midpoint",
        );
        frame = constantPerformer.current as SignalFrame<double>;
        expect(
          frame.value,
          equals(0.5),
          reason: "Constant value should remain the same at midpoint",
        );

        animatorTime.elapsed = elap + 1000.ms;
        expect(
          constantPerformer.moveNext(),
          isTrue,
          reason: "Constant value performer should reach end",
        );
        frame = constantPerformer.current as SignalFrame<double>;
        expect(
          frame.value,
          equals(0.5),
          reason: "Constant value should remain the same at end",
        );
      });
    });

    group("Time Management", () {
      test("should set start time on first moveNext", () {
        animatorTime.elapsed = 100.ms;
        expect(
          performer.moveNext(),
          isTrue,
          reason: "Performer should start at given time",
        );

        animatorTime.elapsed = 600.ms;
        expect(
          performer.moveNext(),
          isTrue,
          reason: "Performer should continue from start time",
        );
        final frame = performer.current as SignalFrame<double>;
        expect(
          frame.value,
          closeTo(0.5, 0.1),
          reason: "Animation should be at midpoint 500ms after start",
        );
      });

      test("should not restart when started at elapsed zero", () {
        animatorTime.elapsed = Duration.zero;
        performer.moveNext();

        animatorTime.elapsed = 500.ms;
        performer.moveNext();
        final frame = performer.current as SignalFrame<double>;
        expect(
          frame.value,
          closeTo(Curves.easeInOutCubic.transform(0.5), 0.001),
          reason:
              "A tween that starts at elapsed zero must keep that start time instead of restarting on the next tick",
        );
      });

      test("should handle time going backwards", () {
        animatorTime.elapsed = elap;
        expect(
          performer.moveNext(),
          isTrue,
          reason: "Performer should start at initial time",
        );

        animatorTime.elapsed = elap + 500.ms;
        expect(
          performer.moveNext(),
          isTrue,
          reason: "Performer should continue forward in time",
        );
        var frame = performer.current as SignalFrame<double>;
        expect(
          frame.value,
          closeTo(0.5, 0.1),
          reason: "Animation should progress to midpoint",
        );

        animatorTime.elapsed = elap + 200.ms;
        expect(
          performer.moveNext(),
          isTrue,
          reason: "Performer should handle time going backwards",
        );
        frame = performer.current as SignalFrame<double>;
        expect(
          frame.value,
          lessThan(0.5),
          reason: "Animation should adjust when time goes backwards",
        );
      });

      test("should handle animator time reset", () {
        animatorTime.elapsed = elap;
        expect(
          performer.moveNext(),
          isTrue,
          reason: "Performer should start at initial time",
        );

        animatorTime.elapsed = elap + 500.ms;
        expect(
          performer.moveNext(),
          isTrue,
          reason: "Performer should progress forward",
        );

        animatorTime.elapsed = elap;
        expect(
          performer.moveNext(),
          isTrue,
          reason: "Performer should handle time reset",
        );
        final frame = performer.current as SignalFrame<double>;
        expect(
          frame.value,
          equals(0.0),
          reason: "Animation should reset to begin value when time resets",
        );
      });
    });

    group("Signal Frame Generation", () {
      test("should generate correct signal frames", () {
        animatorTime.elapsed = 250.ms;
        expect(
          performer.moveNext(),
          isTrue,
          reason: "Performer should generate frames",
        );

        final frame = performer.current as SignalFrame<double>;
        expect(
          frame.signal,
          equals(signal),
          reason: "Generated frame should reference correct signal",
        );
        expect(
          frame.value,
          isA<double>(),
          reason: "Generated frame should contain typed value",
        );
      });

      test("should generate frames with correct signal reference", () {
        final otherSignal = Signal.constant(0.0);
        final otherPerformer = TweenPerformer<double>(
          animatorTime: animatorTime,
          signal: otherSignal,
          tween: Tween<double>(begin: 0.0, end: 1.0),
          duration: 1000.ms,
        );

        animatorTime.elapsed = 500.ms;
        expect(
          performer.moveNext(),
          isTrue,
          reason: "First performer should generate frame",
        );
        expect(
          otherPerformer.moveNext(),
          isTrue,
          reason: "Second performer should generate frame",
        );

        final frame1 = performer.current as SignalFrame<double>;
        final frame2 = otherPerformer.current as SignalFrame<double>;

        expect(
          frame1.signal,
          equals(signal),
          reason: "First frame should reference first signal",
        );
        expect(
          frame2.signal,
          equals(otherSignal),
          reason: "Second frame should reference second signal",
        );
        expect(
          frame1.signal,
          isNot(equals(frame2.signal)),
          reason: "Different performers should reference different signals",
        );
      });
    });
  });

  group("SequencePerformer timing", () {
    late AnimatorTime animatorTime;
    late Signal<double> signal;

    setUp(() {
      animatorTime = AnimatorTime();
      signal = Signal.constant(0.0);
    });

    TweenPerformerFactory<double> tween(double begin, double end) =>
        TweenPerformerFactory<double>(
          animatorTime: animatorTime,
          signal: signal,
          tween: Tween<double>(begin: begin, end: end),
          duration: 500.ms,
          curve: Curves.linear,
        );

    double valueAt(Iterator<Performer> iterator, Duration elapsed) {
      animatorTime.elapsed = elapsed;
      expect(
        iterator.moveNext(),
        isTrue,
        reason: "The sequence should still be running at $elapsed",
      );
      return (iterator.current as SignalFrame<double>).value;
    }

    test("starts the next segment when the previous one ended", () {
      final iterator = SequencePerformerFactory(
        performers: [tween(0, 1), tween(1, 2)],
      ).iterator;

      valueAt(iterator, Duration.zero);
      expect(
        valueAt(iterator, 500.ms),
        closeTo(1.0, 0.001),
        reason: "The first segment should emit its final frame",
      );
      expect(
        valueAt(iterator, 600.ms),
        closeTo(1.2, 0.001),
        reason:
            "The second segment should start at 500ms, not on the tick it was first polled",
      );
    });

    test("reports when the whole sequence finished", () {
      final iterator =
          SequencePerformerFactory(
                performers: [tween(0, 1), tween(1, 2)],
              ).iterator
              as SequencePerformer;

      for (final elapsed in [0, 500, 600, 1000]) {
        valueAt(iterator, elapsed.ms);
      }
      animatorTime.elapsed = 1100.ms;

      expect(
        iterator.moveNext(),
        isFalse,
        reason: "Both segments are done after one second",
      );
      expect(
        iterator.finishedAt,
        equals(1.seconds),
        reason: "The sequence finished exactly when its last segment did",
      );
    });

    test("delays a timed segment from the exact delay end", () {
      final iterator = DelayedPerformerFactory(
        animatorTime: animatorTime,
        delay: 300.ms,
        performer: tween(0, 1),
      ).iterator;

      animatorTime.elapsed = Duration.zero;
      iterator.moveNext();
      animatorTime.elapsed = 400.ms;
      iterator.moveNext();
      final frames = (iterator.current as MultiPerformer).performers;

      expect(
        (frames.single as SignalFrame<double>).value,
        closeTo(0.2, 0.001),
        reason: "The tween should have started at 300ms, when the delay ended",
      );
    });
  });
}
