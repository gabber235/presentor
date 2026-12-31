import "dart:math";
import "dart:ui";

import "package:flutter/animation.dart";
import "package:presentor_3d/presentor_3d.dart";

import "flight.dart";
import "ocean.dart";
import "pace.dart";
import "propeller.dart";
import "score.dart";
import "space.dart";
import "starlight.dart";
import "stock.dart";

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

/// Hardly any light: some blue from the sky and a trace of a hidden moon. The
/// lamps on the panel do the rest.
const nightLight = Light(
  power: .148,
  sun: .1565,
  tilt: 53,
  turn: 178.6,
  sunColor: Color(0xff8bb1ff),
  soft: 12,
  sky: Sky(
    zenith: Color(0xff7a95d2),
    horizon: Color(0xff93ace6),
    ground: Color(0xff313c53),
  ),
);

/// The sky and the sea of that night, where the cloud is [clear] and the plane
/// [low] over the water, with [light] times as much light as there was. From
/// close by the water is black, with only the edge
/// of the swell to see.
Hour _hour(double clear, double low, double light) => Hour(
  sun: const V3(-.35, -.5, .79),
  sunPower: 0,
  sunTint: const V3(.2, .3, .6),
  sunGlow: 0,
  zenith: const V3(.0044, .0078, .030) * light,
  horizon:
      const V3(
        .0062,
        .0116,
        .039,
      ).towards(const V3(.0105, .0195, .053), clear) *
      light,
  cloud: .7 * (1 - clear),
  steep: .8 + .5 * low,
  deep: const V3(.0012, .0026, .0085) * ((1 - .8 * low) * light),
  foam: .5 * low,
  scatter: const V3(.0010, .0022, .0060) * ((1 + clear) * light),
  exposure: 1.9,
  haze: 620 + 3400 * clear,
);

const _lampTint = V3(1, .90, .72);

extension ViewpointLens on Viewpoint {
  /// The lens of the camera as it hangs in the plane.
  Lens get lens {
    V3 way((double, double, double) it) => V3(it.$1, -it.$2, it.$3);
    final (x, y, z) = eye;
    return Lens(
      V3(x - plane.x, plane.y - y, z) * .001,
      way(right),
      way(up),
      way(ahead),
      focal,
    );
  }
}

/// What the pilot sees outside.
extension Night on Moment {
  /// How the engine shakes the head of the pilot, in pixels.
  (double, double, double) get shake {
    final much = settle(clock / 3);
    return (sin(clock * 23) * .10 * much, 0, sin(clock * 31) * .13 * much);
  }

  /// Draws the dark sea, the light far away on it, the sky and the propeller
  /// for a camera that stands as [inside] in the plane.
  void darkSea(Canvas canvas, Lens inside, Light light) {
    final stance = atNight;
    final lens = inside.outside(stance);
    final far = stance.place;
    Stock.ready!.ocean.draw(
      canvas,
      lens,
      _hour(this(_comesClear), Flight(now).low, light.power / nightLight.power),
      seconds: clock,
      lamp: Lamp(
        V3(far.x - 1010, far.y + 5200, 26),
        _lampTint * (1 - .78 * this(_fades)),
        power: .055 * this(_catches) * (1 - .9 * this(_fades)),
        width: 1.5,
        rag: .44 - .88 * this(_rag),
        ragged: this(_ragShows) * (1 - this(_ragGoes)),
      ),
    );
    canvas
      ..stars(lens, opened: this(_opens), seconds: clock)
      ..propeller(inside, clock * 41);
  }
}
