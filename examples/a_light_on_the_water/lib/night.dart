import "dart:math";
import "dart:ui";

import "package:flutter/animation.dart";

import "film.dart";
import "ocean.dart";
import "plate.dart";
import "score.dart";
import "solid.dart";
import "space.dart";
import "stock.dart";
import "view.dart";

final firstMove = Move("the air moves", 0, 3, Curves.easeInOutSine);
final headTurn = Move("a ship perhaps", 1.4, 6.4);
final catches = Move("light on the sea", 4.6, 3.4, Curves.easeOutSine);

final spotted = Stretch(
  "a light",
  17.6,
  "One night in December 1978, Jay Prochnow spotted what might have been a "
      "ship in the South Pacific. He was nearly out of fuel, and if he could "
      "land his plane in the sea alongside it, somebody might pick him up.",
  [firstMove, headTurn, catches],
  opens: (ref) => ref.set(breath.speed, 1.0),
);

final towards = Move("towards it", 5.4, 3.4);
final bankIn = Move("bank", 8.6, 2.6, Curves.easeInOutCubic);
final horizonShows = Move("horizon", 8.8, 2.8);
final glintGoes = Move("glint goes", 7.6, 3);

final aStar = Stretch(
  "a star",
  14,
  "All he could see was a light. Gordon Vette, the airline captain he’d been "
      "talking to on the radio, asked him to fly towards it and make quite "
      "sure it wasn’t a star.",
  [towards, bankIn, horizonShows, glintGoes],
);

/// The sky over the sea on the night of the search.
const nightSun = V3(-.35, -.5, .79);

Hour nightHour(double clear) => Hour(
  sun: nightSun,
  sunPower: 0,
  sunTint: const V3(.2, .3, .6),
  sunGlow: 0,
  zenith: const V3(.0052, .0088, .034),
  horizon: const V3(
    .0062,
    .0112,
    .037,
  ).towards(const V3(.017, .031, .074), clear),
  cloud: 0,
  steep: .8,
  deep: const V3(.0012, .0026, .0085),
  foam: 0,
  scatter: const V3(.0010, .0022, .0060) * (1 + clear),
  exposure: 1.75,
  haze: 620 + 3400 * clear,
);

/// Hardly any light: some blue from the sky, a warm trace from the dials.
const cabinNight = Light(
  sun: V3(.2, .6, .77),
  sunTint: V3(.012, .020, .046),
  sky: V3(.044, .064, .128),
  ground: V3(.070, .046, .028),
  shine: .30,
);

const lampTint = V3(1, .90, .72);

/// The view from the seat, with a light far ahead.
class Night {
  Night(this.at);

  final Moment at;

  double get _bank => .235 * at(bankIn);

  Stance get plane {
    final live = at(firstMove);
    final t = at.clock;
    return Stance.flying(
      V3(0, 44 * t, 64 + 1.2 * live * sin(t * .31)),
      heading: .034 * at(headTurn) + .05 * at(towards) - .06 * at(bankIn),
      pitch: -.004 * live * sin(t * .43) + .012 * at(bankIn),
      bank: live * (.021 * sin(t * .37) + .004 * sin(t * .93)) + _bank,
    );
  }

  static const _still = View(V3(-.085, -1.0, 1.05), -19.2, 5.7, 40);
  static const _searching = View(V3(-.05, -.985, 1.055), -16, 2.2, 40);
  static const _banked = View(V3(0, -.97, 1.05), -6.8, -.3, 43);

  /// How far the head of the pilot sways from its place.
  V3 get sway {
    final t = at.clock;
    return V3(
          sin(t * 23) * .00012 + sin(t * 1.1) * .0016,
          0,
          sin(t * 31) * .00016 + sin(t * .83) * .002,
        ) *
        at(firstMove);
  }

  Lens get lens {
    final own = View.mix([
      (_still, 1),
      (_searching, at(headTurn)),
      (_banked, at(bankIn)),
    ]);
    return own.moved(sway).lens.outside(plane);
  }

  Lamp get lamp {
    final far = plane.place;
    return Lamp(
      V3(far.x - 1010, far.y + 5200, 26),
      lampTint,
      power: .017 * at(catches) * (1 - at(glintGoes)),
      width: 1.5,
    );
  }

  void draw(Canvas canvas, Stock stock) {
    final seen = lens;
    if (at(firstMove) == 0) stock.touch(canvas);
    sea(canvas, stock, seen);
    cabin(canvas, stock, seen);
  }

  void sea(Canvas canvas, Stock stock, Lens seen) => stock.ocean.draw(
    canvas,
    seen,
    nightHour(at(horizonShows)),
    seconds: at.clock,
    lamp: lamp,
  );

  /// The nose of the plane and the frame of the canopy around the seat. Further
  /// [out] than the head of the pilot only the model has a shape to show, and
  /// the propeller a [wake].
  void cabin(
    Canvas canvas,
    Stock stock,
    Lens seen, {
    double out = 0,
    double wake = 0,
  }) => canvas.over(out, () {
    for (final layer in stock.night.values) {
      layer.draw(canvas, seen, stance: plane);
    }
  }, () => _model(canvas, stock, seen, wake));

  void _model(Canvas canvas, Stock stock, Lens seen, double wake) {
    stock.nose.draw(
      canvas,
      seen,
      stance: plane,
      light: cabinNight,
      colours: stock.paint.at(900, 240),
      white: planeWhite,
      spin: at.clock * 41,
      blur: wake,
    );
    stock.cockpit.draw(
      canvas,
      seen,
      stance: plane,
      light: cabinNight,
      colours: stock.metal.sizes.first,
      white: cockpitWhite,
    );
  }
}
