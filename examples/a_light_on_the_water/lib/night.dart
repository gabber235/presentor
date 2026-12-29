import "dart:math";
import "dart:ui";

import "package:flutter/animation.dart";

import "airframe.dart";
import "camera.dart";
import "film.dart";
import "flight.dart";
import "ocean.dart";
import "pace.dart";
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

/// The sky and the sea of that night, where the cloud is [clear] and the plane
/// [low] over the water. From close by the water is black, with only the edge
/// of the swell to see.
Hour nightHour(double clear, [double low = 0]) => Hour(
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
  steep: .8 + .5 * low,
  deep: const V3(.0012, .0026, .0085) * (1 - .8 * low),
  foam: .5 * low,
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

/// The propeller gets nothing of the dials.
const _onBlades = Light(
  sun: V3(.2, .6, .77),
  sunTint: V3(.008, .013, .030),
  sky: V3(.020, .031, .066),
  ground: V3(.004, .006, .012),
  shine: .1,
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
      lampTint * (1 - .78 * at(_fades)),
      power: .055 * at(_catches) * (1 - .9 * at(_fades)),
      width: 1.5,
      rag: .44 - .88 * at(_rag),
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
      nightHour(at(_comesClear), Flight(at.now).low),
      seconds: at.clock,
      lamp: lamp,
    );
    canvas.stars(seen, opened: at(_opens), seconds: at.clock);
  }

  /// Everything around the pilot, and the propeller in front of it.
  void cabin(Canvas canvas, Stock stock, Lens seen) {
    const Propeller().draw(canvas, seen, plane, _onBlades, at.clock * 41);
    stock.cabin.drawLit(canvas, seen, stance: plane, picture: stock.cabinPaint);
  }
}
