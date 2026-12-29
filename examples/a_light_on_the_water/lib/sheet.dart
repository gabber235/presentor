import "dart:math";
import "dart:typed_data";
import "dart:ui" as ui;

import "package:flutter/widgets.dart" show Matrix4;

import "chart.dart";
import "plate.dart";
import "solid.dart";
import "space.dart";
import "view.dart";

/// How many metres of the sea lie in one metre of the paper on the knee.
const sheetScale = 300.0;

/// The pilot's chart, lying over their right leg. It is a piece of the same
/// sea the planes fly over, so the lens can go from one to the other.
class Sheet {
  const Sheet({required this.bent, required this.seconds});

  /// 0 is flat, 1 is hanging over the knee.
  final double bent;
  final double seconds;

  static const wide = .30;
  static const long = .44;
  static const _middle = V3(.180, -.74, .575);
  static const _slope = .2167;

  /// Where the chart was folded small: once along and twice across.
  static const _fold = long / 6;
  static const _acrossCells = 40;
  static const _alongCells = 60;
  static const _dots = 6400.0;

  /// The paper as it lies before it bends, in the plane.
  static final table = Stance(
    _middle,
    ahead: V3(0, cos(_slope), sin(_slope)),
    up: V3(0, -sin(_slope), cos(_slope)),
  );

  /// Where the line of the pencil runs on the paper.
  static const line = -.03;

  /// The same paper on the sea, with [line] on the course at [far] metres.
  static Stance onSea(V3 port, double heading, double far) {
    final b = heading * pi / 180;
    final out = V3(sin(b), cos(b), 0);
    final right = V3(cos(b), -sin(b), 0);
    return Stance(
      port + out * far - right * (line * sheetScale),
      right: right,
      ahead: out,
      size: sheetScale,
    );
  }

  /// [view] above the sea as a view in the plane, when the paper on [sea] is
  /// the paper on the knee.
  static View fromSea(View view, Stance sea, double heading) => View(
    table.at(sea.inside(view.eye)),
    view.bearing - heading,
    view.tilt + _slope * 180 / pi,
    view.field,
    view.roll,
  );

  /// The other way round: [view] in the plane as a view above the sea.
  static View toSea(View view, Stance sea, double heading) => View(
    sea.at(table.inside(view.eye)),
    view.bearing + heading,
    view.tilt - _slope * 180 / pi,
    view.field,
    view.roll,
  );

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

  /// The light on the paper was traced for this shape: `tool/seat.py` has the
  /// same formula.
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
    final loose = _square((x.abs() - .08) / .07) + _square((y - .12) / .10);
    final air = .0006 * loose * sin(seconds * 7.3 + y * 26 + x * 9);
    return V3(
      ridge + side * out,
      y > 0 ? ahead : -back,
      bent * (folds + panels + buckle + curl + air) - sag - fall - dip,
    );
  }

  /// Puts a place on the sea around [sea] on this paper.
  V3 Function(V3) onto(Stance sea) => (at) {
    final own = sea.inside(at);
    return this.at(own.x, own.y);
  };

  /// The direction the paper faces at [x] and [y].
  V3 facing(double x, double y) {
    const step = .0012;
    final right = at(x + step, y) - at(x - step, y);
    final up = at(x, y + step) - at(x, y - step);
    return right.cross(up).unit;
  }

  static final _order = _cells();

  /// The far edge first, and from both sides to the ridge in the middle.
  static Uint16List _cells() {
    const columns = _acrossCells + 1;
    final order = <int>[];
    for (var r = _alongCells - 1; r >= 0; r--) {
      for (var k = 0; k < _acrossCells; k++) {
        final c = k.isEven ? k ~/ 2 : _acrossCells - 1 - k ~/ 2;
        final a = r * columns + c;
        order.addAll([a, a + 1, a + columns + 1, a, a + columns + 1]);
        order.add(a + columns);
      }
    }
    return Uint16List.fromList(order);
  }

  /// Draws the paper with the light the plane lets in when it leans by [row].
  void draw(ui.Canvas canvas, Lens lens, Print print, double row) {
    const columns = _acrossCells + 1;
    const rows = _alongCells + 1;
    final places = Float32List(columns * rows * 2);
    final spots = Float32List(columns * rows * 2);
    final (page, paint) = print.at(lens.focal / lens.depth(_middle));
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < columns; c++) {
        final i = (r * columns + c) * 2;
        final seen = lens.project(
          at((c / _acrossCells - .5) * wide, (r / _alongCells - .5) * long),
        );
        places[i] = seen.x;
        places[i + 1] = seen.y;
        spots[i] = c / _acrossCells * page.width;
        spots[i + 1] = (1 - r / _alongCells) * page.height;
      }
    }
    final mesh = ui.Vertices.raw(
      ui.VertexMode.triangles,
      places,
      textureCoordinates: spots,
      indices: _order,
    );
    canvas.drawVertices(
      mesh,
      ui.BlendMode.src,
      paint.at(row: row, shaded: bent),
    );
    mesh.dispose();
  }

  /// Prints the sheet: the piece of the chart around [sea].
  static Future<Print> print(
    ui.Image grain,
    ui.Image light,
    Lantern lantern,
    Stance sea,
    V3 paper,
  ) async {
    const across = wide * _dots;
    const down = long * _dots;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    const page = ui.Rect.fromLTWH(0, 0, across, down);
    final cut = page.deflate(9);
    canvas
      ..drawRect(cut, ui.Paint()..color = const ui.Color(0xFFEFEDE2))
      ..clipRect(cut.deflate(5))
      ..drawPaint(
        ui.Paint()
          ..color = ui.Color.from(
            alpha: 1,
            red: paper.x,
            green: paper.y,
            blue: paper.z,
          ),
      )
      ..save()
      ..translate(across / 2, down / 2)
      ..scale(_dots / sheetScale)
      ..chartLines(sea)
      ..chartFigures(sea)
      ..restore();
    _rose(
      canvas,
      const ui.Offset(across * .79, down * .80),
      .034 * _dots,
      atan2(sea.ahead.x, sea.ahead.y),
    );
    for (final (tile, column) in [(40.0, 0), (280.0, 2)]) {
      canvas
        ..save()
        ..translate(across / 2, down / 2)
        ..scale(_dots / sheetScale * tile / grain.width)
        ..drawPaint(
          ui.Paint()
            ..blendMode = ui.BlendMode.modulate
            ..colorFilter = ui.ColorFilter.matrix([
              for (var i = 0; i < 3; i++) ...[
                for (var k = 0; k < 4; k++)
                  if (k == column) .10 else 0.0,
                242.0,
              ],
              0, 0, 0, 0, 255, //
            ])
            ..shader = ui.ImageShader(
              grain,
              ui.TileMode.repeated,
              ui.TileMode.repeated,
              Matrix4.identity().storage,
              filterQuality: ui.FilterQuality.medium,
            ),
        )
        ..restore();
    }
    for (final way in [-_fold, _fold]) {
      _worn(canvas, ui.Offset(0, down * (.5 - way / long)), across, 0);
    }
    _worn(canvas, const ui.Offset(across / 2, 0), 0, down);
    final skin = await Skin.of(
      await recorder.endRecording().toImage(across.round(), down.round()),
    );
    return Print._(skin, [
      for (final size in skin.sizes) lantern.paint(size, light, _leans),
    ]);
  }

  static const _leans = 8;

  /// Along a fold the ink has rubbed off a little and the paper has gone soft.
  static void _worn(ui.Canvas canvas, ui.Offset at, double x, double y) {
    final chance = Random(at.dx.round() + at.dy.round());
    final long = max(x, y);
    final way = ui.Offset(x / long, y / long);
    final side = ui.Offset(way.dy, way.dx);
    for (final (off, broad, soft, color) in const [
      (0.0, 26.0, 9.0, ui.Color(0x30F2F1E6)),
      (3.0, 5.0, 2.5, ui.Color(0x2E2C4656)),
      (-2.0, 4.0, 1.6, ui.Color(0x66F4F3EA)),
    ]) {
      canvas.drawLine(
        at + side * off,
        at + side * off + way * long,
        ui.Paint()
          ..color = color
          ..strokeWidth = broad
          ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, soft),
      );
    }
    for (var i = 0; i < 260; i++) {
      final from =
          at +
          way * (chance.nextDouble() * long) +
          side * ((chance.nextDouble() + chance.nextDouble() - 1) * 11);
      canvas.drawCircle(
        from,
        .8 + chance.nextDouble() * 2.6,
        ui.Paint()..color = const ui.Color(0x55F4F3EA),
      );
    }
  }

  static void _rose(
    ui.Canvas canvas,
    ui.Offset middle,
    double reach,
    double heading,
  ) {
    final ink = ui.Paint()
      ..style = ui.PaintingStyle.stroke
      ..color = const ui.Color(0xB88A4A6E);
    canvas
      ..save()
      ..translate(middle.dx, middle.dy)
      ..rotate(-heading)
      ..drawCircle(ui.Offset.zero, reach, ink..strokeWidth = 5)
      ..drawCircle(ui.Offset.zero, reach * .70, ink..strokeWidth = 3);
    for (var i = 0; i < 72; i++) {
      final turn = i * pi / 36;
      final way = ui.Offset(sin(turn), -cos(turn));
      final deep = i % 6 == 0 ? .84 : .93;
      canvas.drawLine(
        way * reach * deep,
        way * reach,
        ink..strokeWidth = i % 6 == 0 ? 6 : 3,
      );
    }
    canvas
      ..drawPath(
        ui.Path()..addPolygon([
          ui.Offset(0, -reach * 1.22),
          ui.Offset(reach * .10, -reach * 1.02),
          ui.Offset(-reach * .10, -reach * 1.02),
        ], true),
        ui.Paint()..color = ink.color,
      )
      ..drawLine(
        ui.Offset(0, -reach * .62),
        ui.Offset(0, reach * .62),
        ink..strokeWidth = 3,
      )
      ..drawLine(
        ui.Offset(-reach * .62, 0),
        ui.Offset(reach * .62, 0),
        ink..strokeWidth = 3,
      )
      ..restore();
  }
}

/// The printed chart at every size it is seen in.
class Print {
  const Print._(this._skin, this._paints);

  final Skin _skin;
  final List<LanternPaint> _paints;

  (ui.Image, LanternPaint) at(double pixels) {
    final page = _skin.at(pixels, Sheet._dots);
    return (page, _paints[_skin.sizes.indexOf(page)]);
  }
}
