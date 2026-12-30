import "dart:math";

import "pace.dart";
import "score.dart";
import "space.dart";

const _speed = 86 * .5144;
const _leansIn = Move(26.4, 3.2);
const _leansOut = Move(30.4, 3.8);
const _lean = -.225;
const _towardsSea = Move(8, 9);
const _awayAgain = Move(18, 12);

/// How close the plane is to the dark sea at the second [now] of the story,
/// from 0 to 1 at its lowest.
double lowAt(double now) => _towardsSea.at(now) - _awayAgain.at(now);

double _heightAt(double now) => 64 - 48 * lowAt(now);

/// The plane as it hangs in the air.
extension Flying on Moment {
  /// The plane over the dark sea. Going to the light it leans first, and turns
  /// for as long as it leans.
  Stance get atNight {
    final t = clock;
    final live = settle(t / 4);
    double leant(Move lean) =>
        lean.length * settledFor((now - lean.start) / lean.length);
    final turned =
        9.81 * tan(_lean) / _speed * (leant(_leansIn) - leant(_leansOut));
    final rises = (_heightAt(now + .2) - _heightAt(now - .2)) / .4;
    return Stance.flying(
      V3(0, _speed * t, _heightAt(now) + 1.1 * live * sin(t * .31)),
      heading: turned + .012 * live * sin(t * .23),
      pitch: rises / _speed * .6 - .006 * live * sin(t * .43),
      bank:
          _lean * (this(_leansIn) - this(_leansOut)) +
          live * (.022 * sin(t * .37) + .006 * sin(t * .83)),
    );
  }
}
