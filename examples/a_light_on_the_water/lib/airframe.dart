import "dart:math";
import "dart:typed_data";
import "dart:ui" as ui;

import "ocean.dart";
import "solid.dart";
import "space.dart";

/// The paint of a plane with the light of the morning traced into it, at
/// several sizes, and what is needed to let it mirror the sky and the sea.
class Coat {
  const Coat._(this._sizes, this._ways, this._places, this._program);

  static Future<Coat> of(
    ui.Image picture,
    ui.Image ways,
    ui.Image places,
    ui.FragmentProgram program,
  ) async => Coat._((await Skin.of(picture)).sizes, ways, places, program);

  final List<ui.Image> _sizes;
  final ui.Image _ways;
  final ui.Image _places;
  final ui.FragmentProgram _program;

  static const _low = V3(-6.4, -5.8, -1.6);
  static const _span = V3(12.8, 8.6, 4);

  /// How many dots of a picture lie next to each other on a metre of paint,
  /// for a picture that is one dot wide.
  static const _fine = .083;

  static final _shaders = Expando<ui.FragmentShader>();

  /// The pictures it is made of, for whoever has to get them ready.
  Iterable<ui.Image> get pictures => [..._sizes, _ways, _places];

  /// The size to draw with when a metre is [pixels] wide.
  ui.Image _at(double pixels) {
    final wanted = log(max(_sizes.first.width * _fine / pixels, 1)) / ln2;
    return _sizes[(wanted - .35).round().clamp(0, _sizes.length - 1)];
  }

  /// Paint for a plane in [stance] seen by [own], the lens inside that plane.
  /// [tint] is how much of the morning is there.
  (ui.Paint, ui.Image) _paint(
    Lens own,
    Stance stance,
    Hour hour,
    V3 tint,
    double shine,
  ) {
    final picture = _at(own.focal / max(own.eye.length, 1));
    final shader = _shaders[picture] ??= _program.fragmentShader()
      ..setImageSampler(0, picture, filterQuality: ui.FilterQuality.low)
      ..setImageSampler(1, _ways, filterQuality: ui.FilterQuality.low)
      ..setImageSampler(2, _places, filterQuality: ui.FilterQuality.low);
    var at = 0;
    void set(V3 v, double w) {
      for (final value in [v.x, v.y, v.z, w]) {
        shader.setFloat(at++, value);
      }
    }

    set(V3(picture.width * 1.0, picture.height * 1.0, hour.exposure), 1);
    set(own.eye, 0);
    set(stance.wayInside(hour.sun), hour.sunPower * shine);
    set(stance.wayInside(V3.up), 0);
    set(tint, 0);
    set(hour.zenith * shine, 0);
    set(hour.horizon * shine, 0);
    set((hour.deep + hour.scatter * .5) * shine, 0);
    set(hour.sunTint, 0);
    set(_low, 0);
    set(_span, 0);
    return (ui.Paint()..shader = shader, picture);
  }
}

/// A picture for a shape, with all the light that falls on it traced into it.
class LitPicture {
  LitPicture(this.image)
    : _paint = ui.Paint()
        ..shader = ui.ImageShader(
          image,
          ui.TileMode.clamp,
          ui.TileMode.clamp,
          _asItIs,
          filterQuality: ui.FilterQuality.medium,
        );

  static final _asItIs = Float64List(16)
    ..[0] = 1
    ..[5] = 1
    ..[10] = 1
    ..[15] = 1;

  final ui.Image image;
  final ui.Paint _paint;

  /// Draws a dot with it, which gets it ready.
  void touch(ui.Canvas canvas) =>
      canvas.drawRect(const ui.Rect.fromLTWH(0, 0, 2, 2), _paint);
}

/// A shape cut so it can be drawn back to front from any side, wrapped in a
/// [Coat].
class Airframe {
  Airframe._(this._corners, this._tree, this._index, this._across, this._faces)
    : _count = _corners.length ~/ _stride,
      _x = Float32List(_corners.length ~/ _stride),
      _y = Float32List(_corners.length ~/ _stride),
      _depth = Float32List(_corners.length ~/ _stride),
      _faceSeen = Uint8List(_faces.length ~/ 4);

  factory Airframe.read(ByteData data) {
    final mesh = MeshFile(data);
    return Airframe._(
      mesh.floats(mesh.corners * _stride),
      CutTree(mesh.floats(mesh.nodes * 4), mesh.ints(mesh.nodes * 6)),
      mesh.ints(mesh.triangles * 3),
      mesh.ints(mesh.triangles * 3),
      mesh.floats(mesh.faces * 4),
    );
  }

  static const _stride = 6;
  static const _near = .05;

  /// The middle of the plane and how far it reaches from there.
  static const _middle = V3(0, -1.5, .4);
  static const _reach = 7.6;

  /// Whether anything within [reach] of [middle] can be on the canvas.
  static bool _shows(Lens lens, V3 middle, double reach) {
    final close = lens.depth(middle) - reach;
    if (close < -2 * reach) return false;
    if (close < 1) return true;
    final Point(:x, :y) = lens.project(middle);
    final wide = reach * lens.focal / close + 40;
    return x > -wide && x < 1920 + wide && y > -wide && y < 1080 + wide;
  }

  final Float32List _corners;
  final CutTree _tree;
  final Int32List _index;
  final Int32List _across;
  final Float32List _faces;
  final int _count;

  final Float32List _x;
  final Float32List _y;
  final Float32List _depth;
  final Uint8List _faceSeen;
  V3 _eye = V3.zero;

  static final _shared = _Pile();
  final _pile = _shared;

  /// Draws the plane standing in [stance]. [tint] dims the morning that is in
  /// its paint and [shine] what it mirrors.
  void draw(
    ui.Canvas canvas,
    Lens world, {
    required Stance stance,
    required Coat coat,
    required Hour hour,
    V3 tint = const V3(1, 1, 1),
    double shine = 1,
  }) {
    if (!_shows(world, stance.at(_middle), _reach)) return;
    final lens = world.inside(stance);
    _place(lens);
    _see(lens.eye);
    final (paint, picture) = coat._paint(lens, stance, hour, tint, shine);
    _pile.start(picture);
    _tree.walk(lens.eye, _emit);
    if (_pile.isEmpty) return;
    final mesh = _pile.mesh;
    canvas.drawVertices(mesh, ui.BlendMode.modulate, paint);
    mesh.dispose();
  }

  /// Draws it with a [picture] that has all of its light in it already. It may
  /// be all around the lens.
  void drawLit(
    ui.Canvas canvas,
    Lens world, {
    required Stance stance,
    required LitPicture picture,
  }) {
    final lens = world.inside(stance);
    _place(lens);
    _see(lens.eye);
    _pile.start(picture.image);
    _tree.walk(lens.eye, _emit);
    if (_pile.isEmpty) return;
    final mesh = _pile.mesh;
    canvas.drawVertices(mesh, ui.BlendMode.modulate, picture._paint);
    mesh.dispose();
  }

  /// The shadow it throws away from the [sun] on the sea.
  void shadow(
    ui.Canvas canvas,
    Lens lens, {
    required Stance stance,
    required V3 sun,
    required ui.Color color,
    required double soft,
  }) {
    final way = sun * (1 / sun.z);
    final middle = stance.at(_middle);
    final long = _reach * way.length;
    if (!_shows(lens, middle - way * middle.z, long)) return;
    _place(lens.inside(stance), (own) {
      final at = stance.at(own);
      return stance.inside(at - way * at.z);
    });
    final places = _pile.room(_index.length * 2);
    var used = 0;
    for (var t = 0; t < _index.length; t += 3) {
      final a = _index[t];
      final b = _index[t + 1];
      final c = _index[t + 2];
      if (_corners[a * _stride + 5] == _glass) continue;
      if (_depth[a] < 1 || _depth[b] < 1 || _depth[c] < 1) continue;
      final xa = _x[a];
      final ya = _y[a];
      final xb = _x[b];
      final yb = _y[b];
      final xc = _x[c];
      final yc = _y[c];
      if ((xb - xa) * (yc - ya) - (yb - ya) * (xc - xa) <= 0) continue;
      places[used] = xa;
      places[used + 1] = ya;
      places[used + 2] = xb;
      places[used + 3] = yb;
      places[used + 4] = xc;
      places[used + 5] = yc;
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
          ..imageFilter = ui.ImageFilter.blur(sigmaX: soft, sigmaY: soft),
      )
      ..drawVertices(
        mesh,
        ui.BlendMode.dst,
        ui.Paint()..color = color.withValues(alpha: 1),
      )
      ..restore();
    mesh.dispose();
  }

  static final _glassy = Finish.glass.index;
  final _glass = _glassy;

  void _place(Lens lens, [V3 Function(V3)? moved]) {
    var x = const V3(1, 0, 0);
    var y = const V3(0, 1, 0);
    var z = V3.up;
    var zero = V3.zero;
    if (moved != null) {
      zero = moved(V3.zero);
      x = moved(x) - zero;
      y = moved(y) - zero;
      z = moved(z) - zero;
    }
    final from = zero - lens.eye;
    V3 seenAlong(V3 way) => V3(way.dot(x), way.dot(y), way.dot(z));
    final right = lens.right * lens.focal;
    final up = lens.up * lens.focal;
    final V3(x: rx, y: ry, z: rz) = seenAlong(right);
    final V3(x: ux, y: uy, z: uz) = seenAlong(up);
    final V3(x: ax, y: ay, z: az) = seenAlong(lens.ahead);
    final r0 = right.dot(from);
    final u0 = up.dot(from);
    final a0 = lens.ahead.dot(from);
    final c = _corners;
    for (var i = 0, o = 0; i < _count; i++, o += _stride) {
      final px = c[o];
      final py = c[o + 1];
      final pz = c[o + 2];
      final depth = ax * px + ay * py + az * pz + a0;
      final scale = 1 / (depth > _near ? depth : _near);
      _depth[i] = depth;
      _x[i] = 960 + (rx * px + ry * py + rz * pz + r0) * scale;
      _y[i] = 540 - (ux * px + uy * py + uz * pz + u0) * scale;
    }
  }

  void _see(V3 eye) {
    _eye = eye;
    final f = _faces;
    for (var i = 0, o = 0; i < _faceSeen.length; i++, o += 4) {
      final side = f[o] * eye.x + f[o + 1] * eye.y + f[o + 2] * eye.z;
      _faceSeen[i] = side + f[o + 3] > 0 ? 1 : 0;
    }
  }

  void _emit(int from, int count) {
    final pile = _pile;
    final wide = pile.wide;
    final tall = pile.tall;
    for (var t = from * 3; t < (from + count) * 3; t += 3) {
      final a = _index[t];
      final b = _index[t + 1];
      final c = _index[t + 2];
      final behind =
          (_depth[a] < _near ? 1 : 0) +
          (_depth[b] < _near ? 1 : 0) +
          (_depth[c] < _near ? 1 : 0);
      if (behind == 3) continue;
      if (behind > 0) {
        _emitCut(a, b, c);
        continue;
      }
      final xa = _x[a];
      final xb = _x[b];
      final xc = _x[c];
      final ya = _y[a];
      final yb = _y[b];
      final yc = _y[c];
      if (_outside(xa, ya, xb, yb, xc, yc)) continue;
      final glass = _corners[a * _stride + 5] == _glass;
      final turn = (xb - xa) * (yc - ya) - (yb - ya) * (xc - xa);
      if (!glass && turn >= 0) continue;
      final oa = a * _stride + 3;
      final ob = b * _stride + 3;
      final oc = c * _stride + 3;
      final ua = _corners[oa] * wide;
      final va = _corners[oa + 1] * tall;
      final ub = _corners[ob] * wide;
      final vb = _corners[ob + 1] * tall;
      final uc = _corners[oc] * wide;
      final vc = _corners[oc + 1] * tall;
      pile.three(xa, ya, ua, va, xb, yb, ub, vb, xc, yc, uc, vc);
      if (!glass && turn < -_large && _leans(a, b, c)) {
        _divide(
          (x: xa, y: ya, depth: _depth[a], u: ua, v: va),
          (x: xb, y: yb, depth: _depth[b], u: ub, v: vb),
          (x: xc, y: yc, depth: _depth[c], u: uc, v: vc),
          4,
        );
      }
      final ab = _rim(_across[t], a, b, c);
      final bc = _rim(_across[t + 1], a, b, c);
      final ca = _rim(_across[t + 2], a, b, c);
      if (ab > 0) pile.soften(xa, ya, ua, va, xb, yb, ub, vb, ab);
      if (bc > 0) pile.soften(xb, yb, ub, vb, xc, yc, uc, vc, bc);
      if (ca > 0) pile.soften(xc, yc, uc, vc, xa, ya, ua, va, ca);
    }
  }

  /// The part in front of the lens of a triangle that goes on behind it.
  void _emitCut(int a, int b, int c) {
    if (_corners[a * _stride + 5] != _glass && !_facing(a, b, c)) return;
    final ring = <_Dot>[];
    for (final (from, to) in [(a, b), (b, c), (c, a)]) {
      final near = _depth[from] - _near;
      final far = _depth[to] - _near;
      if (near >= 0) ring.add(_dot(from));
      if (near * far >= 0) continue;
      ring.add(_between(from, to, near / (near - far)));
    }
    for (var i = 1; i + 1 < ring.length; i++) {
      _divide(ring[0], ring[i], ring[i + 1], 5);
    }
  }

  bool _facing(int a, int b, int c) {
    V3 at(int i) => V3(
      _corners[i * _stride],
      _corners[i * _stride + 1],
      _corners[i * _stride + 2],
    );
    final corner = at(a);
    return (at(b) - corner).cross(at(c) - corner).dot(_eye - corner) > 0;
  }

  _Dot _dot(int i) {
    final o = i * _stride + 3;
    return (
      x: _x[i],
      y: _y[i],
      depth: _depth[i],
      u: _corners[o] * _pile.wide,
      v: _corners[o + 1] * _pile.tall,
    );
  }

  /// The point on an edge where it comes through the lens. [_place] puts what
  /// is closer than [_near] as if it were that far, so its share is even.
  _Dot _between(int a, int b, double share) {
    double mix(double from, double to) => from + (to - from) * share;
    final from = _dot(a);
    final to = _dot(b);
    double middle(double spot, double depth, double centre) =>
        (spot - centre) * max(depth, _near);
    return (
      x:
          960 +
          mix(middle(from.x, from.depth, 960), middle(to.x, to.depth, 960)) /
              _near,
      y:
          540 +
          mix(middle(from.y, from.depth, 540), middle(to.y, to.depth, 540)) /
              _near,
      depth: _near,
      u: mix(from.u, to.u),
      v: mix(from.v, to.v),
    );
  }

  /// Whether a large triangle is so steep that its paint would lie crooked: it
  /// is laid on flat, without knowing that far is smaller.
  bool _leans(int a, int b, int c) {
    final da = _depth[a];
    final db = _depth[b];
    final dc = _depth[c];
    final close = da < db ? (da < dc ? da : dc) : (db < dc ? db : dc);
    final far = da > db ? (da > dc ? da : dc) : (db > dc ? db : dc);
    return far >= close * 1.05;
  }

  static const _large = 1800;

  static double _size(
    double xa,
    double ya,
    double xb,
    double yb,
    double xc,
    double yc,
  ) => ((xb - xa) * (yc - ya) - (yb - ya) * (xc - xa)).abs();

  /// Whether nothing of a triangle can be on the canvas.
  static bool _outside(
    double xa,
    double ya,
    double xb,
    double yb,
    double xc,
    double yc,
  ) =>
      xa < 0 && xb < 0 && xc < 0 ||
      xa > 1920 && xb > 1920 && xc > 1920 ||
      ya < 0 && yb < 0 && yc < 0 ||
      ya > 1080 && yb > 1080 && yc > 1080;

  void _divide(_Dot a, _Dot b, _Dot c, int times) {
    if (_outside(a.x, a.y, b.x, b.y, c.x, c.y)) return;
    if (times == 0 || _size(a.x, a.y, b.x, b.y, c.x, c.y) <= _large) {
      _pile.three(a.x, a.y, a.u, a.v, b.x, b.y, b.u, b.v, c.x, c.y, c.u, c.v);
      return;
    }
    final ab = _halfway(a, b);
    final bc = _halfway(b, c);
    final ca = _halfway(c, a);
    _divide(a, ab, ca, times - 1);
    _divide(ab, b, bc, times - 1);
    _divide(ca, bc, c, times - 1);
    _divide(ab, bc, ca, times - 1);
  }

  /// The middle in space, which on the canvas lies closer to the far end.
  static _Dot _halfway(_Dot a, _Dot b) {
    final both = a.depth + b.depth;
    return (
      x: (a.x * a.depth + b.x * b.depth) / both,
      y: (a.y * a.depth + b.y * b.depth) / both,
      depth: both / 2,
      u: (a.u + b.u) / 2,
      v: (a.v + b.v) / 2,
    );
  }

  static const _soft = 1.15;

  /// How wide the soft rim is along an edge of a triangle, for what is
  /// [across] it. Only an edge that stands against something else has one. The
  /// open edge of a sheet seen from its side has next to none, or it would
  /// reach over what is right in front of it.
  double _rim(int across, int a, int b, int c) {
    if (across == -1) return 0;
    if (across >= 0) return _faceSeen[across] == 1 ? 0 : _soft;
    final oa = a * _stride;
    final ob = b * _stride;
    final oc = c * _stride;
    final x = _corners[oa];
    final y = _corners[oa + 1];
    final z = _corners[oa + 2];
    final ux = _corners[ob] - x;
    final uy = _corners[ob + 1] - y;
    final uz = _corners[ob + 2] - z;
    final vx = _corners[oc] - x;
    final vy = _corners[oc + 1] - y;
    final vz = _corners[oc + 2] - z;
    final nx = uy * vz - uz * vy;
    final ny = uz * vx - ux * vz;
    final nz = ux * vy - uy * vx;
    final wx = _eye.x - x;
    final wy = _eye.y - y;
    final wz = _eye.z - z;
    final long =
        sqrt(nx * nx + ny * ny + nz * nz) * sqrt(wx * wx + wy * wy + wz * wz);
    final turned = (nx * wx + ny * wy + nz * wz).abs() / (long + 1e-12);
    return _soft * min(1, turned * turned * 5);
  }
}

typedef _Dot = ({double x, double y, double depth, double u, double v});

/// The triangles of one plane on their way to the canvas. It is kept, so a
/// frame does not ask for new memory.
class _Pile {
  Float32List _places = Float32List(1 << 19);
  Float32List _spots = Float32List(1 << 19);
  Int32List _covers = Int32List(1 << 18);
  int _used = 0;

  /// The size of the picture the paint comes from.
  double wide = 0;
  double tall = 0;

  bool get isEmpty => _used == 0;

  void start(ui.Image picture) {
    wide = picture.width.toDouble();
    tall = picture.height.toDouble();
    _used = 0;
  }

  /// Room for [count] numbers that nothing else needs before the next plane.
  Float32List room(int count) {
    while (_places.length < count) {
      _grow();
    }
    return _places;
  }

  ui.Vertices get mesh => ui.Vertices.raw(
    ui.VertexMode.triangles,
    Float32List.sublistView(_places, 0, _used * 2),
    textureCoordinates: Float32List.sublistView(_spots, 0, _used * 2),
    colors: Int32List.sublistView(_covers, 0, _used),
  );

  void three(
    double xa,
    double ya,
    double ua,
    double va,
    double xb,
    double yb,
    double ub,
    double vb,
    double xc,
    double yc,
    double uc,
    double vc,
  ) {
    if (_used + 6 > _covers.length) _grow();
    _corner(xa, ya, ua, va, _whole);
    _corner(xb, yb, ub, vb, _whole);
    _corner(xc, yc, uc, vc, _whole);
  }

  static const _whole = 0xFFFFFFFF;
  static const _gone = 0x00FFFFFF;

  /// A mesh has hard edges, so every edge against the background gets a rim
  /// that is [wide] pixels and fades out.
  void soften(
    double xa,
    double ya,
    double ua,
    double va,
    double xb,
    double yb,
    double ub,
    double vb,
    double wide,
  ) {
    final dx = xb - xa;
    final dy = yb - ya;
    final length = sqrt(dx * dx + dy * dy);
    if (length < .05) return;
    final ox = -dy / length * wide;
    final oy = dx / length * wide;
    if (_used + 6 > _covers.length) _grow();
    _corner(xa, ya, ua, va, _whole);
    _corner(xb, yb, ub, vb, _whole);
    _corner(xb + ox, yb + oy, ub, vb, _gone);
    _corner(xa, ya, ua, va, _whole);
    _corner(xb + ox, yb + oy, ub, vb, _gone);
    _corner(xa + ox, ya + oy, ua, va, _gone);
  }

  void _corner(double x, double y, double u, double v, int cover) {
    final at = _used * 2;
    _places[at] = x;
    _places[at + 1] = y;
    _spots[at] = u;
    _spots[at + 1] = v;
    _covers[_used++] = cover;
  }

  void _grow() {
    _places = Float32List(_places.length * 2)..setAll(0, _places);
    _spots = Float32List(_spots.length * 2)..setAll(0, _spots);
    _covers = Int32List(_covers.length * 2)..setAll(0, _covers);
  }
}

/// A propeller that turns too fast to see: a veil with a wake in it.
class Propeller {
  const Propeller();

  static const _place = 2.29;
  static const _reach = 1.1;
  static const _around = 72;
  static const _rings = [.16, .35, .6, .85, 1.0, 1.06, 1.1];

  /// Whether the plane hides it from [lens], so that it is drawn first.
  static bool isBehind(Lens lens, Stance stance) =>
      stance.inside(lens.eye).y < _place;

  /// Draws it at [spin] on a plane in [stance], in the light of the hour.
  void draw(
    ui.Canvas canvas,
    Lens world,
    Stance stance,
    Light light,
    double spin,
  ) {
    final lens = world.inside(stance);
    final places = Float32List(_rings.length * _around * 2);
    final tints = Int32List(_rings.length * _around);
    var i = 0;
    for (final r in _rings) {
      for (var k = 0; k < _around; k++) {
        final a = k / _around * 2 * pi;
        final at = V3(r * cos(a), _place, r * sin(a));
        if (lens.depth(at) < .1) return;
        final Point(:x, :y) = lens.project(at);
        places[i * 2] = x;
        places[i * 2 + 1] = y;
        tints[i++] = Solid.blade(k / _around, r / _reach, spin, light, 1);
      }
    }
    final mesh = ui.Vertices.raw(
      ui.VertexMode.triangles,
      places,
      colors: tints,
      indices: _triangles,
    );
    canvas.drawVertices(mesh, ui.BlendMode.dst, ui.Paint());
    mesh.dispose();
  }

  static final _triangles = Uint16List.fromList([
    for (var r = 0; r + 1 < _rings.length; r++)
      for (var k = 0; k < _around; k++)
        for (final (ring, spoke) in const [
          (0, 0),
          (0, 1),
          (1, 1),
          (0, 0),
          (1, 1),
          (1, 0),
        ])
          (r + ring) * _around + (k + spoke) % _around,
  ]);
}
