part of "heist.dart";

/// The place around the vault. At night a dark blue room with light falling
/// in from the left; by day a drafting table in raking sun.
extension _Room on _Frame {
  void room(double turned) {
    final lamp = Offset(462 + 220 * turned, 210 + 184 * turned);
    c.drawPaint(
      Paint()
        ..shader = ui.Gradient.radial(
          lamp,
          1530,
          dark
              ? const [
                  Color(0xFF4272BC),
                  Color(0xFF29296B),
                  _night,
                  Color(0xFF04051D),
                ]
              : const [
                  Color(0xFFFFFBF0),
                  Color(0xFFF4F1EA),
                  Color(0xFFDDE5F6),
                  Color(0xFFB7C6EC),
                ],
          const [0, .32, .72, 1],
        ),
    );
    if (!dark) draftingLines(-120 * turned);
    c
      ..save()
      ..translate(-170 * turned, 0)
      ..skew(-.74, 0);
    for (final x in [490.0, 600.0, 1180.0, 2040.0]) {
      c.drawRect(
        Rect.fromLTWH(x, -20, x == 600 ? 505 : 60, 1140),
        p..color = dark ? const Color(0x1488D2FF) : const Color(0x8CFFFFFF),
      );
    }
    c.restore();
  }

  void draftingLines(double shift) {
    final fine = Path();
    final strong = Path();
    for (var i = 0; i < 60; i++) {
      (i % 5 == 0 ? strong : fine)
        ..moveTo(shift + i * 48, 0)
        ..lineTo(shift + i * 48, 1080)
        ..moveTo(0, i * 48.0 + 12)
        ..lineTo(1920, i * 48.0 + 12);
    }
    for (final (path, alpha) in [(fine, .10), (strong, .2)]) {
      c.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = _cobalt.withValues(alpha: alpha),
      );
    }
  }
}
