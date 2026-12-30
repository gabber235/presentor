import "dart:math";
import "dart:ui"
    show
        Color,
        Offset,
        Path,
        PathMetric,
        PathOperation,
        RRect,
        Radius,
        Rect,
        Size;

import "package:collection/collection.dart";
import "package:flutter/foundation.dart";
import "package:presentor_3d/src/axes.dart";
import "package:presentor_3d/src/spot.dart";
import "package:scene3d/src/canvas/earcut.dart";
import "package:vector_math/vector_math.dart" show Matrix4, Vector3;

part "shapes/grown.dart";
part "shapes/lamp.dart";
part "shapes/skin.dart";

/// The small unevenness of a real material, such as the grain of leather or
/// the cloudiness of old paint. Sizes are pixels of the slide.
@immutable
class Grain {
  /// Creates grain of bumps that are [size] wide.
  const Grain({
    this.size = 2,
    this.depth = .2,
    this.patches = 60,
    this.uneven = .15,
  }) : assert(size > 0 && patches > 0, "Grain needs a size");

  /// How wide one bump is.
  final double size;

  /// How far the bumps bend the light, from 0 for none to about 1.
  final double depth;

  /// How wide the patches are that look a little different from the rest.
  final double patches;

  /// How much lighter or darker, smoother or duller those patches are, from 0
  /// to 1.
  final double uneven;

  @override
  bool operator ==(Object other) =>
      other is Grain &&
      other.size == size &&
      other.depth == depth &&
      other.patches == patches &&
      other.uneven == uneven;

  @override
  int get hashCode => Object.hash(size, depth, patches, uneven);

  @override
  String toString() =>
      "Grain(size: $size, depth: $depth, patches: $patches, uneven: $uneven)";
}

/// What a surface looks like: its colour and how light behaves on it.
@immutable
class Surface {
  /// Creates a surface of [color], matt unless told otherwise.
  const Surface(
    this.color, {
    this.rough = .7,
    this.metal = 0,
    this.glow = 0,
    this.grain,
  });

  /// Its own colour, as in a flat drawing.
  final Color color;

  /// How matt it is: 0 mirrors, 1 has no shine.
  final double rough;

  /// How much of a metal it is, from 0 to 1.
  final double metal;

  /// How strongly it gives light of its own [color], 0 for none.
  final double glow;

  /// How uneven it is, or null for a perfect surface.
  final Grain? grain;

  /// This surface with some values replaced.
  Surface copyWith({
    Color? color,
    double? rough,
    double? metal,
    double? glow,
    Grain? grain,
  }) => Surface(
    color ?? this.color,
    rough: rough ?? this.rough,
    metal: metal ?? this.metal,
    glow: glow ?? this.glow,
    grain: grain ?? this.grain,
  );

  @override
  bool operator ==(Object other) =>
      other is Surface &&
      other.color == color &&
      other.rough == rough &&
      other.metal == metal &&
      other.glow == glow &&
      other.grain == grain;

  @override
  int get hashCode => Object.hash(color, rough, metal, glow, grain);

  @override
  String toString() =>
      "Surface($color, rough: $rough, metal: $metal, glow: $glow, "
      "grain: $grain)";
}

/// A few triangles of one surface that light bounces off, 9 numbers each in the
/// engine's axes. Light also meets the back of one that [isOpen], as a sheet is.
@internal
typedef RoughForm = ({Float32List corners, Surface surface, bool isOpen});

/// The form of a solid, as a value: two shapes that say the same are equal
/// and share one mesh, so a shape may be built anew whenever a signal it
/// reads changes.
///
/// Sizes are pixels of the slide. A shape has its middle where its solid
/// stands, and rises from the page towards the viewer.
@immutable
sealed class Shape {
  const Shape();

  /// A box [width] by [height] on the slide that rises [depth] from it, with
  /// its corners rounded by [corner] and its upper edge by [edge].
  const factory Shape.box(
    double width,
    double height,
    double depth, {
    required Surface surface,
    double corner,
    double edge,
  }) = _BoxShape;

  /// The filled [path] pushed out of the page by [depth], with its upper
  /// edge rounded by [edge]. The point 0, 0 of the path is the middle.
  factory Shape.outline(
    Path path,
    double depth, {
    required Surface surface,
    double edge = 0,
  }) => _OutlineShape(path, depth, edge, surface);

  /// A thin sheet that curls [bend] degrees over its width, its sides
  /// towards the viewer, or away for less than 0.
  const factory Shape.sheet(
    double width,
    double height, {
    required Surface surface,
    double bend,
  }) = _SheetShape;

  /// A round tube through the middle of [points], each x, y and z from where
  /// the solid stands, with [radius] pixels to its side, or at each point the
  /// one of [radii]. [depth] presses it flat, down to a line drawn on the
  /// page at 0.
  const factory Shape.tube(
    List<(double, double, double)> points, {
    required Surface surface,
    double radius,
    List<double>? radii,
    double depth,
  }) = _TubeShape;

  /// A skin over [rows] of points, each x, y and z from where the solid
  /// stands, for any form that has no name of its own. Every row has as many
  /// points. The skin shows its front where the points of a row run to the
  /// right and the rows down.
  ///
  /// With [isAround] every row is a ring, whose outside shows, and with
  /// [hasEnds] the first and the last ring are closed. Without it the skin is
  /// a sheet with two sides.
  ///
  /// The page of the solid lies on it as [print] says; without one it has
  /// the colour of its surface only.
  factory Shape.skin(
    List<List<(double, double, double)>> rows, {
    required Surface surface,
    bool isAround,
    bool hasEnds,
    double crease,
    Print? print,
  }) = _SkinShape.of;

  /// What a lathe makes: [profile] turned around the way out of the page, in
  /// [sides] steps. The profile names a radius and a height for each point,
  /// from the lower end to the upper one.
  factory Shape.turned(
    List<(double radius, double z)> profile, {
    required Surface surface,
    int sides = 48,
    double crease = usualCrease,
  }) => _SkinShape.turned(
    profile,
    surface: surface,
    sides: sides,
    crease: crease,
  );

  /// A flat bar along [points], [width] wide and [thickness] thick, with its
  /// edges rounded by [corner]. Its wide side is turned the way [facing], or
  /// [towards] a point, all along.
  factory Shape.rail(
    List<(double, double, double)> points, {
    required double width,
    required double thickness,
    required Surface surface,
    double corner = 0,
    (double, double, double)? facing,
    (double, double, double)? towards,
  }) => _SkinShape.rail(
    points,
    width: width,
    thickness: thickness,
    corner: corner,
    surface: surface,
    facing: facing,
    towards: towards,
  );

  /// Soft forms grown together under one skin, such as the bones, joints and
  /// creases of a hand: every one of [growths] flows into those before it.
  ///
  /// The skin is worked out once, in steps of [detail] pixels. A step half as
  /// large takes about six times as long, so leave it as coarse as looks good.
  ///
  /// ```dart
  /// Shape.grown(const [
  ///   Growth.bone((0, 0, 0), (0, -60, 10), 14, ending: 11),
  ///   Growth.egg((0, -60, 10), (13, 13, 12)),
  ///   Growth.bone((0, -60, 10), (0, -95, -8), 11, ending: 8),
  /// ], surface: skin),
  /// ```
  ///
  /// The page of the solid lies on it as [print] says, which must be a
  /// [Print.from].
  factory Shape.grown(
    List<Growth> growths, {
    required Surface surface,
    double detail,
    Print? print,
  }) = _GrownShape.of;

  /// A lamp without a form of its own that shines all around and throws
  /// shadows. At a [strength] of 1 it lights white paper 100 pixels away as
  /// bright as the page is; its light has faded [reach] pixels away. The
  /// larger its [radius], the softer its shadows.
  const factory Shape.lamp({
    Color color,
    double strength,
    double radius,
    double reach,
  }) = _LampShape;

  /// A panel [width] by [height] that shines out of the page and throws no
  /// shadows, as light from a slit does. It has no form of its own either. Its
  /// [strength] counts as that of a [Shape.lamp] right in front of it.
  const factory Shape.panel(
    double width,
    double height, {
    Color color,
    double strength,
    double reach,
  }) = _LampShape.panel;

  /// Several shapes as one.
  const factory Shape.group(List<Shape> shapes) = _GroupShape;

  /// The finished model in the asset [asset], a `glb` file, or the part of
  /// it called [part]. One unit of the model is [scale] pixels.
  const factory Shape.model(String asset, {String? part, double scale}) =
      ModelShape;

  /// Two sides of a shape that meet at less than this many degrees are one
  /// smooth side.
  static const usualCrease = 38.0;

  /// This shape moved to [spot] within its solid.
  Shape at(Spot spot) => _PlacedShape(this, spot);

  /// This shape with every colour of it, and what is printed on it, darkened
  /// to [tint] as if behind a coloured glass. White leaves it as it is.
  ///
  /// It keeps its form, so a tint may change with every picture:
  ///
  /// ```dart
  /// (read) => boat.tinted(Color.lerp(dusk, noon, read(day))!),
  /// ```
  Shape tinted(Color tint) => _TintedShape(this, tint);

  /// The pieces it is made of, one per surface.
  @internal
  List<Piece> get pieces;

  /// What it covers of the page, drawn flat: a path for each surface.
  @internal
  List<(Path, Surface)> get footprint;

  /// The forms that light bounces off. What is too thin for it to matter has
  /// none.
  @internal
  List<RoughForm> get rough => [
    for (final (path, surface) in footprint)
      (
        corners: _roughBox(path.getBounds(), rise),
        surface: surface,
        isOpen: false,
      ),
  ];

  /// The lights in it.
  @internal
  List<LampForm> get lamps => const [];

  /// How far it rises from the page, in pixels.
  @internal
  double get rise;

  /// Whether it lies in the page as it is, give or take what no one sees.
  @internal
  bool get isFlat => rise < .5;

  /// The size of its upper side, which its page covers.
  @internal
  Size get face =>
      footprint.isEmpty ? Size.zero : footprint.first.$1.getBounds().size;

  /// Its middle and how far it reaches from there, in the engine's axes.
  @internal
  (Vector3, double) get around {
    final all = footprint.map((it) => it.$1.getBounds());
    if (all.isEmpty) return (Vector3.zero(), 1);
    final box = all.reduce((a, b) => a.expandToInclude(b));
    return (
      enginePoint(box.center.dx, box.center.dy, rise / 2),
      Vector3(box.width, box.height, rise).length / 2 * unitsPerPixel,
    );
  }
}

/// A finished model from an asset.
@internal
class ModelShape extends Shape {
  /// Creates the shape of [part] in [asset].
  const ModelShape(this.asset, {this.part, this.scale = 100});

  /// The key of the asset.
  final String asset;

  /// The name of the part, or null for all of it.
  final String? part;

  /// Pixels per unit of the model.
  final double scale;

  @override
  List<Piece> get pieces => const [];

  @override
  List<(Path, Surface)> get footprint => const [];

  @override
  double get rise => 1;

  @override
  bool operator ==(Object other) =>
      other is ModelShape &&
      other.asset == asset &&
      other.part == part &&
      other.scale == scale;

  @override
  int get hashCode => Object.hash(asset, part, scale);

  @override
  String toString() =>
      part == null ? 'the model "$asset"' : '"$part" of the model "$asset"';
}

/// The triangles of one surface of a shape, in the engine's axes.
@internal
class Piece {
  /// Creates a piece from its corners.
  Piece({
    required this.positions,
    required this.normals,
    required this.onPage,
    required this.indices,
    required this.surface,
    this.top = false,
    this.isOpen = false,
    this.tint = _untinted,
  });

  /// All of [pieces], which have one surface, as one.
  factory Piece.of(List<Piece> pieces) {
    if (pieces.length == 1) return pieces.single;
    Float32List all(Float32List Function(Piece piece) of) {
      final lists = pieces.map(of);
      final joined = Float32List(lists.map((it) => it.length).sum);
      var at = 0;
      for (final list in lists) {
        joined.setAll(at, list);
        at += list.length;
      }
      return joined;
    }

    final first = pieces.first;
    var before = 0;
    final indices = <int>[];
    for (final piece in pieces) {
      indices.addAll(piece.indices.map((index) => index + before));
      before += piece.positions.length ~/ 3;
    }
    return Piece(
      positions: all((it) => it.positions),
      normals: all((it) => it.normals),
      onPage: all((it) => it.onPage),
      indices: indices,
      surface: first.surface,
      top: first.top,
      isOpen: first.isOpen,
      tint: first.tint,
    );
  }

  /// Three numbers per corner.
  final Float32List positions;
  final Float32List normals;

  /// Where on the page of the solid each corner is, two numbers from 0 to 1.
  final Float32List onPage;

  /// Three corners per triangle, counterclockwise from outside.
  final List<int> indices;

  /// What it looks like.
  final Surface surface;

  /// Whether the page of the solid is printed on it.
  final bool top;

  /// Whether it is a thin sheet that also shows its back.
  final bool isOpen;

  static const _untinted = Color(0xffffffff);

  /// What its colours and its page are darkened to.
  final Color tint;

  /// This piece darkened to [tint], with the same corners.
  Piece tinted(Color tint) => Piece(
    positions: positions,
    normals: normals,
    onPage: onPage,
    indices: indices,
    surface: surface,
    top: top,
    isOpen: isOpen,
    tint: this.tint.through(tint),
  );

  /// This piece moved by [transform].
  Piece moved(Matrix4 transform) {
    final turn = Matrix4.copy(transform)..setTranslation(Vector3.zero());
    final upright = Matrix4.inverted(turn)..transpose();
    return Piece(
      positions: _each(positions, transform.transform3),
      normals: _each(
        normals,
        (normal) => upright.transform3(normal)..normalize(),
      ),
      onPage: onPage,
      indices: indices,
      surface: surface,
      top: top,
      isOpen: isOpen,
      tint: tint,
    );
  }

  static Float32List _each(Float32List points, Vector3 Function(Vector3) move) {
    final moved = Float32List(points.length);
    for (var at = 0; at < points.length; at += 3) {
      move(
        Vector3(points[at], points[at + 1], points[at + 2]),
      ).copyIntoArray(moved, at);
    }
    return moved;
  }
}

/// Collects corners in the axes of the slide.
class _CornerList {
  final positions = <double>[];
  final normals = <double>[];
  final onPage = <double>[];
  final indices = <int>[];

  int add(Vector3 at, Vector3 normal, [double u = 0, double v = 0]) {
    final place = enginePoint(at.x, at.y, at.z);
    final way = engineWay(normal.x, normal.y, normal.z);
    positions.addAll([place.x, place.y, place.z]);
    normals.addAll([way.x, way.y, way.z]);
    onPage.addAll([u, v]);
    return positions.length ~/ 3 - 1;
  }

  /// Adds a corner that is in the engine's axes already.
  int addPlaced(Vector3 place, Vector3 normal) {
    final way = engineWay(normal.x, normal.y, normal.z);
    positions.addAll([place.x, place.y, place.z]);
    normals.addAll([way.x, way.y, way.z]);
    onPage.addAll([0, 0]);
    return positions.length ~/ 3 - 1;
  }

  Piece piece(Surface surface, {bool top = false, bool isOpen = false}) =>
      Piece(
        positions: Float32List.fromList(positions),
        normals: Float32List.fromList(normals),
        onPage: Float32List.fromList(onPage),
        indices: indices,
        surface: surface,
        top: top,
        isOpen: isOpen,
      );
}

class _BoxShape extends Shape {
  const _BoxShape(
    this.width,
    this.height,
    this.depth, {
    required this.surface,
    this.corner = 0,
    this.edge = 0,
  });

  final double width;
  final double height;
  final double depth;
  final double corner;
  final double edge;
  final Surface surface;

  /// A round corner goes around the edge with some room to spare: the upper
  /// edge would run into itself in a narrower one.
  double get _bow => corner == 0 ? 0 : max(corner, edge * 1.25);

  Path get _path => Path()
    ..addRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset.zero, width: width, height: height),
        Radius.circular(_bow),
      ),
    );

  @override
  List<Piece> get pieces => _pushedOut(_path, depth, edge, surface);

  @override
  List<(Path, Surface)> get footprint => [(_path, surface)];

  @override
  double get rise => depth;

  @override
  bool operator ==(Object other) =>
      other is _BoxShape &&
      other.width == width &&
      other.height == height &&
      other.depth == depth &&
      other.corner == corner &&
      other.edge == edge &&
      other.surface == surface;

  @override
  int get hashCode => Object.hash(width, height, depth, corner, edge, surface);
}

class _OutlineShape extends Shape {
  const _OutlineShape(this.path, this.depth, this.edge, this.surface);

  /// A [Path] has no equality of its own, so the same path object is the same
  /// shape.
  final Path path;
  final double depth;
  final double edge;
  final Surface surface;

  @override
  List<Piece> get pieces => _pushedOut(path, depth, edge, surface);

  @override
  List<(Path, Surface)> get footprint => [(path, surface)];

  @override
  double get rise => depth;

  @override
  bool operator ==(Object other) =>
      other is _OutlineShape &&
      identical(other.path, path) &&
      other.depth == depth &&
      other.edge == edge &&
      other.surface == surface;

  @override
  int get hashCode => Object.hash(path, depth, edge, surface);
}

/// The steps along the rounded upper edge.
const _edgeSteps = 4;

/// Two sides of a ring that turn less than this stay one smooth side.
const _smoothDegrees = 30.0;

List<Piece> _pushedOut(Path path, double depth, double edge, Surface surface) {
  final bounds = path.getBounds();
  final rings = path.rings;
  final sides = _CornerList();
  final top = _CornerList();
  final lid = <List<Vector3>>[];
  final feet = Map<List<Vector3>, List<Vector3>>.identity();
  for (final ring in rings) {
    final normals = ring.sideNormals;
    final low = <(int, int)>[];
    final steps = [
      (0.0, 0.0, 0.0),
      for (var step = 0; step <= (edge > 0 ? _edgeSteps : 0); step++)
        if (step * 90 / _edgeSteps case final angle)
          (edge * (1 - cosOf(angle)), depth - edge * (1 - sinOf(angle)), angle),
    ];
    final inner = <Vector3>[];
    for (final (index, (inset, z, angle)) in steps.indexed) {
      final row = <(int, int)>[];
      for (var at = 0; at < ring.length; at++) {
        final (before, after) = normals[at];
        final mitre = before + after;
        final shift = mitre.scaled(2 / max(mitre.length2, .5));
        final place = ring[at] - shift.scaled(inset);
        final point = Vector3(place.x, place.y, z);
        int corner(Vector3 side) => sides.add(
          point,
          side.scaled(cosOf(angle)) + Vector3(0, 0, sinOf(angle)),
        );
        final first = corner(before);
        row.add((first, before == after ? first : corner(after)));
        if (index == steps.length - 1) inner.add(point);
      }
      if (index > 0) {
        for (var at = 0; at < ring.length; at++) {
          final next = (at + 1) % ring.length;
          final a = low[at].$2;
          final b = low[next].$1;
          final c = row[at].$2;
          final d = row[next].$1;
          sides.indices.addAll([a, c, b, b, c, d]);
        }
      }
      low
        ..clear()
        ..addAll(row);
    }
    lid.add(inner);
    feet[inner] = ring;
  }
  for (final (outer, holes) in lid.nested) {
    final all = [outer, ...holes];
    final corners = <int>[];
    for (final point in all.expand((ring) => ring)) {
      corners.add(
        top.add(
          point,
          Vector3(0, 0, 1),
          (point.x - bounds.left) / bounds.width,
          (point.y - bounds.top) / bounds.height,
        ),
      );
    }
    var start = 0;
    final triangles = triangulatePolygonWithHoles(
      Float64List.fromList([
        for (final point in all.expand((ring) => ring)) ...[point.x, point.y],
      ]),
      [for (final ring in all.take(all.length - 1)) start += ring.length],
    );
    for (var at = 0; at < triangles.length; at += 3) {
      top.indices.addAll([
        corners[triangles[at]],
        corners[triangles[at + 2]],
        corners[triangles[at + 1]],
      ]);
    }
    // What has no depth is a sheet, which has no side to see from below.
    if (depth == 0) continue;
    final under = [
      for (final ring in all)
        for (final point in feet[ring]!) sides.add(point, Vector3(0, 0, -1)),
    ];
    sides.indices.addAll([for (final at in triangles) under[at]]);
  }
  return [sides.piece(surface), top.piece(surface, top: true)];
}

extension on Path {
  /// Its closed lines as points on them, each running so that the filled side
  /// is on the same hand.
  List<List<Vector3>> get rings {
    final rings = [
      for (final metric in computeMetrics())
        if (metric.corners case final ring when ring.length > 2) ring,
    ];
    return [
      for (final ring in rings)
        if (rings
                .where((it) => !identical(it, ring) && it.surrounds(ring.first))
                .length
                .isOdd ==
            ring.area > 0)
          ring.reversed.toList()
        else
          ring,
    ];
  }
}

extension on PathMetric {
  /// The points where it turns: one at a sharp corner, and one for every few
  /// degrees of a bow.
  List<Vector3> get corners {
    final count = max(3, length.ceil());
    final points = <Vector3>[];
    var before = getTangentForOffset(0)!;
    var way = before.vector;
    for (var step = 1; step <= count; step++) {
      final now = getTangentForOffset(length * step / count)!;
      final along = before.vector;
      final next = now.vector;
      final sharp = along.dx * next.dy - along.dy * next.dx;
      if (sharp.abs() > .4) {
        final gap = now.position - before.position;
        final corner =
            before.position +
            along * ((gap.dx * next.dy - gap.dy * next.dx) / sharp);
        points.add(Vector3(corner.dx, corner.dy, 0));
        way = next;
      } else if (way.dx * next.dx + way.dy * next.dy < cosOf(6)) {
        points.add(Vector3(before.position.dx, before.position.dy, 0));
        way = next;
      }
      before = now;
    }
    final start = getTangentForOffset(0)!;
    final turn =
        before.vector.dx * start.vector.dy - before.vector.dy * start.vector.dx;
    if (turn.abs() > .1) {
      points.add(Vector3(start.position.dx, start.position.dy, 0));
    }
    return points;
  }
}

extension on List<Vector3> {
  /// Twice what it encloses, above 0 when it runs clockwise on the slide.
  double get area {
    var sum = 0.0;
    for (var at = 0; at < length; at++) {
      final a = this[at];
      final b = this[(at + 1) % length];
      sum += a.x * b.y - b.x * a.y;
    }
    return sum;
  }

  bool surrounds(Vector3 point) {
    var inside = false;
    for (var at = 0, last = length - 1; at < length; last = at++) {
      final a = this[at];
      final b = this[last];
      if ((a.y > point.y) == (b.y > point.y)) continue;
      if (point.x < (b.x - a.x) * (point.y - a.y) / (b.y - a.y) + a.x) {
        inside = !inside;
      }
    }
    return inside;
  }

  /// Which way is out at each point, for the side before it and the side
  /// after it: the same where the ring bends smoothly.
  List<(Vector3, Vector3)> get sideNormals {
    Vector3 outOf(int at) {
      final way = this[(at + 1) % length] - this[at];
      return Vector3(way.y, -way.x, 0)..normalize();
    }

    return [
      for (var at = 0; at < length; at++)
        _sidesAt(outOf((at - 1 + length) % length), outOf(at)),
    ];
  }
}

(Vector3, Vector3) _sidesAt(Vector3 before, Vector3 after) {
  if (before.dot(after) <= cosOf(_smoothDegrees)) return (before, after);
  final both = (before + after)..normalize();
  return (both, both);
}

extension on List<List<Vector3>> {
  /// Each outer ring with the holes in it.
  List<(List<Vector3>, List<List<Vector3>>)> get nested => [
    for (final ring in this)
      if (ring.area > 0)
        (
          ring,
          [
            for (final hole in this)
              if (hole.area < 0 && ring.surrounds(hole.first)) hole,
          ],
        ),
  ];
}

class _SheetShape extends Shape {
  const _SheetShape(
    this.width,
    this.height, {
    required this.surface,
    this.bend = 0,
  });

  final double width;
  final double height;
  final double bend;
  final Surface surface;

  static const _across = 48;
  static const _down = 2;

  /// The strips it has for bouncing light.
  static const _strips = 8;

  @override
  List<Piece> get pieces {
    final corners = _CornerList();
    final perPixel = bend / width;
    for (var row = 0; row <= _down; row++) {
      for (var column = 0; column <= _across; column++) {
        final u = column / _across;
        final v = row / _down;
        final x = (u - .5) * width;
        final angle = x * perPixel;
        final round = perPixel.abs() < 1e-6 ? null : 180 / pi / perPixel;
        corners.add(
          Vector3(
            round == null ? x : sinOf(angle) * round,
            (v - .5) * height,
            round == null ? 0 : (1 - cosOf(angle)) * round,
          ),
          Vector3(-sinOf(angle), 0, cosOf(angle)),
          u,
          v,
        );
      }
    }
    for (var row = 0; row < _down; row++) {
      for (var column = 0; column < _across; column++) {
        final a = row * (_across + 1) + column;
        final c = a + _across + 1;
        corners.indices.addAll([a, c, a + 1, a + 1, c, c + 1]);
      }
    }
    return [corners.piece(surface, top: true, isOpen: true)];
  }

  @override
  List<(Path, Surface)> get footprint => [
    (
      Path()..addRect(
        Rect.fromCenter(center: Offset.zero, width: width, height: height),
      ),
      surface,
    ),
  ];

  @override
  List<RoughForm> get rough {
    final [piece] = pieces;
    const step = _across ~/ _strips;
    Vector3 point(int column, int row) => Vector3.array(
      piece.positions,
      (row * _down * (_across + 1) + column * step) * 3,
    );
    return [
      (
        corners: _corners([
          for (var strip = 0; strip < _strips; strip++) ...[
            point(strip, 0),
            point(strip, 1),
            point(strip + 1, 0),
            point(strip + 1, 0),
            point(strip, 1),
            point(strip + 1, 1),
          ],
        ]),
        surface: surface,
        isOpen: true,
      ),
    ];
  }

  @override
  double get rise =>
      bend == 0 ? 0 : (1 - cosOf(bend / 2)) * width * 180 / pi / bend.abs();

  @override
  bool operator ==(Object other) =>
      other is _SheetShape &&
      other.width == width &&
      other.height == height &&
      other.bend == bend &&
      other.surface == surface;

  @override
  int get hashCode => Object.hash(width, height, bend, surface);
}

class _TubeShape extends Shape {
  const _TubeShape(
    this.points, {
    required this.surface,
    this.radius = 4,
    this.radii,
    this.depth = 1,
  });

  final List<(double, double, double)> points;
  final double radius;
  final List<double>? radii;
  final double depth;
  final Surface surface;

  static const _perPart = 10;

  double get _widest => radii?.reduce(max) ?? radius;

  int get _around => _widest > 8 ? 24 : 12;

  /// The radius at the point [index] of [_line].
  double _radiusAt(int index) {
    final radii = this.radii;
    if (radii == null) return radius;
    assert(
      radii.length == points.length,
      "A tube has one radius for each point",
    );
    final at = points.length < 3 ? index.toDouble() : index / _perPart;
    final before = radii[at.floor()];
    return before + (radii[at.ceil()] - before) * (at - at.floor());
  }

  /// The points of the smooth line through [points].
  List<Vector3> get _line {
    final at = [for (final (x, y, z) in points) Vector3(x, y, z)];
    if (at.length < 3) return at;
    Vector3 between(int part, double t) {
      final a = at[max(0, part - 1)];
      final b = at[part];
      final c = at[part + 1];
      final d = at[min(at.length - 1, part + 2)];
      final smooth =
          (b.scaled(2) +
                  (c - a).scaled(t) +
                  (a.scaled(2) - b.scaled(5) + c.scaled(4) - d).scaled(t * t) +
                  (b.scaled(3) - a - c.scaled(3) + d).scaled(t * t * t))
              .scaled(.5);
      return smooth..z = _heightAt(a.z, b.z, c.z, d.z, t);
    }

    return [
      for (var part = 0; part < at.length - 1; part++)
        for (var step = 0; step < _perPart; step++)
          between(part, step / _perPart),
      at.last,
    ];
  }

  /// The height [t] of the way from [b] to [c], on a smooth line from [a] to
  /// [d] that never leaves the heights it goes between: what lies on the page
  /// does not dip into it before it rises.
  static double _heightAt(double a, double b, double c, double d, double t) {
    double slope(double into, double out) =>
        into * out <= 0 ? 0 : 2 * into * out / (into + out);
    final start = slope(b - a, c - b);
    final end = slope(c - b, d - c);
    final left = 1 - t;
    return b * (1 + 2 * t) * left * left +
        start * t * left * left +
        c * t * t * (3 - 2 * t) -
        end * t * t * left;
  }

  @override
  List<Piece> get pieces {
    final corners = _CornerList();
    final line = _line;
    final high = max(depth, Spot.flat);
    final sides = _around;
    final ends = <(int, Vector3)>[];
    Vector3? side;
    for (final (index, point) in line.indexed) {
      final way =
          (line[min(index + 1, line.length - 1)] - line[max(index - 1, 0)])
            ..normalize();
      final before =
          side ?? (way.z.abs() < .9 ? Vector3(0, 0, 1) : Vector3(1, 0, 0));
      final next = (before - way.scaled(before.dot(way)))..normalize();
      final other = way.cross(next);
      final reach = _radiusAt(index);
      side = next;
      Vector3 out(int step) {
        final angle = 360 / sides * step;
        return next.scaled(cosOf(angle)) + other.scaled(sinOf(angle));
      }

      Vector3 edge(int step) {
        final way = out(step);
        return point + Vector3(way.x, way.y, way.z * high).scaled(reach);
      }

      for (var step = 0; step <= sides; step++) {
        final way = out(step);
        corners.add(
          edge(step),
          Vector3(way.x * high, way.y * high, way.z)..normalize(),
        );
      }
      if (index > 0 && index < line.length - 1) continue;
      ends.add((index, index == 0 ? -way : way));
    }
    for (var ring = 0; ring < line.length - 1; ring++) {
      for (var step = 0; step < sides; step++) {
        final a = ring * (sides + 1) + step;
        final c = a + sides + 1;
        corners.indices.addAll([a, c, a + 1, a + 1, c, c + 1]);
      }
    }
    for (final (index, way) in ends) {
      final centre = corners.add(line[index], way);
      for (var step = 0; step <= sides; step++) {
        final at = (index * (sides + 1) + step) * 3;
        corners.addPlaced(
          Vector3(
            corners.positions[at],
            corners.positions[at + 1],
            corners.positions[at + 2],
          ),
          way,
        );
      }
      for (var step = 1; step <= sides; step++) {
        final a = centre + step;
        corners.indices.addAll(
          index == 0 ? [centre, a, a + 1] : [centre, a + 1, a],
        );
      }
    }
    return [corners.piece(surface)];
  }

  @override
  List<(Path, Surface)> get footprint {
    final path = Path();
    final line = _line;
    for (var at = 1; at < line.length; at++) {
      final a = line[at - 1];
      final way = line[at] - a;
      final out = Vector3(way.y, -way.x, 0);
      if (out.length2 == 0) continue;
      final b = line[at];
      final reach = _radiusAt(at);
      final side = out.normalized().scaled(reach);
      path
        ..addPolygon([
          for (final corner in [a + side, b + side, b - side, a - side])
            Offset(corner.x, corner.y),
        ], true)
        ..addOval(Rect.fromCircle(center: Offset(b.x, b.y), radius: reach));
    }
    return [(path, surface)];
  }

  @override
  List<RoughForm> get rough => const [];

  @override
  double get rise => points.map((it) => it.$3).reduce(max) + _widest * depth;

  @override
  bool operator ==(Object other) =>
      other is _TubeShape &&
      listEquals(other.points, points) &&
      other.radius == radius &&
      listEquals(other.radii, radii) &&
      other.depth == depth &&
      other.surface == surface;

  @override
  int get hashCode => Object.hash(
    Object.hashAll(points),
    radius,
    Object.hashAll(radii ?? const []),
    depth,
    surface,
  );
}

class _GroupShape extends Shape {
  const _GroupShape(this.shapes);

  final List<Shape> shapes;

  /// Those that look the same are one piece, so that a shape of a hundred
  /// parts is not drawn in a hundred goes.
  @override
  List<Piece> get pieces => [
    for (final pieces
        in shapes
            .expand((shape) => shape.pieces)
            .groupListsBy((it) => (it.surface, it.isOpen, it.top, it.tint))
            .values)
      Piece.of(pieces),
  ];

  @override
  List<LampForm> get lamps => [for (final shape in shapes) ...shape.lamps];

  @override
  List<(Path, Surface)> get footprint => [
    for (final shape in shapes) ...shape.footprint,
  ];

  @override
  List<RoughForm> get rough => [for (final shape in shapes) ...shape.rough];

  @override
  double get rise => shapes.map((it) => it.rise).fold(0, max);

  @override
  Size get face => shapes.firstOrNull?.face ?? Size.zero;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _GroupShape && listEquals(other.shapes, shapes);

  @override
  int get hashCode => Object.hashAll(shapes);
}

class _TintedShape extends Shape {
  const _TintedShape(this.shape, this.tint);

  final Shape shape;
  final Color tint;

  static final _formed = Expando<List<Piece>>();
  static final _roughed = Expando<List<RoughForm>>();

  @override
  List<Piece> get pieces => [
    for (final piece in _formed[shape] ??= shape.pieces) piece.tinted(tint),
  ];

  @override
  List<(Path, Surface)> get footprint => [
    for (final (path, surface) in shape.footprint) (path, _behind(surface)),
  ];

  @override
  List<RoughForm> get rough => [
    for (final form in _roughed[shape] ??= shape.rough)
      (
        corners: form.corners,
        surface: _behind(form.surface),
        isOpen: form.isOpen,
      ),
  ];

  Surface _behind(Surface surface) =>
      surface.copyWith(color: surface.color.through(tint));

  @override
  List<LampForm> get lamps => shape.lamps;

  @override
  double get rise => shape.rise;

  @override
  Size get face => shape.face;

  @override
  (Vector3, double) get around => shape.around;

  @override
  bool operator ==(Object other) =>
      other is _TintedShape && other.tint == tint && other.shape == shape;

  @override
  int get hashCode => Object.hash(shape, tint);
}

class _PlacedShape extends Shape {
  const _PlacedShape(this.shape, this.spot);

  final Shape shape;
  final Spot spot;

  @override
  List<Piece> get pieces => [
    for (final piece in shape.pieces) piece.moved(spot.toParent),
  ];

  @override
  List<(Path, Surface)> get footprint => [
    for (final (path, surface) in shape.footprint)
      (path.transform(Float64List.fromList(spot.onPage.storage)), surface),
  ];

  @override
  List<RoughForm> get rough => [
    for (final form in shape.rough)
      (
        corners: Piece._each(form.corners, spot.toParent.transform3),
        surface: form.surface,
        isOpen: form.isOpen,
      ),
  ];

  @override
  List<LampForm> get lamps => [
    for (final lamp in shape.lamps) lamp.moved(spot.toParent),
  ];

  @override
  double get rise => spot.z + shape.rise * spot.scale * spot.depth;

  @override
  Size get face => shape.face;

  @override
  bool operator ==(Object other) =>
      other is _PlacedShape && other.shape == shape && other.spot == spot;

  @override
  int get hashCode => Object.hash(shape, spot);
}

/// A colour behind a glass of another one.
@internal
extension TintedColor on Color {
  /// This colour as it looks through a glass of the colour [tint].
  Color through(Color tint) => Color.from(
    alpha: a * tint.a,
    red: r * tint.r,
    green: g * tint.g,
    blue: b * tint.b,
  );
}

/// A colour as the engine counts it.
@internal
extension LinearColor on Color {
  /// Its red, green and blue as amounts of light.
  Vector3 get linear {
    double light(double value) => value <= .04045
        ? value / 12.92
        : pow((value + .055) / 1.055, 2.4).toDouble();
    return Vector3(light(r), light(g), light(b));
  }
}

/// The twelve triangles of the box around [bounds] that rises [height].
Float32List _roughBox(Rect bounds, double height) {
  final low = enginePoint(bounds.left, bounds.top, 0);
  final high = enginePoint(bounds.right, bounds.bottom, height);
  Vector3 corner(int at) => Vector3(
    at & 1 == 0 ? low.x : high.x,
    at & 2 == 0 ? low.y : high.y,
    at & 4 == 0 ? low.z : high.z,
  );
  const sides = [0, 2, 1, 3, 4, 5, 6, 7, 0, 1, 4, 5, 2, 6, 3, 7, 0, 4, 2, 6];
  const last = [1, 3, 5, 7];
  return _corners([
    for (final [a, b, c, d] in [...sides, ...last].slices(4)) ...[
      corner(a),
      corner(b),
      corner(c),
      corner(b),
      corner(d),
      corner(c),
    ],
  ]);
}

Float32List _corners(List<Vector3> points) {
  final all = Float32List(points.length * 3);
  for (final (index, point) in points.indexed) {
    point.copyIntoArray(all, index * 3);
  }
  return all;
}
