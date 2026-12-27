part of "fold_in_half.dart";

extension _Hinge on Canvas {
  void outline(Rect r, {Color color = _ink, double weight = 3}) {
    final stroke = Paint()
      ..color = color
      ..strokeWidth = weight;
    for (final (start, end) in [
      (r.topLeft, r.topRight),
      (r.topRight, r.bottomRight),
      (r.bottomRight, r.bottomLeft),
      (r.bottomLeft, r.topLeft),
    ]) {
      final n = ((end - start).distance / 25).ceil();
      for (var i = 0; i < n; i++) {
        drawLine(
          Offset.lerp(start, end, i / n)!,
          Offset.lerp(start, end, (i + .54) / n)!,
          stroke,
        );
      }
    }
  }

  void hinge(
    Rect r,
    double turn, {
    required VoidCallback front,
    required ValueChanged<Rect> back,
    bool creased = false,
  }) {
    if (turn == 0) {
      front();
      if (creased) crease(r);
      return;
    }
    final mid = r.center.dy;
    final fixed = Rect.fromLTRB(r.left, r.top, r.right, mid);
    final moving = Rect.fromLTRB(r.left, mid, r.right, r.bottom);
    final drop = turn.projection;
    final height = turn.rise * moving.height;
    final offset = height * .19;
    if (turn < 1) {
      save();
      clipRect(fixed);
      front();
      restore();
    }
    if (height > .001) {
      final tip = Offset(height * .46, moving.height * drop + height * .34);
      drawPath(
        Path()
          ..moveTo(r.left, mid)
          ..lineTo(r.right, mid)
          ..lineTo(r.right + tip.dx, mid + tip.dy)
          ..lineTo(r.left + tip.dx, mid + tip.dy)
          ..close(),
        Paint()
          ..color = _ink.withValues(alpha: .36 * sqrt(turn.rise))
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 3 + height * .058),
      );
    }
    if (drop.abs() > .00001) {
      save();
      translate(r.left, mid);
      transform(
        (Matrix4.identity()
              ..setEntry(0, 1, (drop < 0 ? -1 : 1) * offset / moving.height)
              ..setEntry(1, 1, drop.abs()))
            .storage,
      );
      translate(-r.left, -mid);
      final face = drop < 0 ? fixed : moving;
      final edge = drop < 0 ? face.top : face.bottom;
      final curl = (mid - edge) * .075 * turn.rise;
      final hem = Path()
        ..moveTo(r.left, edge + curl)
        ..quadraticBezierTo(r.center.dx, edge - curl, r.right, edge + curl);
      final flap = Path.from(hem)
        ..lineTo(r.right, mid)
        ..lineTo(r.left, mid)
        ..close();
      save();
      clipPath(flap);
      if (drop < 0) {
        back(face);
      } else {
        front();
      }
      if (turn < 1) {
        drawRect(
          face,
          Paint()
            ..shader = ui.Gradient.linear(
              Offset(0, mid),
              Offset(0, edge),
              [
                _ink.withValues(alpha: .29 * turn.rise),
                _ink.withValues(alpha: .065 * turn.rise),
                _white.withValues(alpha: .20 * turn.rise),
                _ink.withValues(alpha: .12 * turn.rise),
              ],
              const [0, .28, .84, 1],
            ),
        );
      }
      restore();
      drawPath(
        hem,
        Paint()
          ..color = _white.withValues(alpha: .78 * turn.rise)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5,
      );
      restore();
    }
    drawLine(
      fixed.bottomLeft,
      fixed.bottomRight,
      Paint()
        ..strokeWidth = 4 + turn.rise * 4
        ..color = _ink.withValues(alpha: .68),
    );
    drawLine(
      fixed.bottomLeft.translate(0, -3),
      fixed.bottomRight.translate(0, -3),
      Paint()
        ..strokeWidth = 2
        ..color = _cream.withValues(alpha: .73),
    );
  }

  void crease(Rect r) {
    final band = Rect.fromCenter(
      center: r.center,
      width: r.width,
      height: r.height * .067,
    );
    drawRect(
      band,
      Paint()
        ..shader = ui.Gradient.linear(
          band.topCenter,
          band.bottomCenter,
          const [
            Color(0x0016180f),
            Color(0x2d16180f),
            Color(0x80fffefa),
            Color(0x00fffefa),
          ],
          const [0, .49, .53, 1],
        ),
    );
  }
}
