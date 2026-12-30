part of "../shape.dart";

/// How the page of a solid lies on a [Shape.skin].
@immutable
class Print {
  /// Pressed straight onto the skin from [spot], where a page of [size] lies
  /// flat, as a drawing of the side of a thing is.
  const Print.from(Spot this.spot, Size this.size);

  /// Wrapped around it, from its first point to its last. Give a [size] to a
  /// skin that bends, so that its page stays the same meanwhile.
  const Print.wrapped([this.size]) : spot = null;

  /// Where the page lies before it is pressed on, or null when it is wrapped.
  final Spot? spot;

  /// The size of the page in pixels, or null for that of the skin.
  final Size? size;

  @override
  bool operator ==(Object other) =>
      other is Print && other.spot == spot && other.size == size;

  @override
  int get hashCode => Object.hash(spot, size);

  @override
  String toString() =>
      spot == null ? "Print.wrapped($size)" : "Print.from($spot, $size)";
}

/// Rows of points with a surface between them.
class _SkinShape extends Shape {
  _SkinShape(
    this.points,
    this.columns, {
    required this.surface,
    this.isAround = false,
    this.hasEnds = false,
    this.crease = Shape.usualCrease,
    this.print,
  }) : assert(columns > 1, "A row needs two points"),
       assert(points.length >= 2 * columns, "A skin needs two rows");

  factory _SkinShape.of(
    List<List<(double, double, double)>> rows, {
    required Surface surface,
    bool isAround = false,
    bool hasEnds = false,
    double crease = Shape.usualCrease,
    Print? print,
  }) {
    final columns = rows.first.length;
    if (rows.any((row) => row.length != columns)) {
      throw ArgumentError("Every row of a skin needs as many points");
    }
    return _SkinShape(
      [
        for (final row in rows)
          for (final (x, y, z) in row) Vector3(x, y, z),
      ],
      columns,
      surface: surface,
      isAround: isAround,
      hasEnds: hasEnds,
      crease: crease,
      print: print,
    );
  }

  /// [profile] turned around the way out of the page.
  factory _SkinShape.turned(
    List<(double, double)> profile, {
    required Surface surface,
    required int sides,
    required double crease,
  }) => _SkinShape(
    [
      for (final (radius, z) in profile)
        for (var side = 0; side < sides; side++)
          Vector3(
            radius * cosOf(360 / sides * side),
            radius * sinOf(360 / sides * side),
            z,
          ),
    ],
    sides,
    surface: surface,
    isAround: true,
    hasEnds: true,
    crease: crease,
  );

  /// A bar along [points] with a flat side towards what [out] says.
  factory _SkinShape.rail(
    List<(double, double, double)> points, {
    required double width,
    required double thickness,
    required double corner,
    required Surface surface,
    required (double, double, double)? facing,
    required (double, double, double)? towards,
  }) {
    if ((facing == null) == (towards == null)) {
      throw ArgumentError("A rail faces one way or is turned towards a point");
    }
    final round = min(corner, min(width, thickness) / 2);
    const steps = 3;
    final section = [
      for (final (x, y, from) in const [
        (1, 1, 0),
        (-1, 1, 90),
        (-1, -1, 180),
        (1, -1, 270),
      ])
        for (var step = 0; step <= (round > 0 ? steps : 0); step++)
          if (from + 90 / steps * step case final angle)
            (
              x * (width / 2 - round) + round * cosOf(angle),
              y * (thickness / 2 - round) + round * sinOf(angle),
            ),
    ];
    final line = [for (final (x, y, z) in points) Vector3(x, y, z)];
    return _SkinShape(
      [
        for (final (index, point) in line.indexed)
          if (line[min(index + 1, line.length - 1)] - line[max(index - 1, 0)]
              case final way)
            if (switch ((facing, towards)) {
                  ((final x, final y, final z), _) => Vector3(x, y, z),
                  (_, (final x, final y, final z)) => Vector3(x, y, z) - point,
                  _ => Vector3.zero(),
                }
                case final out)
              if ((out - way.scaled(out.dot(way) / way.length2)).normalized()
                  case final up)
                if (way.normalized().cross(up) case final side)
                  for (final (across, high) in section)
                    point + side.scaled(across) + up.scaled(high),
      ],
      section.length,
      surface: surface,
      isAround: true,
      hasEnds: true,
    );
  }

  final List<Vector3> points;
  final int columns;
  final bool isAround;
  final bool hasEnds;
  final double crease;
  final Print? print;
  final Surface surface;

  int get _rows => points.length ~/ columns;

  Vector3 _point(int row, int column) =>
      points[row * columns + column % columns];

  late final Size _spread = () {
    double length(int count, Vector3 Function(int at) point) {
      var sum = 0.0;
      for (var at = 1; at < count; at++) {
        sum += point(at).distanceTo(point(at - 1));
      }
      return sum;
    }

    final across = columns + (isAround ? 1 : 0);
    return Size(
      length(across, (at) => _point(_rows ~/ 2, at)),
      length(_rows, (at) => _point(at, columns ~/ 2)),
    );
  }();

  @override
  Size get face => print?.size ?? _spread;

  @override
  List<Piece> get pieces {
    final mesh = _Mesh();
    final across = columns + (isAround ? 1 : 0);
    final onto = switch (print) {
      Print(:final spot?, :final size?) => (
        Matrix4.inverted(spot.toParent),
        size,
      ),
      _ => null,
    };
    for (var row = 0; row < _rows; row++) {
      for (var column = 0; column < across; column++) {
        final point = _point(row, column);
        mesh.add(point, switch (onto) {
          null => Offset(column / (across - 1), row / (_rows - 1)),
          (final toPage, final size) => toPage.pageOf(point, size),
        });
      }
    }
    for (var row = 0; row < _rows - 1; row++) {
      for (var column = 0; column < across - 1; column++) {
        final a = row * across + column;
        mesh.quad(a, a + 1, a + across, a + across + 1);
      }
    }
    if (hasEnds) {
      for (final row in [0, _rows - 1]) {
        final middle = [
          for (var column = 0; column < columns; column++) _point(row, column),
        ].reduce((a, b) => a + b).scaled(1 / columns);
        final centre = mesh.add(middle, const Offset(.5, .5));
        for (var column = 0; column < columns; column++) {
          final a = row * across + column;
          mesh.triangle(centre, row == 0 ? a + 1 : a, row == 0 ? a : a + 1);
        }
      }
    }
    if (isAround) mesh.turnOut();
    return [
      mesh.piece(
        surface,
        crease: crease,
        top: print != null,
        isOpen: !isAround,
      ),
    ];
  }

  @override
  List<(Path, Surface)> get footprint {
    final path = Path();
    final across = columns - (isAround ? 0 : 1);
    for (var row = 0; row < _rows - 1; row++) {
      for (var column = 0; column < across; column++) {
        path.addPolygon([
          for (final corner in [
            _point(row, column),
            _point(row, column + 1),
            _point(row + 1, column + 1),
            _point(row + 1, column),
          ])
            Offset(corner.x, corner.y),
        ], true);
      }
    }
    return [(path, surface)];
  }

  late final (Vector3, Vector3) _box = () {
    final low = points.first.clone();
    final high = points.first.clone();
    for (final point in points) {
      Vector3.min(low, point, low);
      Vector3.max(high, point, high);
    }
    return (low, high);
  }();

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

  /// Smaller than this, in pixels, no bounced light is seen of it.
  static const _seenBy = 60.0;

  /// Nor when it is as thin as this.
  static const _thin = 18.0;

  @override
  List<RoughForm> get rough {
    final (low, high) = _box;
    if ((high - low).length < _seenBy) return const [];
    if (isAround) {
      final girth = _spread.width / pi;
      if (min(girth, max(_spread.height, girth)) < _thin) return const [];
    }
    List<int> some(int count, int most) {
      final steps = min(count - 1, most);
      return [
        for (var at = 0; at <= steps; at++) (at * (count - 1) / steps).round(),
      ];
    }

    final mesh = _Mesh();
    final downs = some(_rows, 6);
    final acrosses = some(columns + (isAround ? 1 : 0), isAround ? 6 : 8);
    for (final row in downs) {
      for (final column in acrosses) {
        mesh.add(_point(row, column));
      }
    }
    for (var row = 0; row < downs.length - 1; row++) {
      for (var column = 0; column < acrosses.length - 1; column++) {
        final a = row * acrosses.length + column;
        final c = a + acrosses.length;
        mesh.quad(a, a + 1, c, c + 1);
      }
    }
    if (isAround) mesh.turnOut();
    return [(corners: mesh.corners, surface: surface, isOpen: !isAround)];
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _SkinShape &&
          other.columns == columns &&
          other.isAround == isAround &&
          other.hasEnds == hasEnds &&
          other.crease == crease &&
          other.print == print &&
          other.surface == surface &&
          listEquals(other.points, points);

  @override
  late final int hashCode = Object.hash(
    Object.hashAll(points),
    columns,
    isAround,
    hasEnds,
    crease,
    print,
    surface,
  );
}

extension on Matrix4 {
  /// Where [point] of the slide lies on a page of [size], from 0 to 1, when
  /// this takes it to the page.
  Offset pageOf(Vector3 point, Size size) {
    final flat = transformed3(enginePoint(point.x, point.y, point.z));
    return Offset(
      .5 + flat.x / unitsPerPixel / size.width,
      .5 + flat.z / unitsPerPixel / size.height,
    );
  }
}

/// Triangles that still share their corners.
class _Mesh {
  final _points = <Vector3>[];
  final _onPage = <Offset>[];
  final _triangles = <int>[];

  /// Adds the point [at] of the slide.
  int add(Vector3 at, [Offset onPage = Offset.zero]) {
    _points.add(enginePoint(at.x, at.y, at.z));
    _onPage.add(onPage);
    return _points.length - 1;
  }

  /// Adds a triangle, counterclockwise as seen on the slide from its outside.
  void triangle(int a, int b, int c) => _triangles.addAll([a, b, c]);

  /// Adds two triangles between [a] and [b] and what is below them, [c] and
  /// [d], with the outside towards the viewer.
  void quad(int a, int b, int c, int d) {
    triangle(a, c, b);
    triangle(b, c, d);
  }

  Vector3 _across(int triangle) {
    final a = _points[_triangles[triangle * 3]];
    return (_points[_triangles[triangle * 3 + 1]] - a).cross(
      _points[_triangles[triangle * 3 + 2]] - a,
    );
  }

  int get _count => _triangles.length ~/ 3;

  /// Turns every triangle over when together they face in.
  void turnOut() {
    final middle = _points.reduce((a, b) => a + b).scaled(1 / _points.length);
    var volume = 0.0;
    for (var triangle = 0; triangle < _count; triangle++) {
      volume += (_points[_triangles[triangle * 3]] - middle).dot(
        _across(triangle),
      );
    }
    if (volume >= 0) return;
    for (var at = 0; at < _triangles.length; at += 3) {
      final last = _triangles[at + 1];
      _triangles[at + 1] = _triangles[at + 2];
      _triangles[at + 2] = last;
    }
  }

  /// The corners of every triangle, nine numbers each.
  Float32List get corners =>
      _corners([for (final corner in _triangles) _points[corner]]);

  /// A number for the place of every point, the same for points in one place.
  /// A mesh that bends is made for every picture, so it is found with plain
  /// numbers: points whose numbers mix to the same one are told apart in a
  /// chain.
  List<int> _places() {
    int rounded(double value) => (value * 1e5).round();
    final firsts = <int, int>{};
    final next = <int>[];
    final spots = <int>[];
    final placeOf = <int>[];
    for (final point in _points) {
      final x = rounded(point.x);
      final y = rounded(point.y);
      final z = rounded(point.z);
      final mixed = x * 73856093 ^ y * 19349663 ^ z * 83492791;
      final first = firsts[mixed] ?? -1;
      var place = first;
      while (place >= 0 &&
          (spots[place * 3] != x ||
              spots[place * 3 + 1] != y ||
              spots[place * 3 + 2] != z)) {
        place = next[place];
      }
      if (place < 0) {
        place = next.length;
        next.add(first);
        firsts[mixed] = place;
        spots
          ..add(x)
          ..add(y)
          ..add(z);
      }
      placeOf.add(place);
    }
    return placeOf;
  }

  /// Which way [normal] points, in steps too small to see, as one number.
  static int _packed(Vector3 normal) {
    int step(double value) => (value * 512).round() + 512;
    return step(normal.x) << 22 | step(normal.y) << 11 | step(normal.z);
  }

  /// These triangles as a piece that is smooth wherever two of them meet at
  /// less than [crease] degrees.
  Piece piece(
    Surface surface, {
    required double crease,
    bool top = false,
    bool isOpen = false,
  }) {
    final placeOf = _places();
    final ways = <Vector3>[];
    final kept = <int>[];
    final around = List.generate(
      placeOf.fold(0, (most, it) => max(most, it + 1)),
      (_) => <int>[],
    );
    for (var triangle = 0; triangle < _count; triangle++) {
      final way = _across(triangle);
      if (way.length2 < 1e-16) continue;
      for (var at = 0; at < 3; at++) {
        around[placeOf[_triangles[triangle * 3 + at]]].add(ways.length);
      }
      ways.add(way);
      kept.add(triangle);
    }
    final facing = [for (final way in ways) way.normalized()];
    final least = cosOf(crease);
    final made = List.generate(_points.length, (_) => <(int, int)>[]);
    final positions = <double>[];
    final normals = <double>[];
    final onPage = <double>[];
    final indices = <int>[];
    for (final (index, triangle) in kept.indexed) {
      for (var at = 0; at < 3; at++) {
        final corner = _triangles[triangle * 3 + at];
        final normal = Vector3.zero();
        for (final other in around[placeOf[corner]]) {
          if (facing[index].dot(facing[other]) >= least) {
            normal.add(ways[other]);
          }
        }
        normal.normalize();
        final way = _packed(normal);
        final known = made[corner];
        var place = -1;
        for (final (other, index) in known) {
          if (other == way) place = index;
        }
        if (place < 0) {
          place = positions.length ~/ 3;
          known.add((way, place));
          positions.addAll(_points[corner].storage);
          normals.addAll(normal.storage);
          onPage.addAll([_onPage[corner].dx, _onPage[corner].dy]);
        }
        indices.add(place);
      }
    }
    return Piece(
      positions: Float32List.fromList(positions),
      normals: Float32List.fromList(normals),
      onPage: Float32List.fromList(onPage),
      indices: indices,
      surface: surface,
      top: top,
      isOpen: isOpen,
    );
  }
}
