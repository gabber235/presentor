import "dart:math";

import "package:flutter/animation.dart";

/// A move that gathers slowly, has one peak at two fifths of its time and
/// takes longer to settle than to start. Speed and acceleration are zero at
/// both ends, so moves can follow and overlap each other without a jolt.
double settle(double t) {
  if (t <= 0) return 0;
  if (t >= 1) return 1;
  return t * t * t * (20 + t * (-45 + t * (36 - 10 * t)));
}

/// The seconds a [settle] of one second has added up to after [t] seconds,
/// for what turns as long as something else leans.
double settledFor(double t) {
  if (t <= 0) return 0;
  if (t >= 1) return 4 / 7 + t - 1;
  return pow(t, 4) * (5 + t * (-9 + t * (6 - 10 / 7 * t)));
}

/// [settle] as a curve.
class Settling extends Curve {
  const Settling();

  @override
  double transformInternal(double t) => settle(t);
}

/// How the story runs on after a stretch has ended, and how the next one takes
/// over from there. While it waits the story slows down by itself; the next
/// stretch starts at the speed that is left and has caught up a few seconds
/// later. In a film nothing waits, so nothing slows down.
class Coast {
  const Coast(this.waited);

  /// The seconds it waited.
  final double waited;

  /// Seconds until most of the speed is gone.
  static const _slows = .5;
  static const _catchesUp = 5.0;

  /// The seconds of the story that passed in that time.
  double get passed =>
      _slows * (2 - (2 + waited / _slows) * exp(-waited / _slows));

  double get _speed => (1 + waited / _slows) * exp(-waited / _slows);

  double get _slowing => -waited / (_slows * _slows) * exp(-waited / _slows);

  /// How far the story is ahead [seconds] into a stretch of [length] seconds
  /// that began after this wait.
  double ahead(double seconds, double length) {
    if (waited == 0) return 0;
    final over = min(_catchesUp, length * .8);
    final t = seconds / over;
    if (t >= 1) return 0;
    final t3 = t * t * t;
    final place = 1 - t3 * (10 - 15 * t + 6 * t * t);
    final speed = t - t3 * (6 - 8 * t + 3 * t * t);
    final change = t * t / 2 - t3 * (1.5 - 1.5 * t + .5 * t * t);
    return passed * place +
        (_speed - 1) * over * speed +
        _slowing * over * over * change;
  }
}
