import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/style.dart";

/// A home router on a cable, the wired link's stand in for the satellite,
/// drawn in the deck's tile style: a rounded body in [SkyLook.ink], two
/// antennas with accent tips, a row of status lights in the palette's
/// colours that blink to [time] seconds, and a cable running down to a
/// plug in the wall. Centred on [at] and about as wide as the scene's
/// satellite, so a pointer meant for one reaches the other; everything
/// faded by [alpha].
void drawRouter(
  Canvas canvas,
  Offset at,
  SkyLook look, {
  required double time,
  double alpha = 1,
}) {
  Paint fill(Color color) =>
      Paint()..color = color.withValues(alpha: color.a * alpha);
  final ink = fill(look.ink);
  canvas
    ..save()
    ..translate(at.dx, at.dy)
    ..scale(1.6);

  // The cable leaves the router's left side and curls down to its plug.
  canvas
    ..drawPath(
      Path()
        ..moveTo(-30, 4)
        ..cubicTo(-46, 4, -44, 24, -56, 24),
      Paint()
        ..color = look.shapes[4].withValues(alpha: alpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.4
        ..strokeCap = StrokeCap.round,
    )
    ..drawTile(
      const Offset(-60, 24),
      9,
      look.shapes[4].withValues(alpha: alpha),
      round: 0.3,
    );

  // Two antennas lean outwards, each with a tile at its tip.
  for (final side in const [-1.0, 1.0]) {
    canvas
      ..drawLine(
        Offset(20 * side, -8),
        Offset(25 * side, -25),
        Paint()
          ..color = look.ink.withValues(alpha: alpha)
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round,
      )
      ..drawTile(
        Offset(25.5 * side, -27),
        7,
        look.shapes[3].withValues(alpha: alpha),
        turn: math.pi / 4,
        round: 0.3,
      );
  }

  canvas.drawRRect(
    RRect.fromLTRBR(-30, -10, 30, 12, const Radius.circular(7)),
    ink,
  );
  // Its lights blink out of step, as a busy router's do.
  for (var index = 0; index < 4; index++) {
    final blink = 0.5 + 0.5 * math.sin(time * 2.4 + index * 1.9);
    canvas.drawTile(
      Offset(-15 + index * 10.0, 1),
      5.5,
      look.shapes[index].withValues(alpha: alpha * (0.55 + 0.45 * blink)),
      round: 0.35,
    );
  }
  canvas.restore();
}
