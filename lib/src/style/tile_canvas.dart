import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/src/style/sky_look.dart";

/// The basic strokes of a tile world: its sky, single tiles, mosaic discs
/// of tiles and dashed beams.
///
/// Each stroke is a pure function of its arguments, so a painter that
/// passes a time from a signal draws the same picture for the same moment
/// every time, which keeps seeks and golden images exact.
extension TileCanvas on Canvas {
  /// The sky of [look] over [rect]: a gradient from [SkyLook.skyTop] at
  /// the top to [SkyLook.skyBottom] at the bottom.
  void drawSky(Rect rect, SkyLook look) => drawRect(
    rect,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [look.skyTop, look.skyBottom],
      ).createShader(rect),
  );

  /// One tile of [side] centred on [at] in [color], turned by [turn]
  /// radians; a square's corners are rounded by [round] of its side.
  ///
  /// Draws the [TileShape.solid] shapes, which fill the whole side, and
  /// throws an [ArgumentError] for any other shape.
  void drawTile(
    Offset at,
    double side,
    Color color, {
    TileShape shape = TileShape.square,
    double turn = 0,
    double round = 0.25,
  }) {
    final paint = Paint()..color = color;
    final half = side / 2;
    save();
    translate(at.dx, at.dy);
    rotate(turn);
    switch (shape) {
      case TileShape.square:
        drawRRect(
          RRect.fromLTRBR(
            -half,
            -half,
            half,
            half,
            Radius.circular(side * round),
          ),
          paint,
        );
      case TileShape.circle:
        drawCircle(Offset.zero, half, paint);
      case TileShape.diamond:
        drawPath(
          Path()
            ..moveTo(0, -half)
            ..lineTo(half, 0)
            ..lineTo(0, half)
            ..lineTo(-half, 0)
            ..close(),
          paint,
        );
      case TileShape.quarter ||
          TileShape.half ||
          TileShape.ring ||
          TileShape.bits:
        throw ArgumentError.value(shape, "shape", "not a solid tile shape");
    }
    restore();
  }

  /// A mosaic disc of [radius] around [center] on a [base] colour:
  /// rounded tiles of [tile] pitch, shifted right by [shift], each given
  /// its colour and side by [tileAt] for the centre of its cell. A tile's
  /// corners are rounded by [round] of its side. Only cells inside
  /// [visible] are drawn, so a disc far larger than the screen stays cheap.
  void drawMosaic({
    required Offset center,
    required double radius,
    required double tile,
    required Color base,
    required (Color, double) Function(Offset cell) tileAt,
    required Rect visible,
    double shift = 0,
    double round = 0.4,
  }) {
    final disc = Rect.fromCircle(center: center, radius: radius);
    final area = disc.intersect(visible.inflate(tile));
    if (area.isEmpty) return;
    save();
    clipPath(Path()..addOval(disc));
    drawRect(area, Paint()..color = base);
    final offset = shift % tile;
    final top = disc.top + ((area.top - disc.top) / tile).floor() * tile;
    final left = disc.left + ((area.left - disc.left) / tile).floor() * tile;
    for (var y = top; y < area.bottom; y += tile) {
      for (var x = left - tile; x < area.right; x += tile) {
        final cell = Offset(x + offset + tile / 2, y + tile / 2);
        final (color, side) = tileAt(cell);
        drawTile(cell, side, color, round: round);
      }
    }
    restore();
  }

  /// A beam of short dashes flowing from [from] towards [to] as [time]
  /// goes on, reaching [growth] of the way.
  ///
  /// Each dash is [dash] long and [width] wide, a new one starts every
  /// [spacing], and the dashes travel [speed] units a second.
  void drawBeam(
    Offset from,
    Offset to,
    double time,
    Color color, {
    double growth = 1,
    double width = 6,
    double dash = 3,
    double spacing = 18,
    double speed = 48,
  }) {
    final along = (to - from) * growth;
    final length = along.distance;
    if (length == 0) return;
    final unit = along / length;
    final paint = Paint()
      ..color = color
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;
    for (var at = (time * speed) % spacing; at < length; at += spacing) {
      drawLine(
        from + unit * at,
        from + unit * math.min(at + dash, length),
        paint,
      );
    }
  }
}
