part of "fold_in_half.dart";

final _draw = Signal.constant(0.0, debugLabel: "unit square");
final _swing = Signal.constant(0.0, debugLabel: "compass");

Iterable<Script> _measure(AnimationRef ref) sync* {
  yield ref.stage("side", (ref) sync* {
    ref.say("Call the side of this square one.");
    yield _draw(1, 930.ms, curve: Curves.easeInOut);
  });
  yield ref.stage("diagonal", (ref) sync* {
    ref.say(
      "The distance across it, from corner to corner, is the square root of two. Swing that line down. There's our long edge.",
    );
    yield _swing(1, 1100.ms, curve: Curves.easeInOut);
  });
}

extension _Compass on _Table {
  double get unit => tall ? min(635, h * .42) : min(615, w * .334);
  Offset get pin => tall
      ? at(.5, .62).translate(-unit / sqrt2, unit / 2)
      : at(.315, .505).translate(-unit / sqrt2, unit / 2);
  Offset get answer => tall ? at(.5, .194) : at(.751, .49);
  double get figure => tall ? min(h * .204, 410) : min(408, w * .25);

  void diagonal(Canvas c, double sweep, {double appear = 1}) {
    final r = Rect.fromLTWH(pin.dx, pin.dy - unit, unit, unit);
    final arm = unit * sqrt2;
    final position = Offset.fromDirection((sweep - 1) * pi / 4, arm);
    final sheet = Rect.fromLTRB(r.left, r.top, pin.dx + position.dx, pin.dy);
    c.block(sheet.translate(11, 14), _shade);
    c.block(sheet, _yellow);
    c.block(r, _blue);
    c.drawPath(
      Path()
        ..moveTo(pin.dx, pin.dy)
        ..lineTo(r.right, r.top)
        ..lineTo(r.right, r.bottom)
        ..close(),
      Paint()..color = const Color(0xff153688),
    );
    c.type("1", r.topCenter.translate(0, -unit * .08), unit * .2, italic: true);
    final line = Paint()
      ..strokeWidth = unit * .013
      ..color = _white;
    final red = Paint()..color = _red;
    final ink = Paint()..color = _ink;
    for (var i = 0; i < 32 * sweep; i++) {
      final a = (i / 32 - 1) * pi / 4;
      c.drawLine(
        pin + Offset.fromDirection(a, arm),
        pin + Offset.fromDirection(a + .013, arm),
        ink..strokeWidth = unit * .007,
      );
    }
    c.drawLine(pin, pin + position * appear, line);
    c.drawLine(pin, sheet.bottomRight, ink..strokeWidth = unit * .012);
    c.drawCircle(pin, unit * .024, ink);
    c.drawCircle(pin + position * appear, unit * .033, red);
    if (sweep > 0) c.drawCircle(r.topRight, unit * .021, red);
    final em = figure;
    final p = answer.translate(0, em * .34);
    final color = _ink.withValues(alpha: appear);
    c.type("2", p.translate(.245 * em, 0), em, color: color);
    c.save();
    c.translate(p.dx, p.dy);
    c.scale(em);
    c.drawPath(
      Path()
        ..moveTo(-.52, -.4)
        ..lineTo(-.425, -.4)
        ..lineTo(-.287, -.035)
        ..lineTo(-.04, -.78)
        ..lineTo(.51, -.78),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .032
        ..color = color,
    );
    c.restore();
  }
}

void _diagonal(_Table t) {
  final draw = t.ref.watch(_draw);
  final swing = t.ref.watch(_swing);
  final match = t.ref.watch(_align);
  t.draw((c) {
    if (draw < 1) {
      final align = draw.between(0, .27);
      final move = draw.between(.27, .8);
      final r = Rect.lerp(
        t.aligned,
        Rect.fromLTWH(t.pin.dx, t.pin.dy - t.unit, t.unit, t.unit),
        move,
      )!;
      if (align < 1) {
        t.impressions(c, 1, _mix(match, 1, align), 1);
        return;
      }
      if (move < 1) {
        c.save();
        c.clipRect(r);
        c.printFace(
          r.bottomCenter.translate(0, -r.width / sqrt2).sheet(r.width),
          _sky,
        );
        c.block(r, _blue.withValues(alpha: move));
        c.restore();
        return;
      }
    }
    t.diagonal(c, swing, appear: draw.between(.8, 1));
  });
  t.control(
    Rect.fromLTRB(
      t.pin.dx - 45,
      t.pin.dy - t.unit - 75,
      t.pin.dx + t.unit * sqrt2 + 55,
      t.pin.dy + 75,
    ),
    "Swing the diagonal of length square root of two",
    () {
      if (t.show?.position.value.stage == 0) {
        t.next();
        return;
      }
      t.move(_swing, swing < 1 ? 1 : 0, 700);
    },
    drag: (p) =>
        t.move(_swing, (1 + (p - t.pin).direction * 4 / pi).clamp(0, 1), 0),
    adjust: (d) => t.move(_swing, (swing + d * .1).clamp(0, 1)),
  );
}
