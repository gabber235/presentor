part of "fold_in_half.dart";

const _cream = Color(0xfff2eee3);
const _ink = Color(0xff16180f);
const _yellow = Color(0xffffd525);
const _red = Color(0xfff3462b);
const _blue = Color(0xff2048ae);
const _white = Color(0xfffffefa);
const _green = Color(0xff006f51);
const _sky = Color(0xffb5def1);
const _shade = Color(0x2916180f);
const _hand = Color(0xffae5131);
const _thumb = Color(0xffd97142);
const _nail = Color(0xffffbc96);

double _mix(double a, double b, double t) => a + (b - a) * t;

extension _Time on double {
  double between(double a, double b) => ((this - a) / (b - a)).clamp(0, 1);
}

extension _Paper on Offset {
  Rect sheet(double width, [double aspect = sqrt2]) =>
      Rect.fromCenter(center: this, width: width, height: width * aspect);
}

extension _Press on Canvas {
  void mark(Offset p, Color color) {
    final hair = Paint()
      ..color = color
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    drawCircle(p, 12, hair);
    drawLine(p - const Offset(22, 0), p + const Offset(22, 0), hair);
    drawLine(p - const Offset(0, 22), p + const Offset(0, 22), hair);
  }

  void type(
    String word,
    Offset baseline,
    double em, {
    Color color = _ink,
    bool italic = false,
    double? width,
  }) {
    final text = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: word,
        style: TextStyle(
          fontFamily: "Bloom",
          package: "fold_in_half",
          fontSize: 200,
          fontWeight: FontWeight.bold,
          fontStyle: italic ? FontStyle.italic : FontStyle.normal,
          letterSpacing: word.startsWith("A") ? -3 : -11,
          color: color,
        ),
      ),
    )..layout();
    save();
    translate(baseline.dx, baseline.dy);
    scale(min(em / 200, (width ?? double.infinity) / text.width));
    text.paint(
      this,
      Offset(
        -text.width / 2 - 5,
        -text.computeDistanceToActualBaseline(TextBaseline.alphabetic),
      ),
    );
    restore();
    text.dispose();
  }

  void block(Rect r, Color color) => drawRect(r, Paint()..color = color);

  void flower(Offset p, double scaleBy) {
    save();
    translate(p.dx, p.dy);
    scale(scaleBy);
    rotate(pi / 20);
    final petal = Paint()..color = _red;
    for (var i = 0; i < 10; i++) {
      drawOval(const Rect.fromLTRB(-51, -228, 51, -10), petal);
      rotate(pi / 5);
    }
    drawCircle(Offset.zero, 89, Paint()..color = _ink);
    drawCircle(Offset.zero, 38, Paint()..color = _yellow);
    restore();
  }

  void printFace(Rect sheet, Color stock, {double impression = 1}) {
    block(sheet, stock);
    light(sheet);
    save();
    clipRect(sheet);
    translate(sheet.center.dx, sheet.center.dy);
    scale(sheet.width / 600);
    final bottom = 300 * sheet.height / sheet.width;
    final short = bottom < 400;
    final y = short ? 38.0 : -14.0;
    if (impression > 0) {
      block(
        Rect.fromLTRB(-12, y, 12, bottom),
        _ink.withValues(alpha: impression),
      );
      final leaf = Paint()..color = _green.withValues(alpha: impression);
      save();
      translate(0, bottom - 424);
      drawPath(
        Path()
          ..moveTo(-12, 375)
          ..quadraticBezierTo(-251, 368, -259, 157)
          ..quadraticBezierTo(-11, 156, -12, 375),
        leaf,
      );
      drawPath(
        Path()
          ..moveTo(12, 320)
          ..quadraticBezierTo(17, 143, 257, 98)
          ..quadraticBezierTo(255, 311, 12, 320),
        leaf,
      );
      restore();
    }
    flower(Offset(0, y * impression), _mix(.8, short ? .8 : 1, impression));
    if (impression > 0) {
      type(
        "Bloom",
        Offset(0, -bottom + (short ? 110 : 145)),
        short ? 104 : 190,
        color: _ink.withValues(alpha: impression),
      );
    }
    restore();
  }

  void around(Offset pivot, double angle, void Function() draw) {
    save();
    translate(pivot.dx, pivot.dy);
    rotate(angle);
    translate(-pivot.dx, -pivot.dy);
    draw();
    restore();
  }
}
