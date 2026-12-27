part of "fold_in_half.dart";

void _poster(_Table t) {
  final lift = t.ref.watch(_lift);
  final order = t.ref.watch(_order);
  final r = t.printCentre.sheet(t.printWidth);
  t.draw((c) => t.poster(c, lift, order));
  t.control(
    r,
    "Fold it in half. Straighten the Bloom poster",
    t.next,
    drag: (p) =>
        t.move(_lift, ((r.bottom - p.dy) / r.height * 4).clamp(0, 1), 0),
    release: () => t.move(_lift, 0),
    adjust: (d) => t.move(_lift, d > 0 ? 1 : 0),
  );
}

extension _Poster on _Table {
  void poster(Canvas c, double lift, double order, {double withdraw = 0}) {
    final r = printCentre.sheet(printWidth);
    final em = tall ? min(275.0, h * .145) : min(282.0, w * .155);
    final p = heading;
    c.type("Fold it", p.translate(0, -.17 * em), em);
    c.type("in half.", p.translate(0, .74 * em), em, italic: true);
    c.around(r.center, (1 - order) * 7 * pi / 180, () {
      final hem = r.height * .102 * lift;
      c.contact(
        Rect.fromLTRB(r.left, r.top, r.right, r.bottom - hem),
        lift: hem,
      );
      c.save();
      c.clipRect(Rect.fromLTRB(r.left, r.top, r.right, r.bottom - hem));
      c.printFace(r, _yellow);
      c.light(r);
      c.restore();
      if (hem > 0) {
        final fold = Rect.fromLTRB(
          r.left,
          r.bottom - hem * 2,
          r.right,
          r.bottom - hem,
        );
        final flap = Path()
          ..moveTo(r.left, fold.bottom)
          ..lineTo(r.right, fold.bottom)
          ..lineTo(r.right, fold.top + hem * .52)
          ..quadraticBezierTo(
            fold.center.dx,
            fold.top - hem * .53,
            r.left,
            fold.top + hem * .52,
          )
          ..close();
        c.drawPath(
          flap.shift(Offset(0, -hem * .12)),
          Paint()
            ..color = _shade
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, 1 + hem * .08),
        );
        c.drawPath(
          flap,
          Paint()
            ..shader = ui.Gradient.linear(
              fold.topCenter,
              fold.bottomCenter,
              const [Color(0xfffca181), _red, Color(0xff9f2313)],
              const [0, .54, 1],
            ),
        );
      }
    });
    if (order == 0 || withdraw >= 1) return;
    final ticket = Offset(
      _mix(w + 230, min(w - 165, r.right + 93), order),
      r.bottom - r.height * .19,
    );
    c.save();
    c.translate(ticket.dx + w * withdraw, ticket.dy);
    c.rotate(-.16);
    c.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-17, -44, 550, 84),
        const Radius.circular(42),
      ),
      Paint()..color = _hand,
    );
    c.block(const Rect.fromLTWH(-70, -99, 140, 198), _sky);
    c.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(10, 2, 500, 91),
        const Radius.circular(46),
      ),
      Paint()..color = _thumb,
    );
    c.drawOval(const Rect.fromLTWH(25, 18, 64, 52), Paint()..color = _nail);
    c.restore();
  }
}
