import "dart:math";
import "dart:ui";

import "package:flutter/animation.dart";

import "camera.dart";
import "film.dart";
import "flight.dart";
import "ocean.dart";
import "pace.dart";
import "panel.dart";
import "plate.dart";
import "score.dart";
import "solid.dart";
import "space.dart";
import "starlight.dart";
import "stock.dart";

final spotted = Stretch(
  "a light",
  3,
  17.6,
  "One night in December 1978, Jay Prochnow spotted what might have been a "
      "ship in the South Pacific. He was nearly out of fuel, and if he could "
      "land his plane in the sea alongside it, somebody might pick him up.",
  marks: const {
    "the light is gone": 5.4,
    "the light is back": 8.1,
    "at the fuel gauges": 11.8,
    "over the side": 16.4,
  },
  opens: (ref) => ref.set(breath.speed, 1.0),
);

final aStar = Stretch(
  "a star",
  20.6,
  14,
  "All he could see was a light. Gordon Vette, the airline captain he’d been "
      "talking to on the radio, asked him to fly towards it and make quite "
      "sure it wasn’t a star.",
  marks: const {
    "only a light": 22.6,
    "the cloud opens": 25,
    "the plane leans": 28,
  },
);

const _catches = Move(6, 7);

/// A path of light on the water would tell a ship from a star, so it is gone
/// before the stars are there.
const _fades = Move(21.6, 5);
const _opens = Move(23.6, 7);
const _comesClear = Move(24, 7);

/// The rag of cloud goes from right to left past the light.
const _rag = Move(3.4, 6.6, Curves.linear);
const _ragShows = Move(3, 2.4);
const _ragGoes = Move(9, 3);

/// The sky over the sea on the night of the search.
const nightSun = V3(-.35, -.5, .79);

Hour nightHour(double clear) => Hour(
  sun: nightSun,
  sunPower: 0,
  sunTint: const V3(.2, .3, .6),
  sunGlow: 0,
  zenith: const V3(.0044, .0078, .030),
  horizon: const V3(
    .0062,
    .0116,
    .039,
  ).towards(const V3(.0105, .0195, .053), clear),
  cloud: .7 * (1 - clear),
  steep: .8,
  deep: const V3(.0012, .0026, .0085),
  foam: 0,
  scatter: const V3(.0010, .0022, .0060) * (1 + clear),
  exposure: 1.9,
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
  Night(this.at) : plane = at.atNight;

  final Moment at;
  final Stance plane;

  /// How the engine shakes the head of the pilot.
  V3 get _shake {
    final t = at.clock;
    return V3(sin(t * 23) * .00010, 0, sin(t * 31) * .00013) * settle(t / 3);
  }

  Lens get lens {
    final seen = Camera(at).inPlane(plane);
    return Lens(
      seen.eye + plane.way(_shake),
      seen.right,
      seen.up,
      seen.ahead,
      seen.focal,
    );
  }

  Lamp get lamp {
    final far = plane.place;
    return Lamp(
      V3(far.x - 1010, far.y + 5200, 26),
      lampTint,
      power: .055 * at(_catches) * (1 - .96 * at(_fades)),
      width: 1.5,
      rag: .26 - .52 * at(_rag),
      ragged: at(_ragShows) * (1 - at(_ragGoes)),
    );
  }

  void draw(Canvas canvas, Stock stock) {
    final seen = lens;
    if (at.clock == 0) stock.touch(canvas);
    sea(canvas, stock, seen);
    cabin(canvas, stock, seen);
  }

  void sea(Canvas canvas, Stock stock, Lens seen) {
    stock.ocean.draw(
      canvas,
      seen,
      nightHour(at(_comesClear)),
      seconds: at.clock,
      lamp: lamp,
    );
    canvas.stars(seen, opened: at(_opens), seconds: at.clock);
  }

  /// The nose of the plane and the frame of the canopy around the seat. Further
  /// out than the head of the pilot only the model has a shape to show, and the
  /// propeller a wake.
  void cabin(Canvas canvas, Stock stock, Lens seen) {
    final away = Camera(at).fromSeat;
    double past(double from, double to) => settle((away - from) / (to - from));
    canvas.over(past(.05, .16), () {
      for (final layer in stock.night.values) {
        layer.draw(canvas, seen, stance: plane);
      }
    }, () => _model(canvas, stock, seen, .3 + .7 * past(.2, 1.6)));
  }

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
    canvas.panel(seen.inside(plane), at.clock);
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
