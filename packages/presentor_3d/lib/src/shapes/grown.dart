part of "../shape.dart";

/// One form that a [Shape.grown] is made of.
///
/// Its [soft] says over how many pixels it flows into what is there already.
/// Places are x, y and z from where the solid stands, in pixels.
@immutable
class Growth {
  /// A bone from [from] to [to], [radius] thick, or [ending] at its far end.
  const Growth.bone(
    this.from,
    (double, double, double) this.to,
    double radius, {
    double? ending,
    this.soft = 4,
  }) : radii = (radius, ending ?? radius, 0),
       isGroove = false;

  /// An egg around [from] that reaches [radii] to its sides.
  const Growth.egg(this.from, this.radii, {this.soft = 4})
    : to = null,
      isGroove = false;

  /// A groove from [from] to [to] pressed into what is there, as a crease in
  /// skin is.
  const Growth.groove(
    this.from,
    (double, double, double) this.to,
    double radius, {
    this.soft = 4,
  }) : radii = (radius, radius, 0),
       isGroove = true;

  /// Where it begins, or the middle of an egg.
  final (double, double, double) from;

  /// Where it ends, or null for an egg.
  final (double, double, double)? to;

  /// How thick it is at both ends, or how far an egg reaches to its sides.
  final (double, double, double) radii;

  /// Over how many pixels it flows into the rest.
  final double soft;

  /// Whether it is taken away instead of added.
  final bool isGroove;

  @override
  bool operator ==(Object other) =>
      other is Growth &&
      other.from == from &&
      other.to == to &&
      other.radii == radii &&
      other.soft == soft &&
      other.isGroove == isGroove;

  @override
  int get hashCode => Object.hash(from, to, radii, soft, isGroove);

  /// The box that it and what it does to the rest is in.
  (Vector3, Vector3) get _box {
    final a = from._point;
    final (x, y, z) = radii;
    final reach = to == null ? Vector3(x, y, z) : Vector3.all(max(x, y));
    final b = to?._point ?? a;
    final low = Vector3.zero();
    final high = Vector3.zero();
    Vector3.min(a, b, low);
    Vector3.max(a, b, high);
    return (low - reach, high + reach);
  }

  /// How far [x], [y], [z] is from its skin, less than 0 inside.
  double Function(double x, double y, double z) get _distance {
    final (ax, ay, az) = from;
    final (ra, rb, rc) = radii;
    if (to case (final bx, final by, final bz)) {
      final (dx, dy, dz) = (bx - ax, by - ay, bz - az);
      final long = max(dx * dx + dy * dy + dz * dz, 1e-9);
      return (x, y, z) {
        final (px, py, pz) = (x - ax, y - ay, z - az);
        final t = ((px * dx + py * dy + pz * dz) / long).clamp(0.0, 1.0);
        final (ox, oy, oz) = (px - dx * t, py - dy * t, pz - dz * t);
        return sqrt(ox * ox + oy * oy + oz * oz) - (ra + (rb - ra) * t);
      };
    }
    final thin = min(ra, min(rb, rc));
    return (x, y, z) {
      final (px, py, pz) = ((x - ax) / ra, (y - ay) / rb, (z - az) / rc);
      final share = sqrt(px * px + py * py + pz * pz);
      return (share - 1) * thin * sqrt(share.clamp(.4, 1.4));
    };
  }
}

extension on (double, double, double) {
  Vector3 get _point => Vector3($1, $2, $3);
}

/// Bones and eggs grown together under one skin.
class _GrownShape extends Shape {
  _GrownShape(
    this.growths, {
    required this.surface,
    required this.detail,
    this.print,
  }) : assert(growths.isNotEmpty, "Something has to grow"),
       assert(detail > 0, "The detail is a size in pixels");

  factory _GrownShape.of(
    List<Growth> growths, {
    required Surface surface,
    double detail = 1.5,
    Print? print,
  }) => _GrownShape(growths, surface: surface, detail: detail, print: print);

  final List<Growth> growths;
  final Surface surface;
  final double detail;
  final Print? print;

  late final (Vector3, Vector3) _box = () {
    final low = Vector3.all(double.infinity);
    final high = Vector3.all(-double.infinity);
    for (final growth in growths) {
      if (growth.isGroove) continue;
      final (from, to) = growth._box;
      Vector3.min(low, from, low);
      Vector3.max(high, to, high);
    }
    return (low, high);
  }();

  @override
  late final List<Piece> pieces = [_Field(this).skin()];

  @override
  Size get face => print?.size ?? footprint.first.$1.getBounds().size;

  @override
  late final List<(Path, Surface)> footprint = [
    (
      growths.where((it) => !it.isGroove).fold(Path(), (path, growth) {
        final (low, high) = growth._box;
        return Path.combine(
          PathOperation.union,
          path,
          Path()..addOval(Rect.fromLTRB(low.x, low.y, high.x, high.y)),
        );
      }),
      surface,
    ),
  ];

  @override
  (Vector3, double) get around {
    final (low, high) = _box;
    final middle = (low + high).scaled(.5);
    return (
      enginePoint(middle.x, middle.y, middle.z),
      (high - low).length / 2 * unitsPerPixel,
    );
  }

  @override
  double get rise => _box.$2.z;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _GrownShape &&
          other.detail == detail &&
          other.surface == surface &&
          other.print == print &&
          listEquals(other.growths, growths);

  @override
  late final int hashCode = Object.hash(
    Object.hashAll(growths),
    detail,
    surface,
    print,
  );
}

/// How far every point of a grid is from the skin of a [_GrownShape].
class _Field {
  _Field(this.shape) {
    final (low, high) = shape._box;
    _low = low - Vector3.all(3 * _step);
    final size = high - low + Vector3.all(6 * _step);
    _wide = (size.x / _step).ceil() + 1;
    _deep = (size.y / _step).ceil() + 1;
    _high = (size.z / _step).ceil() + 1;
    _far = Float32List(_wide * _deep * _high)..fillRange(0, _count, 1e3);
    shape.growths.forEach(_grow);
  }

  final _GrownShape shape;
  late final Vector3 _low;
  late final int _wide;
  late final int _deep;
  late final int _high;
  late final Float32List _far;

  double get _step => shape.detail;

  int get _count => _wide * _deep * _high;

  /// Joins or takes away [growth]. It only reaches a little around itself; far
  /// from the skin no one asks how far it is.
  void _grow(Growth growth) {
    final (from, to) = growth._box;
    final soft = max(growth.soft, 1e-6);
    final margin = soft + 3 * _step;
    (int, int) span(double from, double to, double low, int count) => (
      ((from - margin - low) / _step).floor().clamp(0, count - 1),
      ((to + margin - low) / _step).ceil().clamp(0, count - 1),
    );
    final (x0, x1) = span(from.x, to.x, _low.x, _wide);
    final (y0, y1) = span(from.y, to.y, _low.y, _deep);
    final (z0, z1) = span(from.z, to.z, _low.z, _high);
    final distance = growth._distance;
    for (var k = z0; k <= z1; k++) {
      final z = _low.z + k * _step;
      for (var j = y0; j <= y1; j++) {
        final y = _low.y + j * _step;
        var at = (k * _deep + j) * _wide + x0;
        for (var i = x0; i <= x1; i++, at++) {
          final before = _far[at];
          if (growth.isGroove && before > margin) continue;
          final own = distance(_low.x + i * _step, y, z);
          final other = growth.isGroove ? -own : own;
          final apart = growth.isGroove ? other - before : before - other;
          final share = (.5 + .5 * apart / soft).clamp(0.0, 1.0);
          final round = soft * share * (1 - share);
          _far[at] =
              before +
              (other - before) * share +
              (growth.isGroove ? round : -round);
        }
      }
    }
  }

  Vector3 _slope(double x, double y, double z) {
    double far(double x, double y, double z) {
      final i = x.floor().clamp(0, _wide - 2);
      final j = y.floor().clamp(0, _deep - 2);
      final k = z.floor().clamp(0, _high - 2);
      final (u, v, w) = (x - i, y - j, z - k);
      final at = (k * _deep + j) * _wide + i;
      double row(int at) => _far[at] * (1 - u) + _far[at + 1] * u;
      double side(int at) => row(at) * (1 - v) + row(at + _wide) * v;
      return side(at) * (1 - w) + side(at + _wide * _deep) * w;
    }

    const e = .75;
    return Vector3(
      far(x + e, y, z) - far(x - e, y, z),
      far(x, y + e, z) - far(x, y - e, z),
      far(x, y, z + e) - far(x, y, z - e),
    )..normalize();
  }

  /// The skin where the distance is 0: one point in every cell that it passes
  /// through, in the middle of where it crosses the edges of that cell, joined
  /// with those around the same edge.
  Piece skin() {
    final list = _CornerList();
    final onto = switch (shape.print) {
      Print(:final spot?, :final size?) => (
        Matrix4.inverted(spot.toParent),
        size,
      ),
      _ => null,
    };
    final layer = _wide * _deep;
    var below = Int32List(layer)..fillRange(0, layer, -1);
    var here = Int32List(layer)..fillRange(0, layer, -1);
    const corners = [
      (0, 0, 0), (1, 0, 0), (0, 1, 0), (1, 1, 0), //
      (0, 0, 1), (1, 0, 1), (0, 1, 1), (1, 1, 1),
    ];
    const edges = [
      (0, 1), (2, 3), (4, 5), (6, 7), (0, 2), (1, 3), //
      (4, 6), (5, 7), (0, 4), (1, 5), (2, 6), (3, 7),
    ];
    final steps = [
      for (final (x, y, z) in corners) (z * _deep + y) * _wide + x,
    ];
    void face(int a, int b, int c, int d, {required bool isTurned}) =>
        list.indices.addAll(isTurned ? [a, c, b, a, d, c] : [a, b, c, a, c, d]);

    for (var k = 0; k < _high - 1; k++) {
      for (var j = 0; j < _deep - 1; j++) {
        for (var i = 0; i < _wide - 1; i++) {
          final at = (k * _deep + j) * _wide + i;
          final cell = j * _wide + i;
          var inside = 0;
          for (final step in steps) {
            if (_far[at + step] < 0) inside++;
          }
          if (inside == 0 || inside == 8) {
            here[cell] = -1;
            continue;
          }
          var (x, y, z, crossed) = (0.0, 0.0, 0.0, 0);
          for (final (a, b) in edges) {
            final (from, to) = (_far[at + steps[a]], _far[at + steps[b]]);
            if (from < 0 == to < 0) continue;
            final t = from / (from - to);
            final (ax, ay, az) = corners[a];
            final (bx, by, bz) = corners[b];
            x += ax + (bx - ax) * t;
            y += ay + (by - ay) * t;
            z += az + (bz - az) * t;
            crossed++;
          }
          x = i + x / crossed;
          y = j + y / crossed;
          z = k + z / crossed;
          final point = _low + Vector3(x, y, z).scaled(_step);
          final spot = switch (onto) {
            null => Offset.zero,
            (final toPage, final size) => toPage.pageOf(point, size),
          };
          here[cell] = list.add(point, _slope(x, y, z), spot.dx, spot.dy);
          if (i == 0 || j == 0 || k == 0) continue;
          final starts = _far[at] < 0;
          if (starts != _far[at + 1] < 0) {
            face(
              here[cell],
              here[cell - _wide],
              below[cell - _wide],
              below[cell],
              isTurned: starts,
            );
          }
          if (starts != _far[at + _wide] < 0) {
            face(
              here[cell],
              below[cell],
              below[cell - 1],
              here[cell - 1],
              isTurned: starts,
            );
          }
          if (starts != _far[at + layer] < 0) {
            face(
              here[cell],
              here[cell - 1],
              here[cell - 1 - _wide],
              here[cell - _wide],
              isTurned: starts,
            );
          }
        }
      }
      (below, here) = (here, below);
    }
    return list.piece(shape.surface, top: shape.print != null);
  }
}
