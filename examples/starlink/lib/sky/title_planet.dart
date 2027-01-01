import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/style.dart";
import "package:starlink/sky/laser_links.dart";
import "package:starlink/sky/tile_paint.dart";
import "package:starlink/sky/tile_planet.dart";

/// The sun behind the title's planet.
@immutable
class TitleSun {
  const TitleSun({
    required this.turn,
    required this.height,
    required this.warmth,
  });

  /// Where it stands over the planet, in radians right of the top.
  final double turn;

  /// How high it stands over the edge of the planet.
  final double height;

  /// How red it is, from 0 to 1.
  final double warmth;

  Color get color =>
      Color.lerp(const Color(0xFFFFE08A), const Color(0xFFFF7A45), warmth)!;

  @override
  bool operator ==(Object other) =>
      other is TitleSun &&
      other.turn == turn &&
      other.height == height &&
      other.warmth == warmth;

  @override
  int get hashCode => Object.hash(turn, height, warmth);
}

/// The middle of a sun at [turn] and [height] over the planet.
Offset sunPosition(double turn, double height) =>
    planetCenter +
    Offset(math.sin(turn), -math.cos(turn)) * (planetRadius + height);

/// The turn and the height of a sun whose middle is at [position].
({double turn, double height}) sunAt(Offset position) {
  final from = position - planetCenter;
  return (
    turn: math.atan2(from.dx, -from.dy),
    height: from.distance - planetRadius,
  );
}

/// The title's world: the planet, and around it the stars, orbits, laser
/// links and satellites. Scene 2 draws it too as it dives into the planet,
/// and scene 10 as the planet rises again.
class TitlePlanetPainter extends CustomPainter {
  TitlePlanetPainter({
    required this.time,
    required this.look,
    this.extras = 1,
    this.sun,
  });

  final double time;
  final SkyLook look;

  /// How visible everything around the planet is, from 0 to 1.
  final double extras;

  /// The sun behind the planet, or null for none.
  final TitleSun? sun;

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
      if (sun case final sun?) _sun(canvas, sun);
      _stars(canvas, satellites);
      _rings(canvas);
    });
    planet.draw(canvas, look, time: time, visible: visible);
    if (sun case final sun?) {
      canvas.drawFaded(extras, () => _shade(canvas, sun));
    }
    canvas.drawFaded(extras, () => _around(canvas, satellites));
  }

  void _sun(Canvas canvas, TitleSun sun) {
    final at = sunPosition(sun.turn, sun.height);
    canvas
      ..drawCircle(
        at,
        520,
        Paint()
          ..shader = RadialGradient(
            colors: [
              sun.color.withValues(alpha: 0.55),
              sun.color.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: at, radius: 520)),
      )
      ..drawCircle(at, 84, Paint()..color = sun.color);
  }

  /// The side of the planet the sun does not reach.
  void _shade(Canvas canvas, TitleSun sun) {
    final toSun = Offset(math.sin(sun.turn), -math.cos(sun.turn));
    final edge = Rect.fromCircle(center: planetCenter, radius: planetRadius);
    canvas.drawCircle(
      planetCenter,
      planetRadius,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment(toSun.dx, toSun.dy),
          end: Alignment(-toSun.dx, -toSun.dy),
          colors: [
            sun.color.withValues(alpha: 0.28),
            sun.color.withValues(alpha: 0),
            const Color(0xFF10131F).withValues(alpha: 0.5),
          ],
          stops: const [0, 0.24, 0.7],
        ).createShader(edge),
    );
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
      old.time != time ||
      old.look != look ||
      old.extras != extras ||
      old.sun != sun;
}
