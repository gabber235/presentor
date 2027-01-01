import "dart:math";
import "dart:typed_data";
import "dart:ui" show Vertices;

import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/presentor_3d.dart";

import "space.dart";
import "stage.dart";

/// How bright the sky of that night is on the blades.
const _glow = .031 + .013 * .5;

/// How bright they are of their own by day; the light does the rest.
const _paint = .5;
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
        tints[i++] = _veil(k / _around, r / _reach, spin, _glow);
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
  static int _veil(double turn, double out, double spin, double light) {
    var from = (turn * 2 - spin / pi) % 1;
    if (from > .5) from = 1 - from;
    final wake = exp(-pow(from / .085, 2)) * .30 + .085;
    final tip = out > .90 && out < .99;
    final rim = out > .99 ? 0.0 : 1.0;
    final glow = light * (tip ? .85 : .10);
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

/// The same veil by day, as a disc in front of the nose that turns. It stands
/// at [at] or [follows] a signal, in [space] or as a part of another solid, and
/// is [phase] seconds ahead of the others.
Solid whirling(
  String name, {
  required Spot at,
  double phase = 0,
  Signal<Spot>? follows,
  Space? space,
}) {
  final (x, y, z) = spot(const V3(0, _place, 0));
  return Solid(
    "$name propeller",
    at,
    (read) => const Shape.group([]),
    follows: follows,
    space: space,
    parts: [
      Solid(
        "$name hub",
        Spot.facing(x, y, z, out: spot(const V3(0, 1, 0))),
        (read) => const Shape.group([]),
        parts: [
          Solid(
            "$name veil",
            const Spot(0, 0),
            (read) => _disc,
            follows: Signal.derived(
              (signals) => Spot(
                0,
                0,
                turn: (signals.read(breathing) + phase) * 41 * 180 / pi % 360,
              ),
              initialValue: const Spot(0, 0),
            ),
            page: (context) => const CustomPaint(painter: _VeilPaint()),
          ),
        ],
      ),
    ],
  );
}

/// A sheet, as it shows from behind too.
const _disc = Shape.sheet(
  _reach * 2000,
  _reach * 2000,
  surface: Surface(Color(0x00ffffff), rough: .9),
);

class _VeilPaint extends CustomPainter {
  const _VeilPaint();

  @override
  bool shouldRepaint(_VeilPaint old) => false;

  @override
  void paint(Canvas canvas, Size size) {
    final mesh = Vertices(
      VertexMode.triangles,
      [
        for (final r in _rings)
          for (var k = 0; k < _around; k++)
            size.center(Offset.zero) +
                Offset.fromDirection(2 * pi * k / _around, r * 1000),
      ],
      colors: [
        for (final r in _rings)
          for (var k = 0; k < _around; k++)
            Color(Propeller._veil(k / _around, r / _reach, 0, _paint)),
      ],
      indices: Propeller._triangles,
    );
    canvas.drawVertices(mesh, BlendMode.dst, Paint());
    mesh.dispose();
  }
}
