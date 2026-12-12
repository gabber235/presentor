import "package:presentor/presentor.dart";

/// The countdown that `ref.countdown` uses by default and the timer overlay
/// shows.
///
/// Holds the remaining time in whole seconds, or `null` when no countdown
/// was started. Use [AnimationRef.reset] to remove it again.
final presentationCountdown = Signal<Duration?>.constant(
  null,
  debugLabel: "presentation_countdown",
);

/// Starts a countdown from an animation script.
extension CountdownExtension on AnimationRef {
  /// Starts counting [duration] down in [signal], which defaults to
  /// [presentationCountdown].
  ///
  /// The countdown runs in real time next to the animation, which continues
  /// at once; follow it with `waitForInput` to keep the slide up. The
  /// remaining time is rounded up to whole seconds and stops at zero.
  ///
  /// Skipping or replaying stages never runs it down, and going back a stage
  /// keeps it running from when it first started. Entering the slide again
  /// from the slide before it starts a new countdown.
  ///
  /// ```dart
  /// yield* ref.countdown(10.minutes);
  /// yield* ref.waitForInput();
  /// ```
  Iterable<Performer> countdown(
    Duration duration, {
    Signal<Duration?>? signal,
  }) sync* {
    yield CountdownFrame(signal ?? presentationCountdown, duration);
  }
}

/// Starts a countdown of [duration] in [signal].
class CountdownFrame extends FramePerformer {
  /// Creates the frame that starts counting [duration] down in [signal].
  const CountdownFrame(this.signal, this.duration);

  /// The signal that holds the remaining time.
  final Signal<Duration?> signal;

  /// The time to count down from.
  final Duration duration;

  @override
  void apply(AnimationRef ref) {
    final presentor = ref.presentor;
    final startedAt = ref.animator.remember(() => presentor.elapsed);

    ref.signals.setSignalData(
      signal,
      ComputedSignalData<Duration?>(
        (_, _) => _remaining(presentor.elapsed - startedAt),
        duration,
        debugLabel: signal.debugLabel,
      ),
    );
  }

  Duration _remaining(Duration passed) {
    final left = duration - passed;
    if (left <= Duration.zero) return Duration.zero;
    final seconds = (left.inMicroseconds / Duration.microsecondsPerSecond)
        .ceil();
    return Duration(seconds: seconds);
  }
}
