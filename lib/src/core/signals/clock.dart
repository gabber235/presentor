import "package:presentor/presentor.dart";

/// Seconds that run by themselves: every tick of its [Signals] adds the time
/// that passed times [speed].
///
/// Whether a clock runs is state, like its time: both are in the signals, so
/// a clock keeps running from one slide into the next, a jump lands on the
/// time the play of the deck reached, and going back puts it back. A
/// presentation stays awake while a clock runs.
///
/// It is a number like any other. Read it, set it, or sweep it to a time:
///
/// ```dart
/// final stopwatch = ClockSignal(debugLabel: "stopwatch");
///
/// ref.set(stopwatch.speed, 1.0);                    // run in real time
/// yield* ref(stopwatch.speed(0, 600.ms));           // slow down to a stop
/// yield* ref(stopwatch(0, 400.ms));                 // sweep back to zero
/// ```
class ClockSignal extends Signal<double> {
  /// A clock that shows [start] seconds and runs at [speed] seconds per
  /// second, by default standing still.
  factory ClockSignal({
    double start = 0,
    double speed = 0,
    String? debugLabel,
  }) {
    late final ClockSignal clock;
    return clock = ClockSignal._(
      () => ConstantSignalData<double>(start, debugLabel: debugLabel),
      ClockSpeedSignal._(
        () => ConstantSignalData<double>(
          speed,
          debugLabel: childDebugLabel(debugLabel, "speed"),
        ),
        () => clock,
        debugLabel: childDebugLabel(debugLabel, "speed"),
      ),
      debugLabel: debugLabel,
    );
  }

  const ClockSignal._(super.dataFactory, this.speed, {super.debugLabel})
    : super.internal();

  /// How many seconds the clock adds per second: 0 stands still, 1 is real
  /// time, a negative speed runs back.
  final ClockSpeedSignal speed;
}

/// The speed of a [ClockSignal]. Giving it a value makes its clock known to
/// the [Signals], so a clock runs before anything has read its time.
class ClockSpeedSignal extends Signal<double> {
  const ClockSpeedSignal._(super.dataFactory, this._clock, {super.debugLabel})
    : super.internal();

  final ClockSignal Function() _clock;

  /// The clock this is the speed of.
  ClockSignal get clock => _clock();
}
