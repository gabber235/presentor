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

/// How a hand reaches from one place to another: the least jerk there is.
double reach(double t) {
  if (t <= 0) return 0;
  if (t >= 1) return 1;
  return t * t * t * (10 + t * (-15 + 6 * t));
}

/// [settle] as a curve.
class Settling extends Curve {
  const Settling();

  @override
  double transformInternal(double t) => settle(t);
}

/// [reach] as a curve.
class Reaching extends Curve {
  const Reaching();

  @override
  double transformInternal(double t) => reach(t);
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

/// The swing of a needle on a spring that turns to where it is pulled: the
/// share of the way it still has to go, over the time since the pull began.
class Swing {
  /// Swings [often] radians a second and loses [damping] of what is critical.
  /// The pull itself builds up over [builds] seconds.
  Swing({
    required double often,
    required double damping,
    required double builds,
  }) {
    var way = 1.0;
    var speed = 0.0;
    for (var i = 0; i < _length; i++) {
      _left.add(way);
      for (var k = 0; k < _fine; k++) {
        final pull = 1 - settle((i + k / _fine) / _rate / builds);
        final push = often * often * (pull - way) - 2 * damping * often * speed;
        speed += push / _rate / _fine;
        way += speed / _rate / _fine;
      }
    }
  }

  static const _rate = 120;
  static const _fine = 8;
  static const _length = 12 * _rate;
  final _left = <double>[];

  double left(double seconds) {
    if (seconds <= 0) return 1;
    final at = seconds * _rate;
    if (at >= _length - 1) return 0;
    final i = at.floor();
    return _left[i] + (_left[i + 1] - _left[i]) * (at - i);
  }
}

/// A stroke of a hand along a line, slower where the line asks for care.
class Stroke {
  /// From [start] to [end]. A piece takes [slower] times as long as it would
  /// on an even line.
  Stroke(this.start, this.end, double Function(double place) slower) {
    var taken = 0.0;
    for (var i = 0; i <= _parts; i++) {
      _taken.add(taken);
      taken += slower(start + (end - start) * (i + .5) / _parts);
    }
  }

  static const _parts = 400;

  final double start;
  final double end;
  final _taken = <double>[];

  /// Where the hand is when it has done [t] of its time.
  double at(double t) {
    final wanted = t * _taken.last;
    var i = 0;
    while (i < _parts - 1 && _taken[i + 1] < wanted) {
      i++;
    }
    final part = (wanted - _taken[i]) / (_taken[i + 1] - _taken[i]);
    return start + (end - start) * (i + part.clamp(0.0, 1.0)) / _parts;
  }
}
