import "package:flutter/animation.dart";

/// A curve that leaves with speed [start] and arrives with speed [end],
/// both as a share of the whole move per its whole duration.
///
/// Moves in a row hand their speed on without a jolt when each starts with
/// the speed the one before ended with: a move that covers twice the
/// distance in the same time takes half the speed in these units. 0 and 0
/// rests at both ends, and 1 and 1 is close to linear.
class Hermite extends Curve {
  /// Creates a curve that leaves with speed [start] and arrives with speed [end].
  const Hermite(this.start, this.end);

  /// The speed at the start, as a share of the move per its duration.
  final double start;

  /// The speed at the end, as a share of the move per its duration.
  final double end;

  @override
  double transformInternal(double t) {
    final t2 = t * t;
    final t3 = t2 * t;
    return (t3 - 2 * t2 + t) * start + (3 * t2 - 2 * t3) + (t3 - t2) * end;
  }
}
