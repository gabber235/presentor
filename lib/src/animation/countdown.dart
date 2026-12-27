import "package:presentor/presentor.dart";
import "package:presentor/src/animation/animator.dart";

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
  /// at once; start it in a stage block to keep the slide up. The
  /// remaining time is rounded up to whole seconds and stops at zero.
  ///
  /// Skipping or replaying stages never runs it down, and going back a stage
  /// keeps it running from when it first started. Entering the slide again
  /// from the slide before it starts a new countdown. While the presenter
  /// reviews an earlier stage ([Presentor.parked]) it stands still, and goes
  /// on from there on return.
  ///
  /// ```dart
  /// yield ref.stage("exercise", (ref) => ref.countdown(10.minutes));
  /// ```
  Iterable<Script> countdown(
    Duration duration, {
    Signal<Duration?>? signal,
  }) sync* {
    yield CountdownScript(signal ?? presentationCountdown, duration);
  }
}

/// Starts a countdown of [duration] in [signal].
class CountdownScript extends ContextScript {
  /// Creates the frame that starts counting [duration] down in [signal].
  const CountdownScript(this.signal, this.length);

  /// The signal that holds the remaining time.
  final Signal<Duration?> signal;

  /// The time to count down from.
  final Duration length;

  @override
  Script resolve(AnimationRef ref) {
    final presentor = ref.presentor;
    final startedAt = ref.animator.remember(() => presentor.visitTime);

    ref.signals.setSignalData(
      signal,
      ComputedSignalData<Duration?>(
        (_, _) => _remaining(presentor.visitTime - startedAt),
        length,
        debugLabel: signal.debugLabel,
      ),
    );
    return nextFrame;
  }

  Duration _remaining(Duration passed) {
    final left = length - passed;
    if (left <= Duration.zero) return Duration.zero;
    final seconds = (left.inMicroseconds / Duration.microsecondsPerSecond)
        .ceil();
    return Duration(seconds: seconds);
  }
}
