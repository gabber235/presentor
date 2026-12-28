import "dart:math";
import "dart:typed_data";
import "dart:ui" as ui;

import "space.dart";

/// The light things stand in, as linear colours.
class Light {
  const Light({
    required this.sun,
    required this.sunTint,
    required this.sky,
    required this.ground,
    this.shine = 1,
  });

  /// The direction the sun is in.
  final V3 sun;
  final V3 sunTint;

  /// What falls in from above and what the sea throws back.
  final V3 sky;
  final V3 ground;

  /// How strongly smooth paint mirrors the sun and the sky.
  final double shine;

  Light towards(Light o, double t) => Light(
    sun: sun.towards(o.sun, t).unit,
    sunTint: sunTint.towards(o.sunTint, t),
    sky: sky.towards(o.sky, t),
    ground: ground.towards(o.ground, t),
    shine: shine + (o.shine - shine) * t,
  );
}

/// How a surface answers light, in the order the model tool numbers them.
enum Finish {
  paint(gloss: 46, sheen: .5),
  metal(gloss: 24, sheen: .8),
  rubber(gloss: 9, sheen: .10),
  glass(gloss: 220, sheen: 1),
  propeller(gloss: 30, sheen: .3),
  cloth(gloss: 3, sheen: 0),
  skin(gloss: 11, sheen: .13),
  paper(gloss: 3, sheen: 0),
  brass(gloss: 30, sheen: .9),
  dial(gloss: 20, sheen: .05);

  const Finish({required this.gloss, required this.sheen});

  final double gloss;
  final double sheen;
}

/// The colours of a solid laid out flat, at four sizes.
class Skin {
  const Skin(this.sizes);

  static Future<Skin> of(ui.Image full) async {
    final sizes = [full];
    for (var i = 0; i < 4; i++) {
      final from = sizes.last;
      final side = from.width ~/ 2;
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder).drawImageRect(
        from,
        ui.Rect.fromLTWH(0, 0, from.width.toDouble(), from.height.toDouble()),
        ui.Rect.fromLTWH(0, 0, side.toDouble(), side.toDouble()),
        ui.Paint()..filterQuality = ui.FilterQuality.low,
      );
      sizes.add(await recorder.endRecording().toImage(side, side));
    }
    return Skin(sizes);
  }

  final List<ui.Image> sizes;

  /// The size to draw with when a metre of the solid is [pixels] wide.
  ui.Image at(double pixels, double texelsPerMetre) {
    final wanted = log(max(texelsPerMetre / max(pixels, .01), 1)) / ln2;
    return sizes[(wanted - .35).round().clamp(0, sizes.length - 1)];
  }
}

/// A solid with its light baked in, cut so it can be drawn back to front from
/// any side.
class Solid {
  Solid._(
    this._corners,
    this._planes,
    this._nodes,
    this._index,
    this._across,
    this._faces,
  ) : _count = _corners.length ~/ _stride {
    _x = Float32List(_count);
    _y = Float32List(_count);
    _depth = Float32List(_count);
    _color = Int32List(_count);
    _shine = Int32List(_count);
    _faceSeen = Uint8List(_faces.length ~/ 4);
    _finish = Uint8List(_count);
    for (var i = 0; i < _count; i++) {
      _finish[i] = _corners[i * _stride + 10].toInt();
    }
  }

  factory Solid.read(ByteData data) {
    final bytes = Uint8List.fromList(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    ).buffer;
    final [corners, triangles, nodes, faces] = bytes.asUint32List(0, 4);
    var at = 16;
    Float32List floats(int count) {
      final list = bytes.asFloat32List(at, count);
      at += count * 4;
      return list;
    }

    Int32List ints(int count) {
      final list = bytes.asInt32List(at, count);
      at += count * 4;
      return list;
    }

    return Solid._(
      floats(corners * _stride),
      floats(nodes * 4),
      ints(nodes * 6),
      ints(triangles * 3),
      ints(triangles * 3),
      floats(faces * 4),
    );
  }

  static const _stride = 11;
  static const _near = .02;

  final Float32List _corners;
  final Float32List _planes;
  final Int32List _nodes;
  final Int32List _index;
  final Int32List _across;
  final Float32List _faces;
  final int _count;

  late final Float32List _x;
  late final Float32List _y;
  late final Float32List _depth;
  late final Int32List _color;
  late final Int32List _shine;
  late final Uint8List _faceSeen;
  late final Uint8List _finish;

  static final _gamma = Uint8List.fromList([
    for (var i = 0; i < 2049; i++) (pow(i / 2048, 1 / 2.2) * 255).round(),
  ]);

  static int _channel(double light) {
    if (light >= 1) return 255;
    if (light <= 0) return 0;
    return _gamma[(light * 2048).toInt()];
  }

  /// Draws the solid standing in [stance]. [spin] turns the propeller, [white]
  /// is the place of a white dot in the colours.
  void draw(
    ui.Canvas canvas,
    Lens world, {
    required Stance stance,
    required Light light,
    required ui.Image colours,
    required ui.Offset white,
    double spin = 0,
    double fade = 1,
  }) {
    final lens = world.inside(stance);
    _shade(lens, stance, light, spin, fade);
    final sheet = _Sheet(colours, white);
    _walk(lens, sheet);
    sheet.draw(canvas);
  }

  /// The shadow it throws on the sea below, away from the [sun].
  void shadow(
    ui.Canvas canvas,
    Lens lens, {
    required Stance stance,
    required V3 sun,
    required ui.Color color,
    double soft = 0,
  }) {
    final c = _corners;
    for (var i = 0, o = 0; i < _count; i++, o += _stride) {
      final at = stance.at(V3(c[o], c[o + 1], c[o + 2]));
      final down = at - sun * (at.z / sun.z) - lens.eye;
      final depth = down.dot(lens.ahead);
      _depth[i] = depth;
      final scale = lens.focal / max(depth, _near);
      _x[i] = 960 + down.dot(lens.right) * scale;
      _y[i] = 540 - down.dot(lens.up) * scale;
    }
    final places = Float32List(_index.length * 2);
    var used = 0;
    for (var t = 0; t < _index.length; t += 3) {
      final a = _index[t];
      final b = _index[t + 1];
      final d = _index[t + 2];
      if (_depth[a] < 1 || _depth[b] < 1 || _depth[d] < 1) continue;
      if (_finish[a] >= Finish.glass.index) continue;
      final turn =
          (_x[b] - _x[a]) * (_y[d] - _y[a]) - (_y[b] - _y[a]) * (_x[d] - _x[a]);
      if (turn <= 0) continue;
      for (final i in [a, b, d]) {
        places[used++] = _x[i];
        places[used++] = _y[i];
      }
    }
    if (used == 0) return;
    final mesh = ui.Vertices.raw(
      ui.VertexMode.triangles,
      Float32List.sublistView(places, 0, used),
    );
    canvas
      ..saveLayer(
        null,
        ui.Paint()
          ..color = ui.Color.fromRGBO(0, 0, 0, color.a)
          ..imageFilter = soft > 0
              ? ui.ImageFilter.blur(sigmaX: soft, sigmaY: soft)
              : null,
      )
      ..drawVertices(
        mesh,
        ui.BlendMode.dst,
        ui.Paint()..color = color.withValues(alpha: 1),
      )
      ..restore();
    mesh.dispose();
  }

  void _shade(Lens lens, Stance stance, Light light, double spin, double fade) {
    final eye = lens.eye;
    final sun = stance.wayInside(light.sun);
    final up = stance.wayInside(V3.up);
    final c = _corners;
    final solid = (fade * 255).round() << 24;
    for (var i = 0, o = 0; i < _count; i++, o += _stride) {
      final dx = c[o] - eye.x;
      final dy = c[o + 1] - eye.y;
      final dz = c[o + 2] - eye.z;
      final depth = dx * lens.ahead.x + dy * lens.ahead.y + dz * lens.ahead.z;
      _depth[i] = depth;
      final scale = lens.focal / max(depth, _near);
      _x[i] =
          960 +
          (dx * lens.right.x + dy * lens.right.y + dz * lens.right.z) * scale;
      _y[i] = 540 - (dx * lens.up.x + dy * lens.up.y + dz * lens.up.z) * scale;

      var nx = c[o + 3];
      var ny = c[o + 4];
      var nz = c[o + 5];
      final far = sqrt(dx * dx + dy * dy + dz * dz);
      final vx = -dx / far;
      final vy = -dy / far;
      final vz = -dz / far;
      final finish = Finish.values[_finish[i]];
      if (finish == Finish.propeller) {
        _color[i] = 0;
        _shine[i] = _blade(c[o + 6], c[o + 7], spin, light, fade);
        continue;
      }
      var facing = nx * vx + ny * vy + nz * vz;
      if (facing < 0 && finish == Finish.glass) {
        nx = -nx;
        ny = -ny;
        nz = -nz;
        facing = -facing;
      }
      if (facing < -.35) {
        _color[i] = 0xFF000000;
        _shine[i] = 0;
        continue;
      }
      final open = c[o + 8];
      final sunny = c[o + 9];
      final toSun = max(nx * sun.x + ny * sun.y + nz * sun.z, 0.0) * sunny;
      final high = (nx * up.x + ny * up.y + nz * up.z) * .5 + .5;
      final fromSky = open * high;
      final fromSea = open * (1 - high);
      final r =
          light.sky.x * fromSky +
          light.ground.x * fromSea +
          light.sunTint.x * toSun;
      final g =
          light.sky.y * fromSky +
          light.ground.y * fromSea +
          light.sunTint.y * toSun;
      final b =
          light.sky.z * fromSky +
          light.ground.z * fromSea +
          light.sunTint.z * toSun;
      _color[i] = finish == Finish.glass
          ? 0
          : solid | _channel(r) << 16 | _channel(g) << 8 | _channel(b);

      final hx = vx + sun.x;
      final hy = vy + sun.y;
      final hz = vz + sun.z;
      final h = sqrt(hx * hx + hy * hy + hz * hz);
      final near = (nx * hx + ny * hy + nz * hz) / h;
      final glare = near < .6 || (toSun <= 0 && finish != Finish.glass)
          ? 0.0
          : finish.sheen *
                light.shine *
                sunny *
                exp((near - 1) * finish.gloss * 1.12);
      final graze = facing > 1 ? 0.0 : 1 - facing.abs();
      final edge = graze * graze * graze * graze;
      final sky =
          finish.sheen *
          light.shine *
          open *
          (finish == Finish.glass ? .07 + .6 * edge : .02 + .42 * edge) *
          high;
      final both = glare + sky;
      final strength = both > 1 ? 1.0 : both;
      if (strength < .006) {
        _shine[i] = 0;
        continue;
      }
      final share = glare / (glare + sky);
      double mix(double a, double b) => a * share + b * (1 - share);
      _shine[i] =
          (strength * fade * 255).round() << 24 |
          _channel(mix(light.sunTint.x, light.sky.x * 1.7)) << 16 |
          _channel(mix(light.sunTint.y, light.sky.y * 1.7)) << 8 |
          _channel(mix(light.sunTint.z, light.sky.z * 1.7));
    }
    final f = _faces;
    for (var i = 0, o = 0; i < _faceSeen.length; i++, o += 4) {
      final side =
          f[o] * eye.x + f[o + 1] * eye.y + f[o + 2] * eye.z + f[o + 3];
      _faceSeen[i] = side > 0 ? 1 : 0;
    }
  }

  static int _blade(
    double turn,
    double out,
    double spin,
    Light light,
    double fade,
  ) {
    var from = (turn * 2 - spin / pi) % 1;
    if (from > .5) from = 1 - from;
    final wake = exp(-pow(from / .085, 2)) * .30 + .085;
    final tip = out > .90 && out < .99;
    final rim = out > .99 ? 0.0 : 1.0;
    final glow = (light.sky.y + light.sunTint.y * .5) * (tip ? .85 : .10);
    final alpha = wake * rim * (tip ? .9 : 1) * fade;
    return (alpha * 255).round() << 24 |
        _channel(glow * 1.05) << 16 |
        _channel(glow * (tip ? .85 : 1)) << 8 |
        _channel(glow * (tip ? .4 : 1.05));
  }

  void _walk(Lens lens, _Sheet sheet) {
    if (_nodes.isEmpty) return;
    final eye = lens.eye;
    final waiting = <int>[0];
    while (waiting.isNotEmpty) {
      final next = waiting.removeLast();
      final node = next.abs() - (next < 0 ? 1 : 0);
      final p = node * 4;
      final n = node * 6;
      final side =
          _planes[p] * eye.x +
          _planes[p + 1] * eye.y +
          _planes[p + 2] * eye.z +
          _planes[p + 3];
      if (next < 0) {
        final from = _nodes[n + 2];
        final facing = _nodes[n + 3];
        final away = _nodes[n + 4];
        if (side > 0) _emit(sheet, from, facing);
        if (side < 0) _emit(sheet, from + facing, away);
        _emit(sheet, from + facing + away, _nodes[n + 5]);
        continue;
      }
      final front = _nodes[n];
      final back = _nodes[n + 1];
      final near = side >= 0 ? front : back;
      final far = side >= 0 ? back : front;
      if (near >= 0) waiting.add(near);
      waiting.add(-node - 1);
      if (far >= 0) waiting.add(far);
    }
  }

  void _emit(_Sheet sheet, int from, int count) {
    for (var t = from; t < from + count; t++) {
      final a = _index[t * 3];
      final b = _index[t * 3 + 1];
      final c = _index[t * 3 + 2];
      final hidden =
          (_depth[a] < _near ? 1 : 0) +
          (_depth[b] < _near ? 1 : 0) +
          (_depth[c] < _near ? 1 : 0);
      if (hidden == 3) continue;
      if (hidden > 0) {
        _clipped(sheet, a, b, c);
        continue;
      }
      if (_x[a] < 0 && _x[b] < 0 && _x[c] < 0) continue;
      if (_x[a] > 1920 && _x[b] > 1920 && _x[c] > 1920) continue;
      if (_y[a] < 0 && _y[b] < 0 && _y[c] < 0) continue;
      if (_y[a] > 1080 && _y[b] > 1080 && _y[c] > 1080) continue;
      if (_color[a] != 0) {
        _corner(sheet, a);
        _corner(sheet, b);
        _corner(sheet, c);
      }
      final shines = (_shine[a] | _shine[b] | _shine[c]) >>> 24 != 0;
      if (shines) {
        sheet
          ..plain(_x[a], _y[a], _shine[a])
          ..plain(_x[b], _y[b], _shine[b])
          ..plain(_x[c], _y[c], _shine[c]);
      }
      if (_color[a] == 0) continue;
      _soften(sheet, a, b, _across[t * 3]);
      _soften(sheet, b, c, _across[t * 3 + 1]);
      _soften(sheet, c, a, _across[t * 3 + 2]);
    }
  }

  void _corner(_Sheet sheet, int i) => sheet.corner(
    _x[i],
    _y[i],
    _corners[i * _stride + 6],
    _corners[i * _stride + 7],
    _color[i],
  );

  /// A mesh has hard edges, so every edge against the background gets a rim
  /// one pixel wide that fades out.
  void _soften(_Sheet sheet, int a, int b, int across) {
    if (across == -1 || (across >= 0 && _faceSeen[across] == 1)) return;
    final dx = _x[b] - _x[a];
    final dy = _y[b] - _y[a];
    final length = sqrt(dx * dx + dy * dy);
    if (length < .05) return;
    final ox = -dy / length * 1.15;
    final oy = dx / length * 1.15;
    final c = _corners;
    final ua = c[a * _stride + 6];
    final va = c[a * _stride + 7];
    final ub = c[b * _stride + 6];
    final vb = c[b * _stride + 7];
    final ca = _color[a] & 0xFFFFFF;
    final cb = _color[b] & 0xFFFFFF;
    sheet
      ..corner(_x[a], _y[a], ua, va, _color[a])
      ..corner(_x[b], _y[b], ub, vb, _color[b])
      ..corner(_x[b] + ox, _y[b] + oy, ub, vb, cb)
      ..corner(_x[a], _y[a], ua, va, _color[a])
      ..corner(_x[b] + ox, _y[b] + oy, ub, vb, cb)
      ..corner(_x[a] + ox, _y[a] + oy, ua, va, ca);
  }

  void _clipped(_Sheet sheet, int a, int b, int c) {
    final ring = <List<double>>[];
    final colors = <(int, int)>[];
    final all = [a, b, c];
    for (var i = 0; i < 3; i++) {
      final p = all[i];
      final q = all[(i + 1) % 3];
      final dp = _depth[p];
      final dq = _depth[q];
      if (dp >= _near) {
        ring.add([
          _x[p],
          _y[p],
          _corners[p * _stride + 6],
          _corners[p * _stride + 7],
        ]);
        colors.add((_color[p], _shine[p]));
      }
      if ((dp >= _near) == (dq >= _near)) continue;
      final t = (_near - dp) / (dq - dp);
      double between(double from, double to) => from + (to - from) * t;
      double flat(Float32List list, double middle, int i) =>
          (list[i] - middle) * max(_depth[i], _near);
      ring.add([
        960 + between(flat(_x, 960, p), flat(_x, 960, q)) / _near,
        540 + between(flat(_y, 540, p), flat(_y, 540, q)) / _near,
        between(_corners[p * _stride + 6], _corners[q * _stride + 6]),
        between(_corners[p * _stride + 7], _corners[q * _stride + 7]),
      ]);
      colors.add(dp >= _near ? (_color[p], _shine[p]) : (_color[q], _shine[q]));
    }
    for (var i = 1; i + 1 < ring.length; i++) {
      final fan = [0, i, i + 1];
      if (colors[0].$1 != 0) {
        for (final k in fan) {
          final [x, y, u, v] = ring[k];
          sheet.corner(x, y, u, v, colors[k].$1);
        }
      }
      for (final k in fan) {
        sheet.plain(ring[k][0], ring[k][1], colors[k].$2);
      }
    }
  }
}

/// Triangles in the order they are drawn.
class _Sheet {
  _Sheet(this.colours, ui.Offset white)
    : _whiteX = white.dx * colours.width,
      _whiteY = white.dy * colours.height;

  final ui.Image colours;
  final double _whiteX;
  final double _whiteY;
  static Float32List _places = Float32List(1 << 18);
  static Float32List _spots = Float32List(1 << 18);
  static Int32List _tints = Int32List(1 << 17);
  int _used = 0;

  void corner(double x, double y, double u, double v, int color) =>
      _add(x, y, u * colours.width, v * colours.height, color);

  void plain(double x, double y, int color) =>
      _add(x, y, _whiteX, _whiteY, color);

  void _add(double x, double y, double u, double v, int color) {
    if (_used == _tints.length) _grow();
    final at = _used * 2;
    _places[at] = x;
    _places[at + 1] = y;
    _spots[at] = u;
    _spots[at + 1] = v;
    _tints[_used++] = color;
  }

  static void _grow() {
    _places = Float32List(_places.length * 2)..setAll(0, _places);
    _spots = Float32List(_spots.length * 2)..setAll(0, _spots);
    _tints = Int32List(_tints.length * 2)..setAll(0, _tints);
  }

  static final _still = Float64List.fromList([
    for (var i = 0; i < 16; i++) i % 5 == 0 ? 1.0 : 0.0,
  ]);

  void draw(ui.Canvas canvas) {
    if (_used == 0) return;
    final mesh = ui.Vertices.raw(
      ui.VertexMode.triangles,
      Float32List.sublistView(_places, 0, _used * 2),
      textureCoordinates: Float32List.sublistView(_spots, 0, _used * 2),
      colors: Int32List.sublistView(_tints, 0, _used),
    );
    canvas.drawVertices(
      mesh,
      ui.BlendMode.modulate,
      ui.Paint()
        ..shader = ui.ImageShader(
          colours,
          ui.TileMode.clamp,
          ui.TileMode.clamp,
          _still,
          filterQuality: ui.FilterQuality.low,
        ),
    );
    mesh.dispose();
  }
}
