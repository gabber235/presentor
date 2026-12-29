import "dart:math";
import "dart:ui";

import "chart.dart";
import "space.dart";

/// A rough stand in for the panel at night: only where things are and how the
/// light falls. It makes way for a traced picture.
extension RoughPanel on Canvas {
  static const _face = -.46;
  static const _dials = [
    (-.27, .565, .043, 2.2),
    (-.165, .565, .043, 3.9),
    (-.06, .565, .043, 1.1),
    (-.27, .455, .043, 5.2),
    (-.165, .455, .043, .6),
    (-.06, .455, .043, 4.1),
  ];
  static const _fuel = [(.30, .575, -2.02, 1.3), (.30, .497, -1.93, 0.0)];

  void panel(Lens own, double seconds) {
    final dark = Paint()..color = const Color(0xFF07080D);
    onChart(
      own,
      const V3(0, 0, .15),
      const V3(1, 0, 0),
      const V3(0, -1, 0),
      () => drawRect(const Rect.fromLTRB(-.56, .3, .56, 1.5), dark),
    );
    for (final x in const [-.54, .54]) {
      onChart(
        own,
        V3(x, 0, 0),
        const V3(0, 1, 0),
        const V3(0, 0, -1),
        () => drawRect(
          const Rect.fromLTRB(-1.5, -.66, -.4, -.1),
          Paint()..color = const Color(0xFF0A0C14),
        ),
      );
    }
    onChart(
      own,
      const V3(0, _face, 0),
      const V3(1, 0, 0),
      const V3(0, 0, -1),
      () => _panel(seconds),
    );
  }

  void _panel(double seconds) {
    drawRect(
      const Rect.fromLTRB(-.56, -.695, .56, -.12),
      Paint()
        ..shader = Gradient.radial(
          const Offset(.12, -.62),
          .62,
          const [Color(0xFF4A2A1C), Color(0xFF24160F), Color(0xFF0B0908)],
          const [0, .45, 1],
        ),
    );
    for (final (x, z, size, turn) in _dials) {
      _dial(Offset(x, -z), size, turn, 60, 0, 2 * pi, warm: .5);
    }
    for (final (x, z, turn, from) in _fuel) {
      _dial(
        Offset(x, -z),
        .029,
        turn + .035 * sin(seconds * 1.3 + from) + .02 * sin(seconds * 2.9),
        8,
        -2.1,
        2.1,
        warm: 1,
      );
    }
  }

  void _dial(
    Offset at,
    double size,
    double turn,
    int parts,
    double from,
    double to, {
    required double warm,
  }) {
    Offset out(double a, double far) =>
        at + Offset(sin(a), -cos(a)) * (size * far);
    drawCircle(at, size * 1.2, Paint()..color = const Color(0xFF0D0A09));
    drawCircle(
      at,
      size,
      Paint()
        ..shader = Gradient.radial(at - Offset(0, size * .5), size * 1.7, [
          Color.lerp(const Color(0xFF1C1411), const Color(0xFF5A3218), warm)!,
          const Color(0xFF120D0B),
        ]),
    );
    final mark = Paint()
      ..color = Color.lerp(
        const Color(0xFF9A7048),
        const Color(0xFFFFC98A),
        warm,
      )!
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i <= parts; i++) {
      final a = from + (to - from) * i / parts;
      final big = parts == 8 ? i.isEven : i % 5 == 0;
      drawLine(
        out(a, .92),
        out(a, big ? .72 : .81),
        mark..strokeWidth = size * (big ? .045 : .022),
      );
    }
    if (parts == 8) {
      drawLine(
        out(from, .94),
        out(from, .66),
        Paint()
          ..color = const Color(0xFFE0402A)
          ..strokeWidth = size * .075,
      );
    }
    drawLine(out(turn, -.16), out(turn, .74), mark..strokeWidth = size * .07);
    drawCircle(at, size * .13, Paint()..color = const Color(0xFF2A1D15));
  }
}
