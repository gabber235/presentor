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

  static final _nowhere = Float32List.fromList([
    for (var at = 0; at < 9; at++) 1e6 + (at % 4),
  ]);

  final Scene _scene;

  // The points that measure the light stay where they are. If they stepped
  // aside for a solid, the light would depend on where it had been before.
  final _light = FragmentLight(
    still: _dataOf(LightTree(_nowhere, marks: Float32List(1))),
    materials: Float32List(8),
  )..relocates = false;

  List<(Surface, bool isOpen)> _surfaces = const [];
  Float32List _marks = Float32List(0);
  Float32List _corners = Float32List(0);
  late LightTree _tree;

  static LightTreeData _dataOf(LightTree tree) => (
    nodes: tree.nodes,
    triangles: tree.triangles,
    nodesPerOrder: tree.nodeCount,
    orders: tree.orders,
  );

  List<(Shape, Matrix4)> _last = const [];
  final _rough = Expando<List<RoughForm>>();

  /// Puts the forms of all [solids] where they are now.
  void follow(List<(Shape shape, Matrix4 toSpace)> solids) {
    if (listEquals(solids, _last)) return;
    _last = solids;
    final parts = [
      for (final (shape, toSpace) in solids)
        for (final part in _rough[shape] ??= shape.rough) (part, toSpace),
    ];
    final surfaces = [
      for (final (form, _) in parts) (form.surface, form.isOpen),
    ];
    final count = parts.fold(0, (sum, part) => sum + part.$1.corners.length);
    if (count == 0) return;
    final isSame = count == _corners.length && listEquals(surfaces, _surfaces);
    if (!isSame) {
      _surfaces = surfaces;
      _corners = Float32List(count);
      _marks = Float32List(count ~/ 9);
      var at = 0;
      for (final (index, (form, _)) in parts.indexed) {
        _marks.fillRange(at, at += form.corners.length ~/ 9, index.toDouble());
      }
      _light.materials = Float32List.fromList([
        for (final (surface, isOpen) in surfaces) ...[
          ...surface.color.linear.storage,
          if (isOpen) 1 else 0,
          ...surface.color.linear.scaled(surface.glow).storage,
          0,
        ],
      ]);
    }
    var at = 0;
    for (final ((:corners, surface: _, isOpen: _), toSpace) in parts) {
      for (var from = 0; from < corners.length; from += 3) {
        toSpace
            .transformed3(
              Vector3(corners[from], corners[from + 1], corners[from + 2]),
            )
            .copyIntoArray(_corners, at);
        at += 3;
      }
    }
    final tree = isSame
        ? (_tree..refit(_corners))
        : _tree = LightTree(_corners, marks: _marks);
    _light.move(_dataOf(tree));
  }
}
