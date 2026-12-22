import "dart:math";

import "package:flutter/foundation.dart";
import "package:flutter/rendering.dart";
import "package:presentor/presentor.dart";

/// Draws a section of a recording in normalized source coordinates.
class StudioWavePainter extends CustomPainter {
  /// Uses the same samples in the clip inspector and the timeline.
  const StudioWavePainter({
    required this.color,
    required this.peaks,
    required this.from,
    required this.to,
    this.strokeWidth = 1,
    this.fading,
  });

  /// How tall [level] of the full volume is drawn, as a share of the height:
  /// quiet parts taller than they are, so they can be seen.
  static double lifted(double level) => pow(level, .65).toDouble();

  /// The placed clip whose fades shape the wave, or null to draw the sound
  /// as it is.
  final PlacedClip? fading;

  /// Thickness of each peak in logical pixels.
  final double strokeWidth;

  /// Ink for the recording.
  final Color color;

  /// Peak amplitudes across the whole recording.
  final List<double> peaks;

  /// First position as a fraction of the source length.
  final double from;

  /// Exclusive end as a fraction of the source length.
  final double to;

  @override
  void paint(Canvas canvas, Size size) {
    if (peaks.isEmpty || to <= from) return;
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth;
    final middle = size.height / 2;
    final visible = canvas.getLocalClipBounds().intersect(Offset.zero & size);
    final plays = fading == null ? Duration.zero : fading!.end - fading!.start;
    for (var x = (visible.left / 2).floor() * 2.0; x < visible.right; x += 2) {
      final at = from + (to - from) * x / size.width;
      final first = (at * peaks.length).floor().clamp(0, peaks.length - 1);
      final end = min(
        peaks.length,
        ((at + (to - from) * 2 / size.width) * peaks.length).ceil(),
      );
      var peak = peaks[first];
      for (var i = first + 1; i < end; i++) {
        peak = max(peak, peaks[i]);
      }
      if (fading case final placed?) {
        peak *= placed.levelAt(plays * (x / size.width).clamp(0, 1));
      }
      final half = max(.5, lifted(peak) * (size.height / 2 - 2));
      canvas.drawLine(
        Offset(x, middle - half),
        Offset(x, middle + half),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(StudioWavePainter oldDelegate) =>
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.color != color ||
      oldDelegate.peaks != peaks ||
      oldDelegate.from != from ||
      oldDelegate.to != to ||
      !listEquals(oldDelegate.fading?.fades, fading?.fades);
}
