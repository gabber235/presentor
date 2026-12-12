/// Starlink's 15 second clock: a minute dial with a grape mark at every
/// reconfiguration and a hand at the seconds past the minute.
///
/// Scene 10 introduces it and the scenes after it show it again, so every
/// scene draws it with [StarlinkClockDial.drawStarlinkDial] and it looks
/// the same wherever it is.
library;

import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:starlink/sky/flight_art.dart";
import "package:starlink/sky/packet_path.dart";

extension StarlinkClockDial on Canvas {
  /// The clock centred on [centre] with a dial of [radius], its hand at
  /// [seconds] past the minute, all at [alpha].
  ///
  /// The second of each reconfiguration mark shows as far as [labelOf]
  /// says for the mark's index (0 to 3), fully without it. The mark of
  /// reconfiguration [latest] (0 to 3, or none) swells by [flash], for the
  /// moment it has just passed.
  void drawStarlinkDial(
    FlightArt art, {
    required Offset centre,
    required double radius,
    required double seconds,
    required TextStyle label,
    double alpha = 1,
    double Function(int index)? labelOf,
    int? latest,
    double flash = 0,
  }) {
    if (alpha <= 0) return;
    final look = art.look;
    drawCircle(
      centre,
      radius,
      Paint()
        ..color = look.ink.withValues(alpha: 0.22 * alpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7,
    );
    for (final (index, mark) in reconfigurations.indexed) {
      final angle = dialAngle(mark.toDouble());
      final towards = Offset(math.cos(angle), math.sin(angle));
      drawCircle(
        centre + towards * radius,
        10 + (latest == index ? 9 * flash : 0),
        Paint()..color = look.shapes[3].withValues(alpha: alpha),
      );
      final shown = (labelOf?.call(index) ?? 1).clamp(0.0, 1.0) * alpha;
      if (shown > 0) {
        // The label keeps the same gap from its dot on every side, however
        // wide it is.
        final size = label.measure(":$mark");
        final half =
            (towards.dx.abs() * size.width + towards.dy.abs() * size.height) /
            2;
        art.text(
          this,
          ":$mark",
          label.copyWith(color: look.ink.withValues(alpha: shown)),
          centre + towards * (radius + 10 + 16 + half),
        );
      }
    }
    final hand = dialAngle(seconds);
    final ink = Paint()
      ..color = look.ink.withValues(alpha: alpha)
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round;
    this
      ..drawLine(
        centre,
        centre + Offset(math.cos(hand), math.sin(hand)) * radius * 0.72,
        ink,
      )
      ..drawCircle(centre, 8, ink);
  }
}
