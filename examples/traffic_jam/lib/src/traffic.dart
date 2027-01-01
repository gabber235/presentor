import "dart:math" as math;

import "package:presentor/live_input.dart";
import "package:presentor/presentor.dart";

/// An idealised ring with the initial conditions of the 2008 experiment
/// (doi:10.1088/1367-2630/10/3/033001). The response law and the single
/// brake are teaching choices. No trajectories were measured here.
class Traffic {
  /// One driver brakes at two seconds, or everyone holds the initial speed.
  Traffic({required bool brake}) {
    final steady = LiveSimulation<Fleet, Duration>(
      initial: Fleet._(
        List.filled(count, 0),
        List.filled(count, speed),
        Duration.zero,
      ),
      step: 20.ms,
      advance: (fleet, elapsed) => fleet._advance(elapsed),
      apply: (fleet, duration) =>
          Fleet._(fleet._travel, fleet.velocity, duration),
    );
    _run = brake ? steady.record(2.seconds, 1500.ms) : steady;
  }

  /// Cars on the single lane.
  static const count = 22;

  /// Circumference in metres.
  static const lap = 230.0;

  /// Target of 30 kilometres per hour, in metres per second.
  static const speed = 25 / 3;

  /// Initial centre spacing in metres.
  static const spacing = lap / count;

  late final LiveSimulation<Fleet, Duration> _run;

  /// Look up the closest fixed step without moving a cursor or extending
  /// the history beyond the thirty second experiment.
  Fleet at(double seconds) =>
      _run.stateAt(20.ms * (seconds.clamp(0, 30) * 50).round());
}

/// One simultaneous sample. Driver zero is the chosen car, then followers
/// in order. All distances are clockwise.
class Fleet {
  Fleet._(this._travel, this.velocity, this._braking);

  final List<double> _travel;
  final Duration _braking;

  /// Speed in metres per second.
  final List<double> velocity;

  /// Unwrapped position relative to the chosen driver's starting point.
  double position(int driver) => _travel[driver] - driver * Traffic.spacing;

  /// Distance to the centre ahead, including across the lap boundary.
  double gap(int driver) =>
      Traffic.spacing +
      (_travel[(driver - 1) % Traffic.count] - _travel[driver]);

  /// Slowest car among the first [count] drivers.
  int slowest([int count = Traffic.count]) {
    var index = 0;
    for (var i = 1; i < count; i++) {
      if (velocity[i] < velocity[index]) index = i;
    }
    return index;
  }

  Fleet _advance(Duration elapsed) {
    final dt = elapsed.inMicroseconds / Duration.microsecondsPerSecond;
    final speeds = List<double>.generate(Traffic.count, (i) {
      final h = gap(i);
      final target = (Traffic.speed + 1.75 * (h - Traffic.spacing)).clamp(
        0.0,
        11.4,
      );
      final acceleration = i == 0 && _braking > Duration.zero
          ? -3.0
          : target - velocity[i];
      return (velocity[i] + acceleration * dt).clamp(
        0.0,
        math.max(0.0, (h - 5.5) / dt),
      );
    });
    return Fleet._(
      List.generate(Traffic.count, (i) => _travel[i] + speeds[i] * dt),
      speeds,
      _braking - elapsed,
    );
  }
}
