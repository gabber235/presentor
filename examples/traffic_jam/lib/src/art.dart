part of "../traffic_jam.dart";

const _sky = Color(0xff9ad7f3);
const _white = Color(0xffffffff);
const _ink = Color(0xff192968);
const _lime = Color(0xff94c319);
const _orange = Color(0xffff6a17);
const _blue = Color(0xff1776bd);
const _turn = 2 * math.pi;
const _carScale = .003;
const _noon = Color(0xfface2d9);
const _afternoon = Color(0xffffdfaa);
const _dusk = Color(0xffffc8a9);

double _mix(double a, double b, double t) => a + (b - a) * t;
double _ease(double t, [double start = 0, double end = 1]) => Curves
    .easeInOutCubic
    .transform(((t - start) / (end - start)).clamp(0.0, 1.0));

class _Art extends CustomPainter {
  const _Art(this.layers, {this.hit, this.clip = true});
  final List<void Function(Canvas)> layers;
  final bool Function(Offset)? hit;
  final bool clip;

  @override
  bool? hitTest(Offset position) => hit?.call(position);

  @override
  void paint(Canvas canvas, Size size) {
    if (clip) canvas.clipRect(Offset.zero & size);
    for (final draw in layers) {
      draw(canvas);
    }
  }

  @override
  bool shouldRepaint(_Art oldDelegate) => true;
}

class _Ring {
  const _Ring(this.center, this.r, {this.turn = 0, this.sun = 0});
  final Offset center;
  final double r;
  final double turn;
  final double sun;

  Offset point(double angle, [double factor = 1]) =>
      center +
      Offset(math.sin(angle + turn), -math.cos(angle + turn)) * (r * factor);

  _Ring toward(_Ring other, double t) => _Ring(
    Offset.lerp(center, other.center, t)!,
    _mix(r, other.r, t),
    turn: _mix(turn, other.turn, t),
    sun: _mix(sun, other.sun, t),
  );

  _Ring focus(_Ring close, double t, {double? target}) {
    final middle = toward(close, t);
    target ??= -close.turn;
    final aim = Offset.lerp(point(target), close.point(target), t)!;
    return _Ring(
      middle.center + (aim - middle.point(target)),
      middle.r,
      turn: middle.turn,
      sun: middle.sun,
    );
  }

  void road(Canvas canvas, {double shift = 0, double field = 1}) {
    if (field > 0) infield(canvas, field);
    final rect = Rect.fromCircle(center: center, radius: r);
    canvas.drawCircle(center, r, _line(_white, r * .195));
    final dashes = Path();
    for (var i = 0; i < 76; i++) {
      dashes.addArc(rect, _turn * i / 76 - shift + turn, .038);
    }
    canvas.drawPath(dashes, _line(_sky, r * .007));
  }

  void infield(Canvas canvas, double opacity) {
    final lawn = Color.lerp(
      const Color(0xff7ecdc4),
      const Color(0xfff3bd81),
      sun,
    )!;
    final shade = _ink.withValues(alpha: .14 * opacity);
    final paint = Paint()..color = lawn.withValues(alpha: opacity);
    final drop = Offset(.025 - .059 * sun, .028 + .016 * sun) * r;
    canvas
      ..drawCircle(center + drop, r * 1.108, Paint()..color = shade)
      ..drawCircle(center, r * 1.115, paint)
      ..save()
      ..clipPath(
        Path()..addOval(Rect.fromCircle(center: center, radius: r * .91)),
      )
      ..translate(center.dx, center.dy)
      ..rotate(-.47 + turn);
    paint.color = _white.withValues(alpha: .085 * opacity);
    for (var i = -3; i <= 3; i++) {
      canvas.drawRect(
        Rect.fromLTWH(-r, r * (.32 * i - .08), 2 * r, .16 * r),
        paint,
      );
    }
    canvas.restore();
    for (var i = 0; i < 12; i++) {
      final a = _turn * i / 12;
      canvas.drawLine(
        point(a, 1.118),
        point(a, 1.155),
        _line(_ink.withValues(alpha: opacity * .39), r * .009),
      );
    }
    for (final (angle, size) in [
      (1.04, .061),
      (1.19, .042),
      (3.55, .043),
      (3.68, .065),
      (5.55, .052),
      (5.69, .035),
    ]) {
      final p = point(angle, .803);
      paint.color = shade;
      canvas.drawCircle(p + drop * 1.7, size * r, paint);
      paint.color = Color.lerp(
        const Color(0xff429f9f),
        const Color(0xffcf8954),
        sun,
      )!.withValues(alpha: opacity);
      canvas.drawCircle(p, size * r, paint);
      paint.color = _white.withValues(alpha: .17 * opacity);
      canvas.drawCircle(p - drop * .34, size * r * .69, paint);
    }
    final foot = point(0, .856);
    final top = point(0, .706);
    canvas
      ..drawLine(foot, foot + drop * 3, _line(shade, r * .013))
      ..drawLine(
        foot,
        top,
        _line(_ink.withValues(alpha: .62 * opacity), r * .009),
      );
    final flag = Path()
      ..moveTo(top.dx, top.dy)
      ..relativeLineTo(r * .113, r * .03)
      ..relativeLineTo(-r * .113, r * .038)
      ..close();
    canvas.drawPath(flag, paint..color = _white.withValues(alpha: opacity));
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
    bool stopped = false,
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
    final shadow = Paint()..color = _ink.withValues(alpha: .19 * opacity);
    save();
    translate(1.7 * scale, 3 * scale);
    rotate(angle);
    this.scale(scale);
    box(-22, -13, 44, 26, 7, shadow);
    restore();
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
      box(-23, -12, 6, 8, 1, mark);
      box(-23, 4, 6, 8, 1, mark);
    } else if (color == _lime) {
      box(-23, -6, contrast ? 7 : 5, 12, 1, mark);
    }
    if (dot) {
      drawCircle(const Offset(-3, 0), 8.6, mark);
      drawCircle(const Offset(-3, 0), 7, light);
    }
    if (stopped) {
      for (final x in [-7.5, -1.5]) {
        box(x, -5, 3.5, 10, .45, mark);
      }
    }
    restore();
  }
}
