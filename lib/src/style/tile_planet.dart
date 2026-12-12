import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/src/style/sky_look.dart";
import "package:presentor/src/style/tile_canvas.dart";

/// A planet made of tiles: a mosaic disc of sea and land that slowly
/// turns, its sea tiles lit by passing waves.
///
/// Everything is a pure function of a time in seconds, so a painter that
/// reads the time from a [ClockSignal] draws the same planet for the same
/// moment on every frame, seek and golden image.
///
/// ```dart
/// const planet = TilePlanet(center: Offset(1596, 1296), radius: 564);
/// planet.draw(canvas, SkyLook.of(context), time: time, visible: view);
/// ```
@immutable
class TilePlanet {
  /// A planet of [radius] around [center].
  const TilePlanet({
    required this.center,
    required this.radius,
    this.tile = 34,
    this.gap = 6,
    this.spin = 7,
  });

  /// Where the planet's centre is.
  final Offset center;

  /// How far the planet reaches from [center].
  final double radius;

  /// The pitch of the planet's tiles.
  final double tile;

  /// How much smaller a tile is than its pitch, so the sea shows between.
  final double gap;

  /// How fast the planet turns, in units a second; the land drifts right.
  final double spin;

  /// How far the planet has turned at [time].
  double spinAt(double time) => time * spin;

  /// Whether the tile at [cell] shows land at [time].
  bool isLand(Offset cell, double time) {
    final x = cell.dx - spinAt(time);
    final n =
        math.sin(x * 0.0092) +
        math.cos(cell.dy * 0.0108) +
        math.sin((x + cell.dy) * 0.005);
    return n > 0.7;
  }

  /// A point on the planet [inset] below its surface, [turn] radians
  /// clockwise of its top.
  Offset onSurface(double turn, {double inset = 0}) =>
      center + Offset(math.sin(turn), -math.cos(turn)) * (radius - inset);

  /// Draws the planet at [time] in the colours of [look], leaving out the
  /// tiles outside [visible].
  void draw(
    Canvas canvas,
    SkyLook look, {
    required double time,
    required Rect visible,
  }) => canvas.drawMosaic(
    center: center,
    radius: radius,
    tile: tile,
    base: look.ocean,
    shift: spinAt(time),
    visible: visible,
    tileAt: (cell) => (
      isLand(cell, time) ? look.land : look.wave(tileWaveAt(cell, time)),
      tile - gap,
    ),
  );
}

/// How high the wave over a sea tile at [cell] is at [time], from 0 to 1.
///
/// The waves roll slowly from right to left across any mosaic; a sea tile
/// coloured by it shimmers instead of standing still.
double tileWaveAt(Offset cell, double time) =>
    0.5 + 0.5 * math.sin(cell.dx * 0.017 + cell.dy * 0.01 - time * 0.9);
