import "dart:math";

import "package:flutter/widgets.dart";
import "package:presentor_3d/presentor_3d.dart";

import "curve.dart";
import "hull.dart";
import "space.dart";

/// The two colours that a plane has besides cream.
class Coat {
  const Coat(this.accent, this.band);

  static const first = Coat(Color(0xffcb4a26), Color(0xff1c2c42));
  static const second = Coat(Color(0xffe2a42c), Color(0xff263e3a));

  final Color accent;
  final Color band;

  Surface get paint => Surface(accent, rough: .34);
}

/// A drawing of one part of the plane, in metres of that part, that is
/// pressed onto it.
class Sheet {
  /// A drawing of what is between [from] and [to] behind the nose, up to
  /// [high] and down to [low], pressed on from the left.
  Sheet.side(double from, double to, double low, double high)
    : origin = Offset(from, -high),
      size = Size(to - from, high - low),
      _out = const (-1, 0, 0),
      _middle = V3(0, ahead - (from + to) / 2, (low + high) / 2),
      _turned = 0;

  /// A drawing of what is between [from] and [to] from the middle, and [front]
  /// and [back] behind the nose, pressed on from above. The [side] is that of
  /// the wing it is for, -1 for the left one.
  Sheet.above(double from, double to, double front, double back, int side)
    : origin = Offset(from, front),
      size = Size(to - from, back - front),
      _out = const (0, 0, 1),
      _middle = V3(side * (from + to) / 2, ahead - (front + back) / 2, 0),
      _turned = side < 0 ? 180 : 0;

  final Offset origin;
  final Size size;
  final (double, double, double) _out;
  final V3 _middle;
  final double _turned;

  static const _scale = 2.0;

  Size get _page => size * (1000 / _scale);

  /// How it lies on the part.
  Print get print {
    final (x, y, z) = spot(_middle);
    return Print.from(
      Spot.facing(x, y, z, out: _out).copyWith(scale: _scale, roll: _turned),
      _page,
    );
  }

  /// The page of the part, with what [paint] draws in metres.
  WidgetBuilder page(void Function(Paintwork work) paint) =>
      (context) => CustomPaint(painter: _SheetPaint(this, paint));
}

class _SheetPaint extends CustomPainter {
  const _SheetPaint(this.sheet, this.draw);

  final Sheet sheet;
  final void Function(Paintwork work) draw;

  @override
  bool shouldRepaint(_SheetPaint old) => false;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      // The dirt of years, which the bare cream has not.
      ..drawColor(const Color(0xffd2c7ae), BlendMode.src)
      ..scale(1000 / Sheet._scale)
      ..translate(-sheet.origin.dx, -sheet.origin.dy);
    draw(Paintwork(canvas));
  }
}

/// What a painter and the years leave on thin metal.
class Paintwork {
  Paintwork(this.canvas);

  final Canvas canvas;
  final _random = Random(4);

  void fill(List<Offset> points, Color color) =>
      canvas.drawPath(Path()..addPolygon(points, true), Paint()..color = color);

  void band(Ruler upper, Ruler lower, double from, double to, Color color) {
    final along = steps(from, to, 240);
    fill([
      for (final s in along) Offset(s, -upper.at(s)),
      for (final s in along.reversed) Offset(s, -lower.at(s)),
    ], color);
  }

  void line(List<Offset> points, double wide, double much) => canvas.drawPath(
    Path()..addPolygon(points, false),
    Paint()
      ..color = Color.from(alpha: much, red: .08, green: .06, blue: .04)
      ..style = PaintingStyle.stroke
      ..strokeWidth = wide
      ..strokeJoin = StrokeJoin.round,
  );

  /// Where two sheets of metal meet, with the dirt that gathers there.
  void seam(List<Offset> points, {double wide = .0035, double much = .17}) {
    line(points, wide * 5, much * .10);
    line(points, wide, much);
  }

  /// Rivets from [a] to [b], some with a streak of dirt that the wind drew
  /// from them along [wind].
  void rivets(Offset a, Offset b, Offset wind, {double apart = .032}) {
    final count = (b - a).distance ~/ apart;
    final head = Paint()..color = const Color(0x1c140f0a);
    for (var i = 0; i <= count; i++) {
      final at = Offset.lerp(a, b, count == 0 ? 0 : i / count)!;
      canvas.drawRect(Rect.fromCircle(center: at, radius: .0030), head);
      final reach = -log(1 - _random.nextDouble()) * .022;
      line([at, at + wind * reach], .0026, .05 + .10 * _random.nextDouble());
    }
  }

  /// Streaks of old rain and oil within [area], drawn along [wind].
  void streaks(Rect area, Offset wind, int count, {double long = .5}) {
    for (var i = 0; i < count; i++) {
      final from = Offset(
        area.left + _random.nextDouble() * area.width,
        area.top + _random.nextDouble() * area.height,
      );
      final reach = long * (.3 + _random.nextDouble());
      canvas.drawLine(
        from,
        from + wind * reach,
        Paint()
          ..color = Color.from(
            alpha: .02 + .035 * _random.nextDouble(),
            red: .30,
            green: .25,
            blue: .18,
          )
          ..strokeWidth = .004 + .022 * _random.nextDouble()
          ..strokeCap = StrokeCap.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .006),
      );
    }
  }

  /// Where boots go: paint with sand in it.
  void grit(Rect area) {
    canvas
      ..save()
      ..clipRRect(RRect.fromRectAndRadius(area, const Radius.circular(.022)))
      ..drawColor(const Color(0xff322e2c), BlendMode.src);
    for (var i = 0; i < 9000; i++) {
      final at = Offset(
        area.left + _random.nextDouble() * area.width,
        area.top + _random.nextDouble() * area.height,
      );
      canvas.drawRect(
        Rect.fromCenter(center: at, width: .004, height: .007),
        Paint()
          ..color = i.isEven
              ? const Color(0x14ffffff)
              : const Color(0x26000000),
      );
    }
    canvas.restore();
  }

  /// The soot of the exhaust, wider and fainter the further back.
  void soot(Offset from) {
    for (var i = 0; i < 160; i++) {
      final start = from.dx - log(1 - _random.nextDouble()) * .12;
      final fan = (_random.nextDouble() + _random.nextDouble() - 1) * .07;
      final reach = -log(1 - _random.nextDouble()) * 1.1;
      canvas.drawLine(
        Offset(start, from.dy + fan),
        Offset(start + reach, from.dy + fan * (1 + reach * 1.6) - .10 * reach),
        Paint()
          ..color = Color.from(
            alpha: .012 + .04 * _random.nextDouble(),
            red: .1,
            green: .08,
            blue: .06,
          )
          ..strokeWidth = .005 + .017 * _random.nextDouble()
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .007),
      );
    }
  }
}

final _waist = Ruler(const [
  (-.45, .10),
  (.6, .14),
  (2.2, .33),
  (3.0, .40),
  (3.8, .33),
  (4.6, .37),
  (5.2, .47),
]);
final _belt = Ruler(const [
  (-.45, .10),
  (.6, .14),
  (2.2, .33),
  (3.0, .40),
  (3.8, .33),
  (5.6, .36),
  (8, .40),
]);

const _back = Offset(1, 0);
const _down = Offset(0, 1);

/// The sides of the hull and the back.
void paintSide(Paintwork work, Coat coat) {
  work
    ..band(
      Ruler(const [(-.45, 2.2), (2.5, 2.2), (4.7, .9), (5.2, .8)]),
      _waist,
      -.45,
      5.2,
      coat.accent,
    )
    ..band(
      _belt,
      Ruler(const [
        (-.45, -.07),
        (.6, -.03),
        (2.2, .16),
        (3.0, .23),
        (3.8, .19),
        (5.6, .24),
        (8, .30),
      ]),
      -.45,
      8,
      coat.band,
    )
    ..band(
      Ruler(const [
        (-.45, -.11),
        (.6, -.07),
        (2.2, .12),
        (3.0, .19),
        (3.8, .15),
        (5.6, .205),
        (8, .27),
      ]),
      Ruler(const [
        (-.45, -.14),
        (.6, -.10),
        (2.2, .09),
        (3.0, .16),
        (3.8, .12),
        (5.6, .18),
        (8, .25),
      ]),
      -.45,
      8,
      coat.accent,
    )
    ..fill(const [
      Offset(0, -.55),
      Offset(.2, -.29),
      Offset(1.0, -.405),
      Offset(2.60, -.68),
      Offset(2.60, -.9),
      Offset(0, -.9),
    ], const Color(0xff2d3037))
    ..streaks(const Rect.fromLTRB(0, -.5, 7, .5), _back, 90);
  for (final s in const [.97, 1.8, 2.52, 3.92, 4.8, 5.5, 6.25]) {
    final top = -topAt(s);
    final bottom = -bottomAt(s);
    work.seam([Offset(s, top), Offset(s, bottom)]);
    for (final shift in const [-.016, .016]) {
      work.rivets(Offset(s + shift, top), Offset(s + shift, bottom), _back);
    }
  }
  for (final (a, b) in const [
    (Offset(.3, -.02), Offset(.97, -.06)),
    (Offset(1.0, .2), Offset(3.8, .05)),
    (Offset(3.82, -.12), Offset(7.2, -.36)),
    (Offset(1.0, -.28), Offset(2.5, -.42)),
  ]) {
    work
      ..seam([a, b])
      ..rivets(a + const Offset(0, .02), b + const Offset(0, .02), _back);
  }
  work.seam(const [
    Offset(2.93, -.72),
    Offset(2.88, -.44),
    Offset(3.05, -.36),
    Offset(3.76, -.40),
    Offset(3.80, -.72),
  ], wide: .005);
  for (final hatch in const [
    [Offset(.72, -.18), Offset(.93, -.2), Offset(.93, -.38), Offset(.72, -.36)],
    [Offset(.55, .31), Offset(.93, .31), Offset(.93, .05), Offset(.57, .06)],
    [Offset(3.96, .2), Offset(4.24, .16), Offset(4.24, -.02), Offset(3.97, 0)],
  ]) {
    work.seam([...hatch, hatch.first]);
  }
  work.soot(const Offset(1.28, .42));
}

/// The fin and its rudder.
void paintFin(Paintwork work, Coat coat) {
  work
    ..fill(const [
      Offset(5, -1.62),
      Offset(7.8, -1.62),
      Offset(7.8, -2.3),
      Offset(5, -2.3),
    ], coat.accent)
    ..fill(const [
      Offset(5, -1.55),
      Offset(7.8, -1.55),
      Offset(7.8, -1.59),
      Offset(5, -1.59),
    ], coat.band)
    ..streaks(const Rect.fromLTRB(5.6, -1.9, 7.2, -.6), _back, 26, long: .3)
    ..seam(const [Offset(7.05, -.55), Offset(7.05, -2.1)], wide: .010);
  for (var z = .66; z < 1.95; z += .083) {
    work.line([Offset(7.09, -z), Offset(7.52 - .06 * z, -z)], .012, .10);
  }
  for (final z in const [.75, 1.1, 1.45]) {
    work.rivets(Offset(6.3, -z), Offset(7.0, -z), _back);
  }
}

/// A wing. It counts from the middle of the plane and from behind the nose.
void paintWing(Paintwork work, Coat coat) {
  Offset at(double x, double back) => Offset(x, back + 1.5);
  work
    ..fill([
      at(4.45, -.1),
      at(6.3, -.1),
      at(6.3, 1.85),
      at(4.75, 1.85),
    ], coat.accent)
    ..fill([
      at(4.28, -.1),
      at(4.37, -.1),
      at(4.67, 1.85),
      at(4.58, 1.85),
    ], coat.band)
    ..streaks(Rect.fromPoints(at(.4, .1), at(6, 1.4)), _down, 130)
    ..grit(Rect.fromPoints(at(.6, .16), at(1.24, 1.30)));
  for (final x in const [.66, 1.33, 2.0, 2.66, 3.33, 4.0, 4.65, 5.3, 5.9]) {
    final far = max(x - 3.33, 0) / 2.6;
    final (front, end) = (at(x, .05 + .12 * far), at(x, 1.32 - .24 * far));
    work
      ..line([front, end], .026, .035)
      ..seam([front.translate(.013, 0), end.translate(.013, 0)], wide: .003);
    for (final shift in const [-.006, .006]) {
      work.rivets(front.translate(shift, 0), end.translate(shift, 0), _down);
    }
  }
  for (final (a, b) in [
    (at(.4, .22), at(3.33, .22)),
    (at(3.33, .22), at(5.95, .33)),
    (at(.4, .75), at(3.33, .75)),
    (at(3.33, .75), at(5.95, .72)),
  ]) {
    work.rivets(a, b, _down);
  }
  for (final (a, b) in [
    (at(.4, .235), at(3.33, .235)),
    (at(3.33, .235), at(5.95, .345)),
  ]) {
    work.seam([a, b], wide: .0022, much: .4);
  }
  work
    ..line([at(.4, 1.34), at(3.33, 1.34), at(5.9, 1.05)], .034, .12)
    ..line([at(.4, 1.34), at(3.33, 1.34), at(5.9, 1.05)], .013, .45)
    ..line([at(3.33, 1.34), at(3.33, 1.7)], .008, .8);
  for (var x = .5; x < 5.9; x += .083) {
    final top = x < 3.33 ? 1.375 : 1.375 - .285 * (x - 3.33) / 2.57;
    final end = 1.66 - max(x - 3.33, 0) * .135;
    work
      ..line([at(x + .009, top), at(x + .009, end)], .008, .10)
      ..line([at(x, top), at(x, end)], .013, .035);
  }
  final cap = Path()
    ..addOval(Rect.fromCircle(center: at(1.62, .47), radius: .044));
  work.canvas.drawPath(
    cap,
    Paint()
      ..color = const Color(0x58140f0a)
      ..style = PaintingStyle.stroke
      ..strokeWidth = .004,
  );
}

/// One side of the tailplane.
void paintTail(Paintwork work, Coat coat) {
  work
    ..fill(const [
      Offset(1.22, 6.1),
      Offset(1.8, 6.1),
      Offset(1.8, 7.7),
      Offset(1.32, 7.7),
    ], coat.accent)
    ..fill(const [
      Offset(1.14, 6.1),
      Offset(1.18, 6.1),
      Offset(1.28, 7.7),
      Offset(1.24, 7.7),
    ], coat.band)
    ..seam(const [Offset(.03, 7.04), Offset(1.7, 6.91)], wide: .010);
  for (var x = .12; x < 1.6; x += .083) {
    work.line([Offset(x, 7.06 - x * .08), Offset(x, 7.52 - x * .08)], .012, .1);
  }
  for (final x in const [.45, .9, 1.35]) {
    work
      ..seam([Offset(x, 6.35), Offset(x, 6.98)])
      ..rivets(Offset(x - .012, 6.35), Offset(x - .012, 6.98), _down);
  }
  work.rivets(const Offset(.05, 6.62), const Offset(1.6, 6.72), _down);
}
