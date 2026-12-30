import "package:flutter/animation.dart";
import "package:presentor/src/core/signal.dart";

/// The curve of a move that flows ([Signal.flow]): it leaves and lands
/// without any speed and without a jolt, so what it is laid over keeps its
/// own speed at both ends.
class FlowCurve extends Curve {
  /// Creates the curve.
  const FlowCurve();

  @override
  double transformInternal(double t) => t * t * t * (10 + t * (6 * t - 15));
}
