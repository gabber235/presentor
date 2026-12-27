part of "../traffic_jam.dart";

const _sky = Color(0xff9ad7f3);
const _white = Color(0xffffffff);
const _ink = Color(0xff192968);
const _lime = Color(0xff94c319);
const _orange = Color(0xffff6a17);
const _blue = Color(0xff1776bd);
const _turn = 2 * math.pi;

double _mix(double a, double b, double t) => a + (b - a) * t;
double _ease(double t, [double start = 0, double end = 1]) => Curves
    .easeInOutCubic
    .transform(((t - start) / (end - start)).clamp(0.0, 1.0));

class _Art extends CustomPainter {
  const _Art(this.layers, {this.hit});
  final List<void Function(Canvas)> layers;
  final bool Function(Offset)? hit;

  @override
  bool? hitTest(Offset position) => hit?.call(position);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    for (final draw in layers) {
      draw(canvas);
    }
  }

  @override
  bool shouldRepaint(_Art oldDelegate) => true;
}

class _Ring {
  const _Ring(this.center, this.r);
  final Offset center;
  final double r;

  Offset point(double angle, [double factor = 1]) =>
      center + Offset(math.sin(angle), -math.cos(angle)) * (r * factor);

  _Ring toward(_Ring other, double t) =>
      _Ring(Offset.lerp(center, other.center, t)!, _mix(r, other.r, t));

  void road(Canvas canvas, {double shift = 0}) {
    final rect = Rect.fromCircle(center: center, radius: r);
    canvas.drawCircle(center, r, _line(_white, r * .195));
    final dashes = Path();
    for (var i = 0; i < 76; i++) {
      dashes.addArc(rect, _turn * i / 76 - shift, .038);
    }
    canvas.drawPath(dashes, _line(_sky, r * .007));
  }
}

Paint _line(Color color, double width) => Paint()
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..color = color;

final _windscreen = Path()
  ..moveTo(6, -10)
  ..lineTo(13, -9)
  ..quadraticBezierTo(17, 0, 13, 9)
  ..lineTo(6, 10)
  ..quadraticBezierTo(9, 0, 6, -10)
  ..close();
final _window = Path()
  ..moveTo(-12, -10)
  ..lineTo(-16, -10)
  ..quadraticBezierTo(-19, 0, -16, 10)
  ..lineTo(-12, 10)
  ..close();

extension on Canvas {
  void car(
    Offset at,
    double angle,
    double scale,
    Color color, {
    bool dot = false,
    bool contrast = false,
    double opacity = 1,
  }) {
    if (opacity <= 0 || scale <= 0) return;
    final body = Paint()..color = color.withValues(alpha: opacity);
    final glass = color == _white ? _ink : _white;
    void box(double x, double y, double w, double h, double r, Paint paint) {
      drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)),
        paint,
      );
    }

    save();
    translate(at.dx, at.dy);
    rotate(angle);
    this.scale(scale);
    box(-22, -13, 44, 26, 7, body);
    box(3, -15, 3, 5, 1, body);
    box(3, 10, 3, 5, 1, body);
    final light = Paint()..color = glass.withValues(alpha: opacity);
    drawPath(_windscreen, light);
    drawPath(_window, Paint()..color = glass.withValues(alpha: opacity * .68));
    final mark = Paint()..color = _ink.withValues(alpha: opacity);
    if (color == _orange) {
      box(-22, -11, 3, 6, 1, mark);
      box(-22, 5, 3, 6, 1, mark);
    } else if (color == _lime && contrast) {
      box(-22, -4, 3, 8, 1, mark);
    }
    if (dot) {
      drawCircle(const Offset(-3, 0), 5.7, mark);
      drawCircle(const Offset(-3, 0), 4.9, light);
    }
    restore();
  }
}
