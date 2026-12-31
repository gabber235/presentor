import "dart:math";

import "package:flutter/foundation.dart";
import "package:flutter_scene/scene.dart" hide Surface;
import "package:presentor_3d/src/render/light_tree.dart";
import "package:presentor_3d/src/shape.dart";
import "package:vector_math/vector_math.dart";

/// The rough forms that light bounces off, for the rays that find out where
/// it goes: a few triangles for every solid, moved along with it.
class Bounce {
  /// Creates the forms for the rays of [_scene].
  Bounce(this._scene) {
    _scene.fragmentLight = _light;
  }

  static final _nothing = LightTree(
    Float32List.fromList([for (var at = 0; at < 9; at++) 1e6 + (at % 4)]),
    marks: Float32List(1),
  );

  final Scene _scene;

  // The points that measure the light stay where they are. If they stepped
  // aside for a solid, the light would depend on where it had been before.
  final _light = FragmentLight(
    still: _dataOf(_nothing),
    materials: Float32List(8),
  )..relocates = false;

  List<(Surface, _Sides)> _surfaces = const [];
  List<_Form> _forms = const [];

  /// How all stands, while the light knows some of it only nearly.
  List<_Form>? _waiting;
  LightTree _still = _nothing;
  Float32List _stillCorners = Float32List(0);

  /// The forms that have moved since these came, with their place in
  /// [_movingCorners]. Few do, so only few are gone through for a picture.
  final _moving = <int, int>{};
  LightTree _movingTree = _nothing;
  Float32List _movingCorners = Float32List(0);

  static LightTreeData _dataOf(LightTree tree) => (
    nodes: tree.nodes,
    triangles: tree.triangles,
    nodesPerOrder: tree.nodeCount,
    orders: tree.orders,
  );

  List<(Shape, Matrix4)> _last = const [];
  final _rough = Expando<_Rough>();

  /// Puts the forms of all [solids] where they are now. What throws no light
  /// back may move, and what stands still may change its colours, without the
  /// others being gone through again. With a [room] what is further outside it
  /// than it is across stays out, as no light gets from there to here. While it
  /// [waits] no rays are shot for this picture. Where it [isExact] they meet
  /// everything right where it is, however little it moves.
  void follow(
    List<(Shape shape, Matrix4 toSpace)> solids, {
    (Vector3 from, Vector3 to)? room,
    bool waits = false,
    bool isExact = false,
  }) {
    _light.waits = waits;
    if (listEquals(solids, _last)) return _settle();
    _last = solids;
    final parts = [
      for (final (shape, toSpace) in solids)
        if (_rough[shape] ??= _Rough(shape) case final rough
            when room == null || rough.isNear(room, toSpace))
          for (final form in rough.forms) (form, toSpace),
    ];
    if (parts.isEmpty) return _clear();
    _color([
      for (final (form, toSpace) in parts)
        (
          form.surface,
          form.isOpen
              ? _Sides.both
              : room != null && form.isLooseIn(room, toSpace)
              ? _Sides.loose
              : _Sides.outside,
        ),
    ]);
    _stand([
      for (final (form, toSpace) in parts) (form.corners, toSpace),
    ], tolerance: isExact ? 0 : _slight);
  }

  /// Lets go of every form, so that one that has left keeps no light away.
  void _clear() {
    _waiting = null;
    if (_forms.isEmpty) return;
    _surfaces = const [];
    _forms = const [];
    _moving.clear();
    _stillCorners = Float32List(0);
    _still = _nothing;
    _light
      ..still = _dataOf(_nothing)
      ..move(_dataOf(_nothing));
  }

  void _color(List<(Surface, _Sides)> surfaces) {
    if (listEquals(surfaces, _surfaces)) return;
    _surfaces = surfaces;
    _light.materials = Float32List.fromList([
      for (final (surface, sides) in surfaces) ...[
        ...surface.color.linear.storage,
        sides.mark,
        ...surface.color.linear.scaled(surface.glow).storage,
        0,
      ],
    ]);
  }

  /// Hands over exactly how all stands, now that nothing moves.
  void _settle() {
    final waiting = _waiting;
    if (waiting == null) return;
    _stand(waiting, tolerance: 0);
  }

  /// How far something may move, in units of the engine, before the light
  /// follows. It could not be seen in light that has bounced, but going after
  /// it would have all rays shot again in every picture.
  static const _slight = .03;

  void _stand(List<_Form> forms, {required double tolerance}) {
    final before = _forms;
    _waiting = null;
    if (forms.length != before.length ||
        forms.indexed.any((it) => it.$2.$1.length != before[it.$1].$1.length)) {
      _forms = forms;
      return _standAnew();
    }
    final moved = <int>[];
    for (final (index, form) in forms.indexed) {
      if (form == before[index]) continue;
      if (form.isWithin(tolerance, before[index])) {
        _waiting = forms;
        continue;
      }
      moved.add(index);
    }
    if (moved.isEmpty) return;
    _forms = [...before];
    for (final index in moved) {
      _forms[index] = forms[index];
    }
    if (!moved.every(_moving.containsKey)) return _loosen(moved);
    for (final index in moved) {
      forms[index].copyInto(_movingCorners, _moving[index]!);
    }
    _light.move(_dataOf(_movingTree..refit(_movingCorners)));
  }

  /// Takes every form for one that stands still.
  void _standAnew() {
    _moving.clear();
    _stillCorners = _cornersOf(Iterable.generate(_forms.length));
    _still = LightTree(
      _stillCorners,
      marks: _marksOf(Iterable.generate(_forms.length)),
    );
    _light
      ..still = _dataOf(_still)
      ..move(_dataOf(_nothing));
  }

  /// Takes the forms at [moved] from what stands still. Their triangles stay
  /// there as points, so that the tree of all others keeps its shape.
  void _loosen(List<int> moved) {
    var at = 0;
    for (final (index, (corners, _)) in _forms.indexed) {
      if (moved.contains(index) && !_moving.containsKey(index)) {
        for (var i = 3; i < corners.length; i++) {
          _stillCorners[at + i] = _stillCorners[at + i % 3];
        }
        _moving[index] = 0;
      }
      at += corners.length;
    }
    at = 0;
    for (final index in _moving.keys) {
      _moving[index] = at;
      at += _forms[index].$1.length;
    }
    _movingCorners = _cornersOf(_moving.keys);
    _movingTree = LightTree(_movingCorners, marks: _marksOf(_moving.keys));
    _light
      ..still = _dataOf(_still..refit(_stillCorners))
      ..move(_dataOf(_movingTree));
  }

  Float32List _cornersOf(Iterable<int> indices) {
    final all = Float32List(
      indices.fold(0, (sum, index) => sum + _forms[index].$1.length),
    );
    var at = 0;
    for (final index in indices) {
      _forms[index].copyInto(all, at);
      at += _forms[index].$1.length;
    }
    return all;
  }

  /// Which form each triangle is of.
  Float32List _marksOf(Iterable<int> indices) => Float32List.fromList([
    for (final index in indices)
      for (var at = 0; at < _forms[index].$1.length; at += 9) index.toDouble(),
  ]);
}

/// From where the rays meet a form, with its [mark] in the materials.
enum _Sides {
  outside(0),
  both(1),

  /// From outside too, but a point inside it measures the light around it.
  loose(-1);

  const _Sides(this.mark);

  final double mark;
}

/// What light bounces off of one shape, and the ball around it.
class _Rough {
  _Rough(Shape shape)
    : forms = [
        // Light goes through what can be looked through.
        for (final form in shape.rough)
          if (form.surface.color.a >= .5) form,
      ];

  final List<RoughForm> forms;

  late final (Vector3, double) _ball = () {
    final box = Aabb3.copy(forms.first.box);
    for (final form in forms) {
      box.hull(form.box);
    }
    return (box.center, (box.max - box.min).length / 2);
  }();

  /// Whether it is no further outside [room] than that is across.
  bool isNear((Vector3 from, Vector3 to) room, Matrix4 toSpace) {
    if (forms.isEmpty) return false;
    final (from, to) = room;
    final (middle, reach) = _ball;
    final at = toSpace.transformed3(middle);
    final nearest = at.clone()..clamp(from, to);
    return at.distanceTo(nearest) - reach * toSpace.getMaxScaleOnAxis() <
        from.distanceTo(to);
  }
}

extension on RoughForm {
  static final _boxes = Expando<Aabb3>();

  /// The box around it. Another tint gives other forms with the same corners.
  Aabb3 get box => _boxes[corners] ??= () {
    final box = Aabb3.minMax(
      Vector3.all(double.infinity),
      Vector3.all(double.negativeInfinity),
    );
    for (var at = 0; at < corners.length; at += 3) {
      box.hullPoint(Vector3.array(corners, at));
    }
    return box;
  }();

  /// Whether it is too small to part [room], as a wall does: less than half as
  /// long as the room is on its shortest side.
  bool isLooseIn((Vector3 from, Vector3 to) room, Matrix4 toSpace) {
    final (from, to) = room;
    final across = to - from;
    final shortest = min(across.x, min(across.y, across.z));
    final long = box.max - box.min;
    return max(long.x, max(long.y, long.z)) * toSpace.getMaxScaleOnAxis() <
        shortest / 2;
  }
}

typedef _Form = (Float32List corners, Matrix4 toSpace);

extension on _Form {
  /// Whether none of its corners is further than [distance] from where it is
  /// in [other], which has as many.
  bool isWithin(double distance, _Form other) {
    final (corners, toSpace) = this;
    final (otherCorners, otherToSpace) = other;
    final a = toSpace.storage;
    final b = otherToSpace.storage;
    for (var at = 0; at < corners.length; at += 3) {
      var apart = 0.0;
      for (var k = 0; k < 3; k++) {
        final here =
            a[k] * corners[at] +
            a[4 + k] * corners[at + 1] +
            a[8 + k] * corners[at + 2] +
            a[12 + k];
        final there =
            b[k] * otherCorners[at] +
            b[4 + k] * otherCorners[at + 1] +
            b[8 + k] * otherCorners[at + 2] +
            b[12 + k];
        apart += (here - there) * (here - there);
      }
      if (apart > distance * distance) return false;
    }
    return true;
  }

  /// Puts its corners where they are now in [all], from [at] on.
  void copyInto(Float32List all, int at) {
    final (corners, toSpace) = this;
    final m = toSpace.storage;
    for (var from = 0; from < corners.length; from += 3) {
      final x = corners[from];
      final y = corners[from + 1];
      final z = corners[from + 2];
      all[at + from] = m[0] * x + m[4] * y + m[8] * z + m[12];
      all[at + from + 1] = m[1] * x + m[5] * y + m[9] * z + m[13];
      all[at + from + 2] = m[2] * x + m[6] * y + m[10] * z + m[14];
    }
  }
}
