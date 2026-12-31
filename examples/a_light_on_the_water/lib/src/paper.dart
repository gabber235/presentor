import "dart:math";

import "package:flutter/widgets.dart";
import "package:presentor_3d/presentor_3d.dart";

import "chart.dart";
import "curve.dart";
import "day.dart";
import "flight.dart";
import "hull.dart";
import "space.dart";

/// How many metres of the sea lie in one metre of the paper on the knee.
const paperScale = 300.0;

/// Where the pencil starts and where it stops, ahead of the middle.
const lineStart = -.045;
const lineEnd = .172;

const _white = Surface(
  Color(0xffffffff),
  rough: .95,
  grain: Grain(size: 1.6, depth: .07, patches: 50, uneven: .05),
);
const _margin = Surface(Color(0xffdedac8), rough: .95);

/// The pilot's chart, lying over their right leg. It is a piece of the same
/// sea the planes fly over, so the camera can go from one to the other.
@immutable
class Paper {
  const Paper(this.bent);

  /// 0 is flat, 1 is hanging over the knee.
  final double bent;

  @override
  bool operator ==(Object other) => other is Paper && other.bent == bent;

  @override
  int get hashCode => bent.hashCode;

  static const wide = .30;
  static const long = .44;
  static const _middle = V3(.180, -.74, .575);
  static const slope = .2167;

  /// Where the chart was folded small: once along and twice across.
  static const _fold = long / 6;

  /// Where the line of the pencil runs on the paper.
  static const line = -.03;

  /// The paper as it lies before it bends, in the plane.
  static final table = Stance(
    _middle,
    ahead: V3(0, cos(slope), sin(slope)),
    up: V3(0, -sin(slope), cos(slope)),
  );

  /// The piece of the sea that is on it, with the line on the course.
  static final onSea = () {
    final out = along(course);
    final right = V3(out.y, -out.x, 0);
    return Stance(
      port +
          out * (Flight.plotted - lineStart * paperScale) -
          right * (line * paperScale),
      right: right,
      ahead: out,
      size: paperScale,
    );
  }();

  /// The plane as it would hang over the sea if its paper were that sea.
  static final planeOnSea = Stance(
    onSea.at(table.inside(V3.zero)),
    right: onSea.way(table.wayInside(const V3(1, 0, 0))),
    ahead: onSea.way(table.wayInside(const V3(0, 1, 0))),
    up: onSea.way(table.wayInside(V3.up)),
    size: paperScale,
  );

  /// Puts a place on the sea on this paper.
  V3 fromSea(V3 at) {
    final own = onSea.inside(at);
    return this.at(own.x, own.y);
  }

  /// [way] along a surface that turns down by [turn] over a round edge of
  /// [radius], which begins at [from]: how far it gets and how far it sinks.
  static (double, double) _over(
    double way,
    double from,
    double radius,
    double turn,
  ) {
    final past = way - from;
    if (past <= 0 || turn <= 0) return (way, 0);
    final arc = radius * turn;
    if (past < arc) {
      final a = past / radius;
      return (from + radius * sin(a), radius * (1 - cos(a)));
    }
    return (
      from + radius * sin(turn) + (past - arc) * cos(turn),
      radius * (1 - cos(turn)) + (past - arc) * sin(turn),
    );
  }

  static double _crease(double way, double wide) => exp(-way.abs() / wide);

  static double _bump(double way, double wide) =>
      exp(-way * way / (wide * wide));

  static double _square(double v) => v <= 0 ? 0 : min(v, 1.0) * min(v, 1.0);

  /// Where the place [x] and [y] of the flat paper is in the plane.
  V3 at(double x, double y) => table.at(_own(x, y));

  V3 _own(double x, double y) {
    if (bent <= 0) return V3(x, y, 0);
    const ridge = -.012;
    final off = x - ridge;
    final side = off < 0 ? -1.0 : 1.0;
    final (out, sag) = _over(off.abs(), .018, .150, .66 * bent);
    final (ahead, fall) = _over(y, _fold - .006, .012, .36 * bent);
    final (back, dip) = _over(-y, _fold - .006, .014, .02 * bent);
    final folds =
        .0052 * _crease(x, .028) -
        .0052 * _crease(y - _fold, .020) +
        .0054 * _crease(y + _fold, .022);
    final panels = .0020 * cos(pi * x / .15) * cos(pi * y / _fold);
    final buckle = .0070 * _bump(y - .035 + .55 * off, .030) * _bump(off, .11);
    final curl =
        .016 * _square((x - .06) / .09) * _square((y - .10) / .12) +
        .007 * _square((-x - .08) / .07) * _square((-y - .10) / .12);
    return V3(
      ridge + side * out,
      y > 0 ? ahead : -back,
      bent * (folds + panels + buckle + curl) - sag - fall - dip,
    );
  }

  List<List<V3>> _rows(V3 off, {int parts = 24}) => [
    for (final y in steps(long / 2, -long / 2, parts * 2 + 1))
      [for (final x in steps(-wide / 2, wide / 2, parts + 1)) at(x, y) + off],
  ];

  /// The paper with its page on it, and what is folded under it.
  Shape get shape => Shape.group([
    skinOf(
      _rows(V3.zero),
      _white,
      crease: 80,
      print: const Print.wrapped(Size(wide * 2000, long * 2000)),
    ).tinted(const Color(0xffc8dce6)),
    for (final (x, y, down) in const [
      (.0014, -.0030, .0032),
      (-.0014, .0024, .0060),
    ])
      skinOf(
        _rows(V3(x, y, 0) - table.up * down, parts: 12),
        _margin,
        crease: 80,
      ),
  ]);

  /// Its rim, all around.
  List<V3> get rim => [
    for (final x in steps(-wide / 2, wide / 2, 13)) at(x, -long / 2),
    for (final y in steps(-long / 2, long / 2, 19)) at(wide / 2, y),
    for (final x in steps(wide / 2, -wide / 2, 13)) at(x, long / 2),
    for (final y in steps(long / 2, -long / 2, 19)) at(-wide / 2, y),
  ];

  /// What is printed on it.
  static Widget page(BuildContext context) =>
      const CustomPaint(painter: _PagePaint());
}

class _PagePaint extends CustomPainter {
  const _PagePaint();

  @override
  bool shouldRepaint(_PagePaint old) => false;

  static const _color = Day.paper;

  @override
  void paint(Canvas canvas, Size size) {
    const across = Paper.wide * 1000;
    const down = Paper.long * 1000;
    const page = Rect.fromLTWH(0, 0, across, down);
    canvas
      ..scale(size.width / across, size.height / down)
      ..drawRect(page, Paint()..color = const Color(0xffefede2))
      ..save()
      ..clipRect(page.deflate(.8))
      ..drawPaint(
        Paint()
          ..color = Color.from(
            alpha: 1,
            red: _color.x,
            green: _color.y,
            blue: _color.z,
          ),
      )
      ..save()
      ..translate(across / 2, down / 2)
      ..scale(1000 / paperScale)
      ..chartLines(Paper.onSea)
      ..chartFigures(Paper.onSea)
      ..restore();
    _rose(canvas, const Offset(across * .79, down * .80), 34);
    for (final way in [-Paper._fold, Paper._fold]) {
      _worn(canvas, Offset(0, down * (.5 - way / Paper.long)), across, 0);
    }
    _worn(canvas, const Offset(across / 2, 0), 0, down);
    canvas.restore();
  }

  /// Along a fold the ink has rubbed off a little and the paper has gone soft.
  static void _worn(Canvas canvas, Offset at, double x, double y) {
    final chance = Random(at.dx.round() + at.dy.round());
    final long = max(x, y);
    final way = Offset(x / long, y / long);
    final side = Offset(way.dy, way.dx);
    for (final (off, broad, soft, color) in const [
      (0.0, 4.1, 1.4, Color(0x30f2f1e6)),
      (.5, .8, .4, Color(0x3a2c4656)),
      (-.3, .8, .25, Color(0xb0f4f3ea)),
    ]) {
      canvas.drawLine(
        at + side * off,
        at + side * off + way * long,
        Paint()
          ..color = color
          ..strokeWidth = broad
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, soft),
      );
    }
    for (var i = 0; i < 260; i++) {
      final from =
          at +
          way * (chance.nextDouble() * long) +
          side * ((chance.nextDouble() + chance.nextDouble() - 1) * 1.7);
      canvas.drawCircle(
        from,
        .12 + chance.nextDouble() * .4,
        Paint()..color = const Color(0x55f4f3ea),
      );
    }
  }

  /// The compass that is printed on every chart.
  static void _rose(Canvas canvas, Offset middle, double reach) {
    final ink = Paint()
      ..style = PaintingStyle.stroke
      ..color = const Color(0xb88a4a6e);
    canvas
      ..save()
      ..translate(middle.dx, middle.dy)
      ..rotate(-course * pi / 180)
      ..drawCircle(Offset.zero, reach, ink..strokeWidth = .8)
      ..drawCircle(Offset.zero, reach * .70, ink..strokeWidth = .5);
    for (var i = 0; i < 72; i++) {
      final way = Offset.fromDirection(i * pi / 36);
      final deep = i % 6 == 0 ? .84 : .93;
      canvas.drawLine(
        way * reach * deep,
        way * reach,
        ink..strokeWidth = i % 6 == 0 ? .9 : .5,
      );
    }
    canvas
      ..drawPath(
        Path()..addPolygon([
          Offset(0, -reach * 1.22),
          Offset(reach * .10, -reach * 1.02),
          Offset(-reach * .10, -reach * 1.02),
        ], true),
        Paint()..color = ink.color,
      )
      ..drawLine(
        Offset(0, -reach * .62),
        Offset(0, reach * .62),
        ink..strokeWidth = .5,
      )
      ..drawLine(
        Offset(-reach * .62, 0),
        Offset(reach * .62, 0),
        ink..strokeWidth = .5,
      )
      ..restore();
  }
}
