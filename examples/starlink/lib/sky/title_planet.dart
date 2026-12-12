import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/style.dart";
import "package:starlink/sky/laser_links.dart";
import "package:starlink/sky/tile_paint.dart";
import "package:starlink/sky/tile_planet.dart";

/// The title's world: the planet, and around it the stars, orbits, laser
/// links and satellites. Scene 2 draws it too as it dives into the planet,
/// and scene 10 as the planet rises again.
class TitlePlanetPainter extends CustomPainter {
  TitlePlanetPainter({required this.time, required this.look, this.extras = 1});

  final double time;
  final SkyLook look;

  /// How visible everything around the planet is, from 0 to 1.
  final double extras;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / skyCanvas.width)
      ..drawSky(Offset.zero & skyCanvas, look);
    drawWorld(canvas, Offset.zero & skyCanvas);
    canvas.restore();
  }

  /// Draws the world in sky canvas units, without the sky behind it,
  /// culling the planet's tiles to [visible].
  void drawWorld(Canvas canvas, Rect visible) {
    final satellites = satellitesAt(time);
    canvas.drawFaded(extras, () {
      _stars(canvas, satellites);
      _rings(canvas);
    });
    planet.draw(canvas, look, time: time, visible: visible);
    canvas.drawFaded(extras, () => _around(canvas, satellites));
  }

  void _around(Canvas canvas, List<Satellite> satellites) {
    _lasers(canvas);
    _link(canvas);
    for (final satellite in satellites) {
      final alpha = fade(satellite.position.dx);
      if (alpha <= 0) continue;
      canvas.drawSatellite(
        satellite.position,
        look.shapes[satellite.ring.color].withValues(alpha: alpha),
        look.ink.withValues(alpha: alpha),
        turn: satellite.angle + math.pi / 2,
      );
    }
    canvas
      ..drawTile(dish, 31, look.beam, shape: TileShape.circle)
      ..drawTile(gateway, 31, look.shapes[4], turn: math.pi / 4);
  }

  void _stars(Canvas canvas, List<Satellite> satellites) => stars.draw(
    canvas,
    look,
    time: time,
    passing: [for (final satellite in satellites) satellite.position],
    fade: (position) => fade(position.dx),
  );

  void _rings(Canvas canvas) {
    for (final ring in rings) {
      final color = look.shapes[ring.color];
      // Dots along the upper half, each faded by where it sits.
      final steps = (ring.radius * math.pi / 18).round();
      for (var step = 0; step <= steps; step++) {
        final angle = math.pi + step / steps * math.pi;
        final point =
            planetCenter +
            Offset(math.cos(angle), math.sin(angle)) * ring.radius;
        final alpha = 0.55 * fade(point.dx);
        if (alpha <= 0) continue;
        canvas.drawCircle(
          point,
          2.4,
          Paint()..color = color.withValues(alpha: alpha),
        );
      }
    }
  }

  /// Faint laser links between neighbours, and the route over
  /// them drawn bright.
  void _lasers(Canvas canvas) {
    canvas.drawLasers([
      for (final (a, b) in lasersAt(time)) (a.position, b.position),
    ], look);
    final change = rerouteAt(time);
    final growth = Curves.easeInOut.transform(change.growth);
    if (change.before case final before?) {
      _route(canvas, before, 1, 1 - growth);
    }
    if (routeAt(time) case final route?) _route(canvas, route, growth, 1);
  }

  /// The bright route past the uplink, which the flowing beam draws:
  /// drawn from the dish's satellite onward up to [reach] of its length.
  void _route(Canvas canvas, List<Offset> route, double reach, double alpha) {
    final paint = Paint()
      ..color = look.beam.withValues(alpha: 0.7 * alpha)
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    final legs = [
      for (var index = 2; index < route.length; index++)
        (route[index - 1], route[index]),
    ];
    var left =
        reach * legs.fold(0.0, (sum, leg) => sum + (leg.$2 - leg.$1).distance);
    for (final (from, to) in legs) {
      if (left <= 0) return;
      final length = (to - from).distance;
      final end = left >= length ? to : Offset.lerp(from, to, left / length)!;
      canvas.drawLine(from, end, paint);
      left -= length;
    }
  }

  void _link(Canvas canvas) {
    final satellite = linkAt(time);
    if (satellite == null) return;
    final growth = Curves.easeOut.transform(linkGrowth(time));
    canvas.drawBeam(
      dish,
      satellite.position,
      time,
      look.beam.withValues(alpha: growth),
      growth: growth,
    );
  }

  @override
  bool shouldRepaint(TitlePlanetPainter old) =>
      old.time != time || old.look != look || old.extras != extras;
}
