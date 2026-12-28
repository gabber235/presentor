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
      final wide = from.width ~/ 2;
      final tall = from.height ~/ 2;
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder).drawImageRect(
        from,
        ui.Rect.fromLTWH(0, 0, from.width.toDouble(), from.height.toDouble()),
        ui.Rect.fromLTWH(0, 0, wide.toDouble(), tall.toDouble()),
        ui.Paint()..filterQuality = ui.FilterQuality.low,
      );
      sizes.add(await recorder.endRecording().toImage(wide, tall));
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
  ) : _count = _corners.length ~/ _stride,
      _x = Float32List(_corners.length ~/ _stride),
      _y = Float32List(_corners.length ~/ _stride),
      _depth = Float32List(_corners.length ~/ _stride),
      _color = Int32List(_corners.length ~/ _stride),
      _shine = Int32List(_corners.length ~/ _stride),
      _finish = Uint8List(_corners.length ~/ _stride),
      _lit = Uint8List(_corners.length ~/ _stride),
      _faceSeen = Uint8List(_faces.length ~/ 4) {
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
  static final _glass = Finish.glass.index;
  static final _propeller = Finish.propeller.index;

  final Float32List _corners;
  final Float32List _planes;
  final Int32List _nodes;
  final Int32List _index;
  final Int32List _across;
  final Float32List _faces;
  final int _count;

  final Float32List _x;
  final Float32List _y;
  final Float32List _depth;
  final Int32List _color;
  final Int32List _shine;
  final Uint8List _faceSeen;

  /// Which corners already have their colour; only those that show get one.
  final Uint8List _lit;
  late _Rays _rays;
  bool _still = false;
  final Uint8List _finish;

  static final _gamma = Uint8List.fromList([
    for (var i = 0; i < 2049; i++) (pow(i / 2048, 1 / 2.2) * 255).round(),
  ]);

  static int _channel(double light) {
    if (light >= 1) return 255;
    if (light <= 0) return 0;
    return _gamma[(light * 2048).toInt()];
  }

  /// Draws the solid standing in [stance]. [spin] turns the propeller, which
  /// covers what is behind it by [blur], or stays away if only what is [still]
  /// is asked for. [white]
  /// is the place of a white dot in the colours.
  void draw(
    ui.Canvas canvas,
    Lens world, {
    required Stance stance,
    required Light light,
    required ui.Image colours,
    required ui.Offset white,
    double spin = 0,
    double blur = 1,
    bool still = false,
  }) {
    final lens = world.inside(stance);
    _still = still;
    _place(lens);
    _rays = _Rays(this, lens.eye, stance, light, spin, blur);
    final sheet = _Sheet(colours, white);
    _walk(lens, sheet);
    sheet.draw(canvas);
  }

  /// Draws only the propeller, which moves while the rest stands still.
  void propeller(
    ui.Canvas canvas,
    Lens lens, {
    required Light light,
    required ui.Image colours,
    required ui.Offset white,
    required double spin,
    double blur = 1,
  }) {
    _still = false;
    _place(lens);
    _rays = _Rays(this, lens.eye, const Stance(V3.zero), light, spin, blur);
    final sheet = _Sheet(colours, white);
    for (var t = 0; t < _index.length; t += 3) {
      if (_finish[_index[t]] == _propeller) _emit(sheet, t ~/ 3, 1);
    }
    sheet.draw(canvas);
  }

  /// The shadow it throws away from the [sun], on the sea below or on the flat
  /// of [on], which is the ground of that stance.
  void shadow(
    ui.Canvas canvas,
    Lens lens, {
    required Stance stance,
    required V3 sun,
    required ui.Color color,
    double soft = 0,
    Stance on = const Stance(V3.zero),
    ui.BlendMode blend = ui.BlendMode.srcOver,
    double nearest = 1,
  }) {
    final c = _corners;
    final own = lens.inside(stance);
    final V3(x: ex, y: ey, z: ez) = own.eye;
    final V3(x: ax, y: ay, z: az) = own.ahead;
    final V3(x: rx, y: ry, z: rz) = own.right;
    final V3(x: ux, y: uy, z: uz) = own.up;
    final V3(x: gx, y: gy, z: gz) = stance.wayInside(on.up);
    final V3(x: sx, y: sy, z: sz) =
        stance.wayInside(sun) * (1 / sun.dot(on.up));
    final ground = stance.inside(on.place);
    final level = ground.x * gx + ground.y * gy + ground.z * gz;
    for (var i = 0, o = 0; i < _count; i++, o += _stride) {
      final x = c[o];
      final y = c[o + 1];
      final z = c[o + 2];
      final fall = x * gx + y * gy + z * gz - level;
      final dx = x - sx * fall - ex;
      final dy = y - sy * fall - ey;
      final dz = z - sz * fall - ez;
      final depth = dx * ax + dy * ay + dz * az;
      _depth[i] = depth;
      final scale = lens.focal / (depth > _near ? depth : _near);
      _x[i] = 960 + (dx * rx + dy * ry + dz * rz) * scale;
      _y[i] = 540 - (dx * ux + dy * uy + dz * uz) * scale;
    }
    final places = Float32List(_index.length * 2);
    var used = 0;
    for (var t = 0; t < _index.length; t += 3) {
      final a = _index[t];
      final b = _index[t + 1];
      final d = _index[t + 2];
      if (_depth[a] < nearest || _depth[b] < nearest || _depth[d] < nearest) {
        continue;
      }
      if (_finish[a] >= Finish.glass.index) continue;
      final turn =
          (_x[b] - _x[a]) * (_y[d] - _y[a]) - (_y[b] - _y[a]) * (_x[d] - _x[a]);
      if (turn <= 0) continue;
      places[used] = _x[a];
      places[used + 1] = _y[a];
      places[used + 2] = _x[b];
      places[used + 3] = _y[b];
      places[used + 4] = _x[d];
      places[used + 5] = _y[d];
      used += 6;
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
          ..blendMode = blend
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

  void _place(Lens lens) {
    final V3(x: ex, y: ey, z: ez) = lens.eye;
    final V3(x: ax, y: ay, z: az) = lens.ahead;
    final V3(x: rx, y: ry, z: rz) = lens.right;
    final V3(x: ux, y: uy, z: uz) = lens.up;
    final focal = lens.focal;
    final c = _corners;
    for (var i = 0, o = 0; i < _count; i++, o += _stride) {
      final dx = c[o] - ex;
      final dy = c[o + 1] - ey;
      final dz = c[o + 2] - ez;
      final depth = dx * ax + dy * ay + dz * az;
      _depth[i] = depth;
      final scale = focal / (depth > _near ? depth : _near);
      _x[i] = 960 + (dx * rx + dy * ry + dz * rz) * scale;
      _y[i] = 540 - (dx * ux + dy * uy + dz * uz) * scale;
      _lit[i] = 0;
    }
    final f = _faces;
    for (var i = 0, o = 0; i < _faceSeen.length; i++, o += 4) {
      final side = f[o] * ex + f[o + 1] * ey + f[o + 2] * ez + f[o + 3];
      _faceSeen[i] = side > 0 ? 1 : 0;
    }
  }

  static int _blade(
    double turn,
    double out,
    double spin,
    Light light,
    double blur,
  ) {
    var from = (turn * 2 - spin / pi) % 1;
    if (from > .5) from = 1 - from;
    final wake = exp(-pow(from / .085, 2)) * .30 + .085;
    final tip = out > .90 && out < .99;
    final rim = out > .99 ? 0.0 : 1.0;
    final glow = (light.sky.y + light.sunTint.y * .5) * (tip ? .85 : .10);
    final alpha = wake * rim * (tip ? .6 : .8) * blur;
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
    for (var t = from * 3; t < (from + count) * 3; t += 3) {
      final a = _index[t];
      final b = _index[t + 1];
      final c = _index[t + 2];
      if (_still && _finish[a] == _propeller) continue;
      if (_depth[a] < _near || _depth[b] < _near || _depth[c] < _near) {
        if (_depth[a] < _near && _depth[b] < _near && _depth[c] < _near) {
          continue;
        }
        _clipped(sheet, a, b, c);
        continue;
      }
      final xa = _x[a];
      final xb = _x[b];
      final xc = _x[c];
      if (xa < 0 && xb < 0 && xc < 0) continue;
      if (xa > 1920 && xb > 1920 && xc > 1920) continue;
      final ya = _y[a];
      final yb = _y[b];
      final yc = _y[c];
      if (ya < 0 && yb < 0 && yc < 0) continue;
      if (ya > 1080 && yb > 1080 && yc > 1080) continue;
      if (_lit[a] == 0) _rays.tint(a);
      if (_lit[b] == 0) _rays.tint(b);
      if (_lit[c] == 0) _rays.tint(c);
      final solid = _color[a] != 0;
      if (solid && _leans(a, b, c)) {
        _corner(sheet, a);
        _corner(sheet, b);
        _corner(sheet, c);
        _divide(sheet, _dot(a), _dot(b), _dot(c), 4);
        _soften(sheet, a, b, _across[t]);
        _soften(sheet, b, c, _across[t + 1]);
        _soften(sheet, c, a, _across[t + 2]);
        continue;
      }
      if (solid) {
        _corner(sheet, a);
        _corner(sheet, b);
        _corner(sheet, c);
      }
      final sa = _shine[a];
      final sb = _shine[b];
      final sc = _shine[c];
      if (sa != 0 || sb != 0 || sc != 0) {
        sheet
          ..plain(xa, ya, sa)
          ..plain(xb, yb, sb)
          ..plain(xc, yc, sc);
      }
      if (!solid) continue;
      _soften(sheet, a, b, _across[t]);
      _soften(sheet, b, c, _across[t + 1]);
      _soften(sheet, c, a, _across[t + 2]);
    }
  }

  /// Whether a triangle is so large and so steep that its colours would lie
  /// crooked: they are laid on flat, without knowing that far is smaller.
  bool _leans(int a, int b, int c) {
    final da = _depth[a];
    final db = _depth[b];
    final dc = _depth[c];
    final close = da < db ? (da < dc ? da : dc) : (db < dc ? db : dc);
    final far = da > db ? (da > dc ? da : dc) : (db > dc ? db : dc);
    if (far < close * 1.06) return false;
    final size =
        (_x[b] - _x[a]) * (_y[c] - _y[a]) - (_y[b] - _y[a]) * (_x[c] - _x[a]);
    return size.abs() > 2400;
  }

  _Dot _dot(int i) => _Dot(
    _x[i],
    _y[i],
    _depth[i],
    _corners[i * _stride + 6],
    _corners[i * _stride + 7],
    _color[i],
    _shine[i],
  );

  /// Lays the colours on in small pieces. The whole triangle is drawn under
  /// them first, because a pixel can fall between two pieces.
  void _divide(_Sheet sheet, _Dot a, _Dot b, _Dot c, int times) {
    final size = (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x);
    if (times > 0 && size.abs() > 2400) {
      final ab = a.halfway(b);
      final bc = b.halfway(c);
      final ca = c.halfway(a);
      _divide(sheet, a, ab, ca, times - 1);
      _divide(sheet, ab, b, bc, times - 1);
      _divide(sheet, ca, bc, c, times - 1);
      _divide(sheet, ab, bc, ca, times - 1);
      return;
    }
    for (final dot in [a, b, c]) {
      sheet.corner(dot.x, dot.y, dot.u, dot.v, dot.color);
    }
    if (a.shine == 0 && b.shine == 0 && c.shine == 0) return;
    for (final dot in [a, b, c]) {
      sheet.plain(dot.x, dot.y, dot.shine);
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
    for (final i in all) {
      if (_lit[i] == 0) _rays.tint(i);
    }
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

/// Everything that decides the colour of a corner in one picture.
class _Rays {
  _Rays(this._solid, V3 eye, Stance stance, Light light, this._spin, this._blur)
    : _light = light,
      _eyeX = eye.x,
      _eyeY = eye.y,
      _eyeZ = eye.z,
      _shine = light.shine,
      _skyR = light.sky.x,
      _skyG = light.sky.y,
      _skyB = light.sky.z,
      _seaR = light.ground.x,
      _seaG = light.ground.y,
      _seaB = light.ground.z,
      _sunR = light.sunTint.x,
      _sunG = light.sunTint.y,
      _sunB = light.sunTint.z {
    final V3(x: sx, y: sy, z: sz) = stance.wayInside(light.sun);
    _sx = sx;
    _sy = sy;
    _sz = sz;
    final V3(x: hx, y: hy, z: hz) = stance.wayInside(V3.up);
    _hx = hx;
    _hy = hy;
    _hz = hz;
  }

  final Solid _solid;
  final Light _light;
  final double _spin;
  final double _blur;
  final double _eyeX;
  final double _eyeY;
  final double _eyeZ;
  final double _shine;
  final double _skyR;
  final double _skyG;
  final double _skyB;
  final double _seaR;
  final double _seaG;
  final double _seaB;
  final double _sunR;
  final double _sunG;
  final double _sunB;
  double _sx = 0;
  double _sy = 0;
  double _sz = 0;
  double _hx = 0;
  double _hy = 0;
  double _hz = 0;

  static final _gloss = Float64List.fromList([
    for (final finish in Finish.values) finish.gloss * 1.12,
  ]);
  static final _sheen = Float64List.fromList([
    for (final finish in Finish.values) finish.sheen,
  ]);

  void tint(int i) {
    _solid._lit[i] = 1;
    final c = _solid._corners;
    final o = i * Solid._stride;
    final dx = c[o] - _eyeX;
    final dy = c[o + 1] - _eyeY;
    final dz = c[o + 2] - _eyeZ;
    final finish = _solid._finish[i];
    if (finish == Solid._propeller) {
      _solid._color[i] = 0;
      _solid._shine[i] = Solid._blade(c[o + 6], c[o + 7], _spin, _light, _blur);
      return;
    }
    var nx = c[o + 3];
    var ny = c[o + 4];
    var nz = c[o + 5];
    final far = 1 / sqrt(dx * dx + dy * dy + dz * dz);
    var facing = -(nx * dx + ny * dy + nz * dz) * far;
    if (facing < 0 && finish == Solid._glass) {
      nx = -nx;
      ny = -ny;
      nz = -nz;
      facing = -facing;
    }
    if (facing < -.35) {
      _solid._color[i] = 0xFF000000;
      _solid._shine[i] = 0;
      return;
    }
    final open = c[o + 8];
    final sunny = c[o + 9];
    final onto = nx * _sx + ny * _sy + nz * _sz;
    final toSun = onto > 0 ? onto * sunny : 0.0;
    final high = (nx * _hx + ny * _hy + nz * _hz) * .5 + .5;
    final fromSky = open * high;
    final fromSea = open - fromSky;
    _solid._color[i] = finish == Solid._glass
        ? 0
        : 0xFF000000 |
              Solid._channel(
                    _skyR * fromSky + _seaR * fromSea + _sunR * toSun,
                  ) <<
                  16 |
              Solid._channel(
                    _skyG * fromSky + _seaG * fromSea + _sunG * toSun,
                  ) <<
                  8 |
              Solid._channel(_skyB * fromSky + _seaB * fromSea + _sunB * toSun);

    final sheen = _sheen[finish] * _shine;
    if (sheen < .01) {
      _solid._shine[i] = 0;
      return;
    }
    var glare = 0.0;
    if (toSun > 0 || finish == Solid._glass) {
      final mx = _sx - dx * far;
      final my = _sy - dy * far;
      final mz = _sz - dz * far;
      final near =
          (nx * mx + ny * my + nz * mz) / sqrt(mx * mx + my * my + mz * mz);
      if (near > .6) {
        glare = sheen * sunny * exp((near - 1) * _gloss[finish]);
      }
    }
    final graze = 1 - facing.abs();
    final edge = graze > 0 ? graze * graze * graze * graze : 0.0;
    final sky =
        sheen *
        open *
        (finish == Solid._glass ? .07 + .6 * edge : .02 + .42 * edge) *
        high;
    final both = glare + sky;
    if (both < .014) {
      _solid._shine[i] = 0;
      return;
    }
    final share = glare / both;
    final rest = (1 - share) * 1.7;
    _solid._shine[i] =
        ((both > 1 ? 1.0 : both) * 255).toInt() << 24 |
        Solid._channel(_sunR * share + _skyR * rest) << 16 |
        Solid._channel(_sunG * share + _skyG * rest) << 8 |
        Solid._channel(_sunB * share + _skyB * rest);
  }
}

/// A corner on the canvas, or a place between two of them.
class _Dot {
  const _Dot(
    this.x,
    this.y,
    this.depth,
    this.u,
    this.v,
    this.color,
    this.shine,
  );

  final double x;
  final double y;
  final double depth;
  final double u;
  final double v;
  final int color;
  final int shine;

  static int _mixed(int a, int b) =>
      ((a & 0xFEFEFEFE) >>> 1) +
      ((b & 0xFEFEFEFE) >>> 1) +
      (a & b & 0x01010101);

  /// The middle in space, which on the canvas lies closer to the far end.
  _Dot halfway(_Dot o) {
    final both = depth + o.depth;
    return _Dot(
      (x * depth + o.x * o.depth) / both,
      (y * depth + o.y * o.depth) / both,
      both / 2,
      (u + o.u) / 2,
      (v + o.v) / 2,
      _mixed(color, o.color),
      _mixed(shine, o.shine),
    );
  }
}

/// Triangles in the order they are drawn.
class _Sheet {
  factory _Sheet(ui.Image colours, ui.Offset white) => _Sheet._(
    colours,
    white,
    colours.width.toDouble(),
    colours.height.toDouble(),
  );

  _Sheet._(this.colours, ui.Offset white, this._wide, this._tall)
    : _whiteX = white.dx * _wide,
      _whiteY = white.dy * _tall;

  final ui.Image colours;

  /// Asking the picture for its size is slow in a browser.
  final double _wide;
  final double _tall;
  final double _whiteX;
  final double _whiteY;
  static Float32List _places = Float32List(1 << 18);
  static Float32List _spots = Float32List(1 << 18);
  static Int32List _tints = Int32List(1 << 17);
  int _used = 0;

  void corner(double x, double y, double u, double v, int color) =>
      _add(x, y, u * _wide, v * _tall, color);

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
    for (var i = 0; i < 16; i++)
      if (i % 5 == 0) 1.0 else 0.0,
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
