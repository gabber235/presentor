import "dart:math";

import "pace.dart";
import "score.dart";

/// The long day in the cabin, from the morning the chart was drawn in to the
/// half hour after the plane should have arrived.
const _dayPasses = Move(97.6, 8.6, Reaching());

/// The eye goes up from the needle to the sea ahead, and back.
const looksUp = Move(97.4, 6.4);
const looksDown = Move(106.9, 6.2);

/// From here on the needle looks for other stations, and then for Norfolk
/// again.
final _tunes = [
  for (final (at, turn) in const [
    (108.9, -73.0),
    (111.2, 118.0),
    (113.6, 52.0),
  ])
    (at: at, turn: turn),
];
final _seeks = Swing(often: 3.1, damping: .34, builds: .9);

/// The eye goes to where the needle sits on its shaft.
const closesIn = Move(117.6, 6.2);

/// The eye never rests on it: it goes on around the middle, also past the last
/// word.
const staysClose = Move(118.4, 14);
const _shaftTurns = Move(121.4, 7.2);

final _slipping = Slip(
  begins: 121.4,
  ends: 131,
  turned: (now) => _degreesTurned * _shaftTurns.at(now),
  grips: (now) => 9 - 8.85 * settle((now - 122.2) / .7),
);
const _degreesTurned = -150.0;

/// What becomes of the needle once the plane should have been there.
extension Loose on Moment {
  /// How much of the day has passed, from 0 in the morning to 1.
  double get late => this(_dayPasses);

  /// How close the eye is to the middle of the needle.
  double get closeUp => this(closesIn);

  /// Degrees the needle turns away from straight ahead for the stations that
  /// are tuned in.
  double get tuned {
    var turn = 0.0;
    var from = 0.0;
    for (final tune in _tunes) {
      turn += (tune.turn - from) * (1 - _seeks.left(now - tune.at));
      from = tune.turn;
    }
    return turn;
  }

  /// Degrees the shaft below the needle turns while all see it. It knows where
  /// the beacon is.
  double get shaft => _degreesTurned * this(_shaftTurns);

  /// Degrees of those that the needle still goes along.
  double get dragged => _slipping.at(now);

  /// How far the needle rocks on its shaft, in degrees across and along.
  (double, double) get rocks {
    final free = settle((now - 122.4) / 2.2);
    return (
      free * (1.5 * sin(clock * 5.1) + .7 * sin(clock * 11.3)),
      free * (1.1 * sin(clock * 4.3 + 1) + .6 * sin(clock * 9.1)),
    );
  }
}
