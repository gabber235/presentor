import "package:material_ui/material_ui.dart";
import "package:presentor/style.dart";

/// The laser links between satellites, as the title's planet draws them,
/// and the flash that lights them all at a reconfiguration, as scene 10
/// shows it.
extension LaserLinkCanvas on Canvas {
  /// Faint laser links between the satellites of every pair in [links].
  void drawLasers(Iterable<(Offset, Offset)> links, SkyLook look) {
    final faint = Paint()
      ..color = look.ink.withValues(alpha: look.dark ? 0.16 : 0.10)
      ..strokeWidth = 2;
    for (final (a, b) in links) {
      drawLine(a, b, faint);
    }
  }

  /// Every link in [links] and a halo round every satellite in
  /// [satellites], lit as far as [flash] says, from 0 (dark) to 1. A halo
  /// is [halo] wide and swells by [swell] at the flash's height.
  void drawLinkFlash(
    Iterable<(Offset, Offset)> links,
    Iterable<Offset> satellites,
    SkyLook look,
    double flash, {
    double halo = 22,
    double swell = 14,
  }) {
    if (flash <= 0) return;
    final glow = Paint()
      ..color = look.beam.withValues(alpha: 0.9 * flash)
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    for (final (a, b) in links) {
      drawLine(a, b, glow);
    }
    final ring = Paint()..color = look.beam.withValues(alpha: 0.35 * flash);
    for (final satellite in satellites) {
      drawCircle(satellite, halo + swell * flash, ring);
    }
  }
}
