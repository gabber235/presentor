import "dart:math";
import "dart:ui";

import "curve.dart";
import "hull.dart";
import "space.dart";

/// The parts of the plane that throw its shadow, each a few points of a form
/// without hollows.
final _forms = [
  for (final (from, to) in const [
    (.05, .6),
    (.6, 1.6),
    (1.6, 2.6),
    (2.6, 3.8),
    (3.8, 5.0),
    (5.0, 6.3),
    (6.3, 7.62),
  ])
    [
      for (final s in [from, to]) ...ringAt(s, 16),
    ],
  [
    for (final t in steps(0, 1, 9))
      for (final s in const [2.6, 3.3, 4.6]) canopyAt(s, t),
  ],
  const [
    V3(0, ahead - 5.7, .6),
    V3(0, ahead - 6.45, 1.3),
    V3(0, ahead - 6.7, 2.1),
    V3(0, ahead - 7.3, 2.1),
    V3(0, ahead - 7.55, .5),
  ],
  const [V3(0, ahead + .34, 0), V3(.15, ahead, 0), V3(-.15, ahead, 0)],
  for (final side in const [-1.0, 1.0]) ...[
    [
      V3(side * .3, ahead - 1.55, -.4),
      V3(side * 3.33, ahead - 1.55, -.155),
      V3(side * 3.33, ahead - 3.18, -.155),
      V3(side * .3, ahead - 3.18, -.4),
    ],
    [
      V3(side * 3.33, ahead - 1.55, -.155),
      V3(side * 5.92, ahead - 1.68, .155),
      V3(side * 6.14, ahead - 1.9, .165),
      V3(side * 6.14, ahead - 2.6, .165),
      V3(side * 5.92, ahead - 2.8, .155),
      V3(side * 3.33, ahead - 3.18, -.155),
    ],
    [
      const V3(0, ahead - 6.24, .42),
      V3(side * 1.6, ahead - 6.5, .42),
      V3(side * 1.7, ahead - 6.75, .42),
      V3(side * 1.7, ahead - 7.2, .42),
      const V3(0, ahead - 7.55, .42),
    ],
    [
      V3(side * .5, .62, .37),
      V3(side * .5, .50, .37),
      V3(side * 3.12, .22, -.06),
      V3(side * 3.12, .34, -.06),
    ],
    [
      V3(side * .4, .84, -.5),
      V3(side * .4, .54, -.5),
      V3(side * 1.17, .62, -1.2),
      V3(side * 1.17, .78, -1.2),
    ],
    [
      for (final a in steps(0, 2 * pi, 13))
        V3(side * 1.17, .70 + .25 * cos(a), -1.22 + .25 * sin(a)),
    ],
  ],
];

/// The points around [points], in order.
List<Offset> _around(List<Offset> points) {
  final sorted = [
    ...points,
  ]..sort((a, b) => a.dx == b.dx ? a.dy.compareTo(b.dy) : a.dx.compareTo(b.dx));
  List<Offset> half(Iterable<Offset> points) {
    final edge = <Offset>[];
    for (final point in points) {
      while (edge.length > 1) {
        final (a, b) = (edge[edge.length - 2], edge.last);
        final turn =
            (b.dx - a.dx) * (point.dy - a.dy) -
            (b.dy - a.dy) * (point.dx - a.dx);
        if (turn > 0) break;
        edge.removeLast();
      }
      edge.add(point);
    }
    return edge..removeLast();
  }

  return [...half(sorted), ...half(sorted.reversed)];
}

extension PlaneShadow on Canvas {
  /// The shadow that a plane in [stance] throws on the sea, away from [sun].
  void planeShadow(
    Lens lens,
    Stance stance,
    V3 sun, {
    required Color color,
    required double soft,
  }) {
    final way = sun * (1 / sun.z);
    final shapes = <Path>[];
    for (final form in _forms) {
      final fallen = [
        for (final own in form)
          if (stance.at(own) case final at) at - way * at.z,
      ];
      if (fallen.any((it) => lens.depth(it) < 1)) continue;
      shapes.add(
        Path()..addPolygon(
          _around([
            for (final at in fallen)
              if (lens.project(at) case Point(:final x, :final y)) Offset(x, y),
          ]),
          true,
        ),
      );
    }
    if (shapes.isEmpty) return;
    final seen = shapes
        .map((it) => it.getBounds())
        .reduce((a, b) => a.expandToInclude(b))
        .inflate(soft * 3);
    if (!seen.overlaps(const Rect.fromLTWH(0, 0, 1920, 1080))) return;
    saveLayer(
      seen,
      Paint()
        ..color = Color.fromRGBO(0, 0, 0, color.a)
        ..imageFilter = ImageFilter.blur(sigmaX: soft, sigmaY: soft),
    );
    final paint = Paint()..color = color.withValues(alpha: 1);
    for (final shape in shapes) {
      drawPath(shape, paint);
    }
    restore();
  }
}
