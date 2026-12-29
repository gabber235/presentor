import "dart:math";
import "dart:typed_data";
import "dart:ui" as ui;

import "pace.dart";
import "space.dart";
import "view.dart";

/// Lays a picture with its shades over a mesh.
class Lantern {
  Lantern(this._program);

  final ui.FragmentProgram _program;

  /// Paint for one [picture], whose corners in the mesh are its own pixels.
  /// [shades] holds the light for every lean of the plane, one under the other.
  LanternPaint paint(ui.Image picture, ui.Image shades, int rows) =>
      LanternPaint._(_program.fragmentShader(), picture, shades, rows);
}

/// The picture of one mesh and the light that falls on it now.
class LanternPaint {
  LanternPaint._(this._shader, ui.Image picture, ui.Image shades, this._rows) {
    _shader
      ..setFloat(0, picture.width.toDouble())
      ..setFloat(1, picture.height.toDouble())
      ..setImageSampler(0, picture, filterQuality: ui.FilterQuality.low)
      ..setImageSampler(1, shades, filterQuality: ui.FilterQuality.low);
  }

  final ui.FragmentShader _shader;
  final int _rows;

  /// [row] is the shade, also between two of them; [shaded] is how much of it
  /// counts. What is not [solid] only adds light.
  ui.Paint at({
    double row = 0,
    double shown = 1,
    double shaded = 1,
    bool solid = true,
  }) {
    _shader
      ..setFloat(2, row.clamp(0.0, _rows - 1.0))
      ..setFloat(3, _rows.toDouble())
      ..setFloat(4, shown)
      ..setFloat(5, shaded)
      ..setFloat(6, solid ? 1 : 0);
    return ui.Paint()..shader = _shader;
  }
}

/// One layer of the pilot's seat: a picture taken from one place, laid over the
/// shape it was taken of. Seen from that place it is the picture itself; from
/// anywhere near it the layers move past each other as the real things would.
class Plate {
  Plate._(
    this._paint,
    this._places,
    this._spots,
    this._cells,
    this._from,
    this._to,
    this._rows,
    this._shades,
  );

  factory Plate.read(
    ByteData data,
    ui.Image picture,
    ui.Image? shades,
    Lantern lantern,
  ) {
    final all = Float32List.fromList([
      for (var i = 0; i < data.lengthInBytes; i += 4)
        data.getFloat32(i, Endian.little),
    ]);
    final [ex, ey, ez, bearing, tilt, focal, left, top, step] = all.sublist(
      0,
      9,
    );
    final columns = all[9].toInt();
    final rows = all[10].toInt();
    final lens = View(
      V3(ex, ey, ez),
      _degrees(bearing),
      _degrees(tilt),
      1,
    ).lens;
    final places = Float32List(columns * rows * 3);
    final spots = Float32List(columns * rows * 2);
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < columns; c++) {
        final i = r * columns + c;
        final deep = all[_head + i];
        final x = (left + c * step) / focal;
        final y = (top + r * step) / focal;
        final at =
            lens.eye + (lens.ahead + lens.right * x - lens.up * y) * deep;
        places
          ..[i * 3] = at.x
          ..[i * 3 + 1] = at.y
          ..[i * 3 + 2] = at.z;
        spots
          ..[i * 2] = c / (columns - 1) * picture.width
          ..[i * 2 + 1] = r / (rows - 1) * picture.height;
      }
    }
    final first = _head + columns * rows;
    final cells = <int>[];
    for (var r = 0; r + 1 < rows; r++) {
      for (var c = 0; c + 1 < columns; c++) {
        if (all[first + r * (columns - 1) + c] == 0) continue;
        final a = r * columns + c;
        cells.addAll([a, a + 1, a + columns + 1]);
        cells.addAll([a, a + columns + 1, a + columns]);
      }
    }
    final count = all[11].toInt();
    return Plate._(
      lantern.paint(picture, shades ?? picture, count),
      places,
      spots,
      Uint16List.fromList(cells),
      all[12],
      all[13],
      count,
      shades != null,
    );
  }

  static const _head = 14;
  static const _near = .04;

  static double _degrees(double radians) => radians * 180 / pi;

  final LanternPaint _paint;
  final Float32List _places;
  final Float32List _spots;
  final Uint16List _cells;
  final double _from;
  final double _to;
  final int _rows;

  /// Whether the light is apart from the colours and can change.
  final bool _shades;

  /// Draws a dot with its picture, which brings that to the graphics card.
  void touch(ui.Canvas canvas) =>
      canvas.drawRect(const ui.Rect.fromLTWH(0, 0, 2, 2), _paint.at());

  /// Draws the layer in [lens], moved to [stance], with the light that comes in
  /// when the plane leans by [lean]. [tint] dims it as a whole.
  void draw(
    ui.Canvas canvas,
    Lens lens, {
    double lean = 0,
    Stance stance = const Stance(V3.zero),
    bool shines = false,
    double shown = 1,
    ui.Color? tint,
  }) {
    final row = _shades ? (lean - _from) / (_to - _from) * (_rows - 1) : 0.0;
    final mesh = _mesh(lens.inside(stance), (at) => at);
    if (mesh == null) return;
    final paint = _paint.at(
      row: row,
      shown: shown,
      shaded: _shades ? 1 : 0,
      solid: !shines,
    );
    if (tint != null) {
      paint.colorFilter = ui.ColorFilter.mode(tint, ui.BlendMode.modulate);
    }
    canvas.drawVertices(mesh, ui.BlendMode.src, paint);
    mesh.dispose();
  }

  /// The shadow it throws away from the [sun] on the flat of [on].
  void shadow(
    ui.Canvas canvas,
    Lens lens, {
    required Stance stance,
    required V3 sun,
    required Stance on,
    required ui.Color color,
    required double soft,
    ui.BlendMode blend = ui.BlendMode.srcOver,
  }) {
    final way = sun * (1 / sun.dot(on.up));
    final mesh = _mesh(lens, (own) {
      final at = stance.at(own);
      return at - way * (at - on.place).dot(on.up);
    });
    if (mesh == null) return;
    canvas
      ..saveLayer(
        null,
        ui.Paint()
          ..blendMode = blend
          ..colorFilter = ui.ColorFilter.mode(color, ui.BlendMode.srcIn)
          ..imageFilter = ui.ImageFilter.blur(sigmaX: soft, sigmaY: soft),
      )
      ..drawVertices(mesh, ui.BlendMode.src, _paint.at(shaded: 0))
      ..restore();
    mesh.dispose();
  }

  /// The mesh on the canvas after every place went through [moved], which may
  /// turn, shift and flatten but not bend.
  ui.Vertices? _mesh(Lens lens, V3 Function(V3) moved) {
    final zero = moved(V3.zero);
    final x = moved(const V3(1, 0, 0)) - zero;
    final y = moved(const V3(0, 1, 0)) - zero;
    final z = moved(V3.up) - zero;
    List<double> along(V3 way) => [
      way.dot(x),
      way.dot(y),
      way.dot(z),
      way.dot(zero - lens.eye),
    ];
    final [rx, ry, rz, r0] = along(lens.right * lens.focal);
    final [ux, uy, uz, u0] = along(lens.up * lens.focal);
    final [ax, ay, az, a0] = along(lens.ahead);
    final seen = Float32List(_places.length ~/ 3 * 2);
    Set<int>? behind;
    for (var i = 0, o = 0; o < _places.length; i += 2, o += 3) {
      final px = _places[o];
      final py = _places[o + 1];
      final pz = _places[o + 2];
      final depth = ax * px + ay * py + az * pz + a0;
      if (depth < _near) {
        (behind ??= {}).add(i ~/ 2);
        continue;
      }
      seen[i] = 960 + (rx * px + ry * py + rz * pz + r0) / depth;
      seen[i + 1] = 540 - (ux * px + uy * py + uz * pz + u0) / depth;
    }
    final cells = behind == null ? _cells : _without(behind);
    if (cells.isEmpty) return null;
    return ui.Vertices.raw(
      ui.VertexMode.triangles,
      seen,
      textureCoordinates: _spots,
      indices: cells,
    );
  }

  Uint16List _without(Set<int> behind) => Uint16List.fromList([
    for (var i = 0; i < _cells.length; i += 3)
      if (!behind.contains(_cells[i]) &&
          !behind.contains(_cells[i + 1]) &&
          !behind.contains(_cells[i + 2]))
        ..._cells.getRange(i, i + 3),
  ]);
}

/// Lets one picture go over into another.
extension Over on ui.Canvas {
  /// Draws [one] at a [share] of 0 and [other] at 1, both seen by one lens.
  /// What of [one] sticks out from behind [other] fades last, so it never
  /// disappears at once.
  void over(double share, void Function() one, void Function() other) {
    faded(settle((1 - share) * 3), one);
    faded(settle(share * 1.5), other);
  }

  /// Draws [picture] for a [share] of its strength.
  void faded(double share, void Function() picture) {
    if (share == 0) return;
    if (share == 1) return picture();
    saveLayer(null, ui.Paint()..color = ui.Color.fromRGBO(0, 0, 0, share));
    picture();
    restore();
  }
}
