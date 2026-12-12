import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/src/style/sky_look.dart";
import "package:presentor/src/style/tile_canvas.dart";

/// One star of a [TileStars] field: a small solid tile at a fixed place
/// around the field's centre.
@immutable
class TileStar {
  /// A star [distance] from the field's centre in direction [angle].
  const TileStar({
    required this.angle,
    required this.distance,
    required this.size,
    required this.color,
    required this.shape,
    required this.phase,
  });

  /// The star's direction from the field's centre, in radians.
  final double angle;

  /// How far the star is from the field's centre.
  final double distance;

  /// The side of the star's tile.
  final double size;

  /// Which accent of [SkyLook.shapes] the star is painted in.
  final int color;

  /// Which of [TileShape.solid] the star is, by index.
  final int shape;

  /// Where in its twinkle and turn the star starts, in radians.
  final double phase;
}

/// A field of tile stars that twinkle, turn, drift very slowly round a
/// [center] and step aside for things passing close by.
///
/// The stars are scattered once from a fixed seed, and where each one is
/// and how bright it shines is a pure function of the time, so a seek or
/// golden image shows the same sky as playing does.
@immutable
class TileStars {
  /// A field of exactly these [stars], drifting round [center].
  const TileStars({
    required this.center,
    required this.stars,
    this.drift = 0.004,
    this.reach = 108,
    this.push = 40,
  });

  /// A field of [count] stars scattered over [area] from [seed], drifting
  /// round [center].
  ///
  /// A point for which [avoid] returns true is skipped and another drawn,
  /// so stars keep clear of a planet, an orbit or the text. Each star's
  /// side lies between [minSize] and [maxSize], and it takes one of the
  /// first [colors] accents.
  factory TileStars.scatter({
    required Offset center,
    required Rect area,
    int count = 46,
    int seed = 11,
    bool Function(Offset point)? avoid,
    double minSize = 8,
    double maxSize = 19,
    int colors = 5,
    double drift = 0.004,
    double reach = 108,
    double push = 40,
  }) {
    final random = math.Random(seed);
    final placed = <TileStar>[];
    while (placed.length < count) {
      final point = Offset(
        area.left + random.nextDouble() * area.width,
        area.top + random.nextDouble() * area.height,
      );
      if (avoid?.call(point) ?? false) continue;
      final offset = point - center;
      placed.add(
        TileStar(
          angle: offset.direction,
          distance: offset.distance,
          size: minSize + random.nextDouble() * (maxSize - minSize),
          color: random.nextInt(colors),
          shape: random.nextInt(TileShape.solid.length),
          phase: random.nextDouble() * math.pi * 2,
        ),
      );
    }
    return TileStars(
      center: center,
      stars: List.unmodifiable(placed),
      drift: drift,
      reach: reach,
      push: push,
    );
  }

  /// The point the whole field turns round.
  final Offset center;

  /// The stars, in the order they were placed.
  final List<TileStar> stars;

  /// How fast the field turns round [center], in radians a second.
  final double drift;

  /// How close something must pass for a star to step aside.
  final double reach;

  /// How far a star steps aside from something right on top of it.
  final double push;

  /// Where [star] is at [time], pushed aside by every point in [passing]
  /// within [reach] of it.
  Offset positionOf(
    TileStar star,
    double time, {
    Iterable<Offset> passing = const [],
  }) {
    final angle = star.angle + time * drift;
    var position =
        center + Offset(math.cos(angle), math.sin(angle)) * star.distance;
    for (final other in passing) {
      final away = position - other;
      final distance = away.distance;
      if (distance < reach && distance > 0) {
        final shift = math.pow(1 - distance / reach, 2) * push;
        position += away / distance * shift;
      }
    }
    return position;
  }

  /// How bright [star] twinkles at [time], from 0.35 to 0.8.
  double twinkleOf(TileStar star, double time) =>
      0.35 + 0.45 * (0.5 + 0.5 * math.sin(time * 0.9 + star.phase));

  /// Draws every star at [time] in the accents of [look], stepping aside
  /// for [passing] and faded by [fade] for where it stands.
  void draw(
    Canvas canvas,
    SkyLook look, {
    required double time,
    Iterable<Offset> passing = const [],
    double Function(Offset position)? fade,
  }) {
    for (final star in stars) {
      final position = positionOf(star, time, passing: passing);
      final twinkle = twinkleOf(star, time);
      final alpha = fade == null ? twinkle : twinkle * fade(position);
      if (alpha <= 0) continue;
      canvas.drawTile(
        position,
        star.size,
        look.shapes[star.color].withValues(alpha: alpha),
        shape: TileShape.solid[star.shape],
        turn: time * 0.1 + star.phase,
      );
    }
  }
}
