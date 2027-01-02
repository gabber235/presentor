import "dart:math";

import "package:flutter/rendering.dart";

/// How opaque a gradient is in a part of what it fills.
extension GradientStrength on Gradient {
  /// The most opaque this gets in [area], when it fills the box [of]. What
  /// cannot be told from its colours and stops alone, such as a gradient that
  /// repeats or goes around, counts as opaque as its strongest colour.
  double strengthIn(Rect area, {required Rect of}) {
    final strongest = colors.map((color) => color.a).reduce(max);
    final span = switch (this) {
      LinearGradient(tileMode: TileMode.clamp, transform: null) &&
          final gradient =>
        gradient._spanOf(area, of),
      RadialGradient(tileMode: TileMode.clamp, transform: null, focal: null) &&
          final gradient =>
        gradient._spanOf(area, of),
      _ => null,
    };
    if (span == null) return strongest;
    final (from, to) = span;
    final at = _stops;
    return [
      _strengthAt(from),
      _strengthAt(to),
      for (final (index, stop) in at.indexed)
        if (stop >= from && stop <= to) colors[index].a,
    ].reduce(max);
  }

  List<double> get _stops =>
      stops ??
      [
        for (var index = 0; index < colors.length; index++)
          index / max(1, colors.length - 1),
      ];

  double _strengthAt(double place) {
    final at = _stops;
    if (place <= at.first) return colors.first.a;
    for (var index = 1; index < at.length; index++) {
      if (place > at[index]) continue;
      final length = at[index] - at[index - 1];
      final share = length == 0 ? 1.0 : (place - at[index - 1]) / length;
      final (before, after) = (colors[index - 1].a, colors[index].a);
      return before + (after - before) * share;
    }
    return colors.last.a;
  }
}

extension on LinearGradient {
  /// From where to where on the way from begin to end [area] lies.
  (double, double)? _spanOf(Rect area, Rect of) {
    final start = begin.resolve(TextDirection.ltr).withinRect(of);
    final way = end.resolve(TextDirection.ltr).withinRect(of) - start;
    if (way.distanceSquared == 0) return null;
    final places = [
      for (final corner in [
        area.topLeft,
        area.topRight,
        area.bottomLeft,
        area.bottomRight,
      ])
        ((corner - start).dx * way.dx + (corner - start).dy * way.dy) /
            way.distanceSquared,
    ];
    return (places.reduce(min), places.reduce(max));
  }
}

extension on RadialGradient {
  /// How far from the centre [area] is at its nearest and its farthest, in radii.
  (double, double)? _spanOf(Rect area, Rect of) {
    final reach = radius * of.shortestSide;
    if (reach <= 0) return null;
    final middle = center.resolve(TextDirection.ltr).withinRect(of);
    final nearest = Offset(
      middle.dx.clamp(area.left, area.right),
      middle.dy.clamp(area.top, area.bottom),
    );
    final farthest = Offset(
      (middle.dx - area.left).abs() > (middle.dx - area.right).abs()
          ? area.left
          : area.right,
      (middle.dy - area.top).abs() > (middle.dy - area.bottom).abs()
          ? area.top
          : area.bottom,
    );
    return (
      (nearest - middle).distance / reach,
      (farthest - middle).distance / reach,
    );
  }
}
