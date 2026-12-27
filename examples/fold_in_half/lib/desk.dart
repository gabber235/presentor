part of "fold_in_half.dart";

const _clay = Color(0xffc93722);
const _mint = Color(0xffa6d9cd);
const _night = Color(0xff112553);
const _pine = Color(0xff075b47);
const _lime = Color(0xffb7fa8f);

class _Desk extends _Art {
  _Desk(_Table table)
    : contrast = table.contrast,
      super(table.scale, table.desk);
  final Color contrast;

  @override
  bool shouldRepaint(covariant _Desk oldDelegate) =>
      oldDelegate.contrast != contrast || oldDelegate.scale != scale;
}

final _fibres = () {
  final random = Random(216);
  return Float32List.fromList([
    for (var i = 0; i < 18000; i++) random.nextDouble() * 540,
  ]);
}();

extension _PrintTable on _Table {
  Color get contrast => stock.computeLuminance() < .32 ? _white : _ink;

  void desk(Canvas c) {
    final field = Offset.zero & size;
    c.drawRect(
      field,
      Paint()
        ..shader = ui.Gradient.linear(
          at(.08, .04),
          at(.94, .72),
          const [
            Color(0x20fff4d5),
            Color(0x00fff4d5),
            Color(0x080f1526),
            Color(0x220f1526),
            Color(0x200f1526),
            Color(0x0b0f1526),
            Color(0x120f1526),
            Color(0x280f1526),
          ],
          const [0, .39, .62, .655, .708, .74, .88, .92],
        ),
    );
    final tooth = Paint()
      ..color = const Color(0x100d0b02)
      ..strokeWidth = 1.65;
    for (var y = 0; y < h; y += 540) {
      for (var x = 0; x < w; x += 540) {
        c.save();
        c.translate(x.toDouble(), y.toDouble());
        c.drawRawPoints(ui.PointMode.points, _fibres, tooth);
        c.restore();
      }
    }
    final ink = contrast.withValues(alpha: .64);
    c.mark(const Offset(56, 56), ink);
    c.mark(Offset(w - 56, h - 56), ink);
    final hair = Paint()
      ..strokeWidth = 2
      ..color = ink;
    for (var i = 0; i < 2; i++) {
      c.save();
      if (i == 1) {
        c.translate(w, h);
        c.rotate(pi);
      }
      final edge = Offset(38, h - 38);
      c.drawLine(edge.translate(-26, 0), edge.translate(93, 0), hair);
      c.drawLine(edge.translate(0, -74), edge.translate(0, 25), hair);
      for (var k = 0; k < 4; k++) {
        c.block(
          edge.translate(13 + 19.0 * k, -27) & const Size.square(16),
          [_blue, _red, _yellow, _ink][k],
        );
      }
      c.restore();
    }
  }
}

extension _PaperLight on Canvas {
  void contact(Rect r, {double lift = 0}) {
    drawRect(
      r.translate(5 + lift * .33, 8 + lift * .51),
      Paint()
        ..color = _ink.withValues(alpha: .32)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 6 + lift * .35),
    );
    block(r.translate(2, 5), const Color(0xffb3a78a));
  }

  void light(Rect r, {double strength = 1}) {
    drawRect(
      r,
      Paint()
        ..shader = ui.Gradient.linear(
          r.topLeft,
          r.bottomRight,
          [
            _white.withValues(alpha: .085 * strength),
            const Color(0x00ffffff),
            _ink.withValues(alpha: .074 * strength),
          ],
          const [0, .42, 1],
        ),
    );
  }
}
