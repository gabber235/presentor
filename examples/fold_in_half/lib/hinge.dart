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
  }) {
    if (turn == 0) {
      front();
      return;
    }
    final mid = r.center.dy;
    final fixed = Rect.fromLTRB(r.left, r.top, r.right, mid);
    final moving = Rect.fromLTRB(r.left, mid, r.right, r.bottom);
    final drop = turn.projection;
    final height = turn.rise * moving.height;
    final offset = height * .19;
    save();
    clipRect(fixed);
    front();
    restore();
    if (height > 0) {
      final tip = Offset(height * .42, moving.height * drop + height * .31);
      drawPath(
        Path()
          ..moveTo(r.left, mid)
          ..lineTo(r.right, mid)
          ..lineTo(r.right + tip.dx, mid + tip.dy)
          ..lineTo(r.left + tip.dx, mid + tip.dy)
          ..close(),
        Paint()..color = _ink.withValues(alpha: .21 * turn.rise),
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
      clipRect(face, doAntiAlias: false);
      if (drop < 0) {
        back(face);
      } else {
        front();
      }
      block(face, _ink.withValues(alpha: .105 * turn.rise));
      restore();
    }
    if (turn > 0) {
      drawLine(
        fixed.bottomLeft,
        fixed.bottomRight,
        Paint()
          ..strokeWidth = 2 + turn.rise * 3
          ..color = _ink,
      );
    }
  }
}
