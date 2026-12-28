import "dart:math";
import "dart:typed_data";
import "dart:ui" as ui;

import "package:flutter/widgets.dart" show Matrix4;

import "chart.dart";
import "solid.dart";
import "space.dart";
import "view.dart";

/// How many metres of the sea lie in one metre of the paper on the knee.
const sheetScale = 300.0;

/// The pilot's chart, lying over their right leg. It is a piece of the same
/// sea the planes fly over, so the lens can go from one to the other.
class Sheet {
  const Sheet(this.stock, {required this.bent, required this.seconds});

  final Skin stock;

  /// 0 is flat, 1 is hanging over the knee.
  final double bent;
  final double seconds;

  static const wide = .30;
  static const long = .44;
  static const _middle = V3(.180, -.74, .562);
  static const _slope = .2167;
  static const _acrossCells = 34;
  static const _alongCells = 50;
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

  static double _crease(double way, double wide) =>
      exp(-way * way / (wide * wide));

  /// Where the place [x] and [y] of the flat paper is in the plane.
  V3 at(double x, double y) => table.at(_own(x, y));

  V3 _own(double x, double y) {
    if (bent <= 0) return V3(x, y, 0);
    const ridge = -.026;
    final side = x < ridge ? -1.0 : 1.0;
    final (out, sag) = _over((x - ridge).abs(), .042, .085, 1.05 * bent);
    final (ahead, fall) = _over(y, .105, .075, .98 * bent);
    final (back, dip) = _over(-y, .13, .3, .30 * bent);
    final corner = min(sag, .06) * min(fall, .06) / .0036;
    final angle = atan2(fall + 1e-6, sag + 1e-6);
    final folds = .010 * sin(angle * 9 + 1.2) * corner;
    final waves =
        .0060 * _crease(y - .088 + .6 * (x - ridge).abs(), .014) -
        .0050 * _crease(y - .060 + .9 * (x - ridge).abs(), .020) +
        .0038 * sin(x * 66 + y * 30) * min(sag / .03, 1) +
        .0022 * sin(y * 52 - x * 19 + .6) * _crease(x + .02, .10);
    final pressed =
        -.0022 * _crease(y + .073, .0035) -
        .0022 * _crease(y - .073, .0035) +
        .0020 * _crease(x - .0, .0030);
    final loose = sag * 1.6 + dip;
    final air = .020 * loose * sin(seconds * 7.3 + y * 26 + x * 9);
    return V3(
      ridge + side * out,
      y > 0 ? ahead : -back,
      -sag * (1 - .35 * corner) -
          fall * (1 - .35 * corner) -
          dip +
          bent * (folds + waves + pressed + air),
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

  void draw(ui.Canvas canvas, Lens lens, V3 sun, double Function(V3) shade) {
    const columns = _acrossCells + 1;
    const rows = _alongCells + 1;
    final places = Float32List(columns * rows * 2);
    final spots = Float32List(columns * rows * 2);
    final tints = Int32List(columns * rows);
    final flat = table.up.dot(sun);
    final skin = stock.at(lens.focal / lens.depth(_middle), _dots);
    final perMetre = skin.width / wide;
    final grid = [
      for (var r = 0; r < rows; r++)
        for (var c = 0; c < columns; c++)
          at((c / _acrossCells - .5) * wide, (r / _alongCells - .5) * long),
    ];
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < columns; c++) {
        final i = r * columns + c;
        final here = grid[i];
        final seen = lens.project(here);
        places[i * 2] = seen.x;
        places[i * 2 + 1] = seen.y;
        spots[i * 2] = c / _acrossCells * wide * perMetre;
        spots[i * 2 + 1] = (1 - r / _alongCells) * long * perMetre;
        final right =
            grid[c == _acrossCells ? i : i + 1] - grid[c == 0 ? i : i - 1];
        final up =
            grid[r == _alongCells ? i : i + columns] -
            grid[r == 0 ? i : i - columns];
        final way = right.cross(up).unit;
        final sunny = max(way.dot(sun), 0.0) / flat;
        final light = (.40 + .60 * sunny * shade(here)).clamp(0.0, 1.22);
        final value = pow(light, 1 / 2.2) * _room * 255;
        final cool = (1 - light).clamp(0.0, .6);
        int channel(double k) => (value * k).round().clamp(0, 255);
        tints[i] =
            0xFF000000 |
            channel(1 - .10 * cool) << 16 |
            channel(1 - .02 * cool) << 8 |
            channel(1 + .06 * cool);
      }
    }
    final mesh = ui.Vertices.raw(
      ui.VertexMode.triangles,
      places,
      textureCoordinates: spots,
      colors: tints,
      indices: _order,
    );
    canvas.drawVertices(
      mesh,
      ui.BlendMode.modulate,
      ui.Paint()
        ..shader = ui.ImageShader(
          skin,
          ui.TileMode.clamp,
          ui.TileMode.clamp,
          Matrix4.identity().storage,
          filterQuality: ui.FilterQuality.low,
        ),
    );
    mesh.dispose();
    if (bent > 0) _rim(canvas, lens);
  }

  /// The edge of the paper catches the light, and it hides the hard edge of
  /// the mesh.
  void _rim(ui.Canvas canvas, Lens lens) {
    final path = outline(lens);
    canvas.drawPath(
      path,
      ui.Paint()
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = max(1.2, .0007 * lens.focal / lens.depth(_middle))
        ..strokeJoin = ui.StrokeJoin.round
        ..color = const ui.Color(0xFFE9EBDF).withValues(alpha: bent),
    );
  }

  /// The border of the paper on the canvas, moved by [away] in the plane.
  ui.Path outline(Lens lens, [V3 away = V3.zero]) {
    final path = ui.Path();
    final ring = <ui.Offset>[];
    void add(double x, double y) {
      final seen = lens.project(at(x, y) + away);
      ring.add(ui.Offset(seen.x, seen.y));
    }

    for (var i = 0; i < 30; i++) {
      add((i / 30 - .5) * wide, -long / 2);
    }
    for (var i = 0; i < 40; i++) {
      add(wide / 2, (i / 40 - .5) * long);
    }
    for (var i = 30; i > 0; i--) {
      add((i / 30 - .5) * wide, long / 2);
    }
    for (var i = 40; i > 0; i--) {
      add(-wide / 2, (i / 40 - .5) * long);
    }
    return path..addPolygon(ring, true);
  }

  /// How much of the brightest light the flat paper keeps, so that a fold can
  /// be brighter still.
  static const _room = .91;

  /// Prints the sheet: the piece of the chart around [sea], with a border.
  static Future<Skin> print(ui.Image grain, Stance sea, V3 paper) async {
    const across = wide * _dots;
    const down = long * _dots;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    const page = ui.Rect.fromLTWH(0, 0, across, down);
    ui.Color bright(V3 c) => ui.Color.from(
      alpha: 1,
      red: min(c.x / _room, 1),
      green: min(c.y / _room, 1),
      blue: min(c.z / _room, 1),
    );
    canvas.drawRect(page, ui.Paint()..color = bright(paper));
    const inside = ui.Rect.fromLTWH(
      _border * _dots,
      _border * _dots,
      across - 2 * _border * _dots,
      down - 2 * _border * _dots,
    );
    canvas
      ..save()
      ..clipRect(inside)
      ..translate(across / 2, down / 2)
      ..scale(_dots / sheetScale)
      ..chartLines(sea)
      ..restore()
      ..drawPath(
        ui.Path()
          ..fillType = ui.PathFillType.evenOdd
          ..addRect(page)
          ..addRect(inside),
        ui.Paint()..color = bright(const V3(.88, .875, .79)),
      );
    final ink = ui.Paint()
      ..style = ui.PaintingStyle.stroke
      ..color = const ui.Color(0xCC24405A);
    canvas
      ..drawRect(inside, ink..strokeWidth = 6)
      ..drawRect(inside.inflate(.0042 * _dots), ink..strokeWidth = 3);
    _ruler(canvas, inside);
    _rose(
      canvas,
      const ui.Offset(across * .80, down * .87),
      .036 * _dots,
      atan2(sea.ahead.x, sea.ahead.y),
    );
    for (final (tile, column) in [(40.0, 0), (280.0, 2)]) {
      canvas
        ..save()
        ..translate(across / 2, down / 2)
        ..scale(_dots / sheetScale * tile / grain.width)
        ..drawPaint(
          ui.Paint()
            ..blendMode = ui.BlendMode.multiply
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
    return Skin.of(
      await recorder.endRecording().toImage(across.round(), down.round()),
    );
  }

  static const _border = .017;

  static void _ruler(ui.Canvas canvas, ui.Rect inside) {
    const step = .010 * _dots;
    final bar = ui.Paint()..color = const ui.Color(0xCC24405A);
    const thick = .0042 * _dots;
    for (var y = inside.top, i = 0; y < inside.bottom; y += step, i++) {
      if (i.isOdd) continue;
      final deep = min(step, inside.bottom - y);
      canvas
        ..drawRect(ui.Rect.fromLTWH(inside.left - thick, y, thick, deep), bar)
        ..drawRect(ui.Rect.fromLTWH(inside.right, y, thick, deep), bar);
    }
    for (var x = inside.left, i = 0; x < inside.right; x += step, i++) {
      if (i.isOdd) continue;
      final broad = min(step, inside.right - x);
      canvas
        ..drawRect(ui.Rect.fromLTWH(x, inside.top - thick, broad, thick), bar)
        ..drawRect(ui.Rect.fromLTWH(x, inside.bottom, broad, thick), bar);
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
