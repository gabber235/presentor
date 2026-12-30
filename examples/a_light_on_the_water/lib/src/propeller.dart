import "dart:math";
import "dart:typed_data";
import "dart:ui";

import "space.dart";

/// How bright the sky of that night is on the blades.
const _glow = .031 + .013 * .5;
const _place = 2.29;
const _reach = 1.1;
const _around = 72;
const _rings = [.16, .35, .6, .85, 1.0, 1.06, 1.1];

/// A propeller that turns too fast to see: a veil with a wake in it.
extension Propeller on Canvas {
  /// Draws it at [spin], in front of the plane that [lens] is in.
  void propeller(Lens lens, double spin) {
    final places = Float32List(_rings.length * _around * 2);
    final tints = Int32List(_rings.length * _around);
    var i = 0;
    for (final r in _rings) {
      for (var k = 0; k < _around; k++) {
        final a = k / _around * 2 * pi;
        final at = V3(r * cos(a), _place, r * sin(a));
        if (lens.depth(at) < .1) return;
        final Point(:x, :y) = lens.project(at);
        places[i * 2] = x;
        places[i * 2 + 1] = y;
        tints[i++] = _veil(k / _around, r / _reach, spin);
      }
    }
    final mesh = Vertices.raw(
      VertexMode.triangles,
      places,
      colors: tints,
      indices: _triangles,
    );
    drawVertices(mesh, BlendMode.dst, Paint());
    mesh.dispose();
  }

  /// The veil [turn] of the way around and [out] of the way to its tip.
  static int _veil(double turn, double out, double spin) {
    var from = (turn * 2 - spin / pi) % 1;
    if (from > .5) from = 1 - from;
    final wake = exp(-pow(from / .085, 2)) * .30 + .085;
    final tip = out > .90 && out < .99;
    final rim = out > .99 ? 0.0 : 1.0;
    final glow = _glow * (tip ? .85 : .10);
    return Color.from(
      alpha: wake * rim * (tip ? .6 : .8),
      red: _shown(glow * 1.05),
      green: _shown(glow * (tip ? .85 : 1)),
      blue: _shown(glow * (tip ? .4 : 1.05)),
    ).toARGB32();
  }

  static double _shown(double light) => pow(light, 1 / 2.2).toDouble();

  static final _triangles = Uint16List.fromList([
    for (var r = 0; r + 1 < _rings.length; r++)
      for (var k = 0; k < _around; k++)
        for (final (ring, spoke) in const [
          (0, 0),
          (0, 1),
          (1, 1),
          (0, 0),
          (1, 1),
          (1, 0),
        ])
          (r + ring) * _around + (k + spoke) % _around,
  ]);
}
