import "dart:math";
import "dart:ui";

import "pace.dart";
import "space.dart";
import "stars.dart";

class _Star {
  _Star(int bearing, int high, int bright, int tint)
    : way = V3(
        sin(_radians(bearing)) * cos(_radians(high)),
        cos(_radians(bearing)) * cos(_radians(high)),
        sin(_radians(high)),
      ),
      strength = 1.0 * pow(10, -.34 * (bright / 100 - 2)),
      warm = ((tint / 100 + .1) / 1.6).clamp(0.0, 1.0) {
    final aside = _radians(bearing) + .19;
    shows =
        .12 +
        .5 * min(sqrt(aside * aside + way.z * way.z) / .75, 1) +
        .14 * (.5 + .5 * sin(way.x * 31 + way.z * 47));
  }

  static double _radians(int hundredths) => hundredths / 100 * pi / 180;

  final V3 way;

  /// Next to a star of the second magnitude, as the eye sees it.
  final double strength;
  final double warm;

  /// The share of the cloud that has to be gone before it shows.
  late final double shows;
}

final _all = [
  for (var i = 0; i < brightStars.length; i += 4)
    _Star(
      brightStars[i],
      brightStars[i + 1],
      brightStars[i + 2],
      brightStars[i + 3],
    ),
];

/// The sky of that evening, where the cloud has [opened].
extension Starlight on Canvas {
  void stars(Lens lens, {required double opened, required double seconds}) {
    if (opened == 0) return;
    final paint = Paint();
    for (final (i, star) in _all.indexed) {
      if (star.way.z < .004) continue;
      final deep = star.way.dot(lens.ahead);
      if (deep < .2) continue;
      final shown = settle((opened - star.shows) / .24);
      if (shown == 0) continue;
      final scale = lens.focal / deep;
      final spot = Offset(
        960 + star.way.dot(lens.right) * scale,
        540 - star.way.dot(lens.up) * scale,
      );
      if (spot.dx < -8 || spot.dx > 1928 || spot.dy < -8 || spot.dy > 1088) {
        continue;
      }
      final low = exp(-star.way.z * 9);
      final flicker =
          1 - (.05 + .16 * low) * (1 + sin(seconds * (5 + i % 7 * .6) + i * 2));
      final strength = star.strength * shown * flicker * (1 - .3 * low);
      final tint = Color.lerp(
        const Color(0xFFD2E0FF),
        const Color(0xFFFFDDB0),
        star.warm,
      )!;
      final size = .75 + 1.45 * sqrt(strength);
      paint.color = tint.withValues(alpha: .2 * strength * strength);
      drawCircle(spot, size * 3, paint);
      paint.color = tint.withValues(alpha: min(.12 + 1.05 * strength, 1));
      drawCircle(spot, size, paint);
    }
  }
}
