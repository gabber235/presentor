import "dart:math";
import "dart:typed_data";

/// Boxes in boxes over triangles, laid out for a shader that walks them
/// without a stack: a ray that misses a box jumps to the first one behind it.
///
/// Nodes are 8 floats, `low.xyz, jump, high.xyz, leaf`, where leaf is
/// `first * 8 + count` or -1 for an inner box. With [orders] of 8 there is a
/// copy of the nodes for each group of ray directions, so that every ray meets
/// the nearest boxes first.
class LightTree {
  /// Creates the tree over [corners], 9 numbers per triangle.
  LightTree(Float32List corners, {this.orders = 8, this.leaf = 4, this.marks})
    : count = corners.length ~/ 9,
      _corners = corners {
    _order = Int32List.fromList(List.generate(count, (i) => i));
    _boxes = Float32List(count * 2 * 6);
    _first = Int32List(count * 2);
    _size = Int32List(count * 2);
    _left = Int32List(count * 2);
    _right = Int32List(count * 2);
    _buildBoxes();
    _split(0, count);
    nodes = Float32List(_nodes * 8 * orders);
    _links = Int32List(_nodes * orders);
    for (var way = 0; way < orders; way++) {
      _lay(0, way);
      _next = 0;
    }
    refit(corners);
  }

  /// How many triangles there are.
  final int count;

  /// How many orders of the nodes there are, 1 or 8.
  final int orders;

  /// The most triangles in one leaf.
  final int leaf;

  /// A number for each triangle, kept beside its first corner.
  final Float32List? marks;

  final Float32List _corners;
  late final Int32List _order;
  late final Int32List _first;
  late final Int32List _size;
  late final Int32List _left;
  late final Int32List _right;
  late final Int32List _links;
  late final Float32List _boxes;
  late final Float32List _own = Float32List(count * 6);
  int _nodes = 0;
  int _next = 0;

  /// Nodes in one order.
  int get nodeCount => _nodes;

  /// The nodes of every order, one order after another.
  late final Float32List nodes;

  /// Triangles in leaf order: a corner and the triangle's mark, then its two
  /// edges, each padded to 4 floats.
  late final Float32List triangles = Float32List(count * 12);

  void _buildBoxes() {
    for (var t = 0; t < count; t++) {
      for (var axis = 0; axis < 3; axis++) {
        final a = _corners[t * 9 + axis];
        final b = _corners[t * 9 + 3 + axis];
        final c = _corners[t * 9 + 6 + axis];
        _own[t * 6 + axis] = min(a, min(b, c));
        _own[t * 6 + 3 + axis] = max(a, max(b, c));
      }
    }
  }

  double _middle(int t, int axis) =>
      _own[t * 6 + axis] + _own[t * 6 + 3 + axis];

  static const _bins = 16;

  int _split(int from, int to) {
    final node = _nodes++;
    _first[node] = from;
    _size[node] = to - from;
    if (to - from <= 1) return node;
    var best = double.infinity;
    var bestAxis = -1;
    var bestAt = 0.0;
    for (var axis = 0; axis < 3; axis++) {
      var low = double.infinity;
      var high = double.negativeInfinity;
      for (var i = from; i < to; i++) {
        final m = _middle(_order[i], axis);
        low = min(low, m);
        high = max(high, m);
      }
      if (high - low < 1e-9) continue;
      final boxes = Float64List(_bins * 6);
      final counts = Int32List(_bins);
      for (var b = 0; b < _bins; b++) {
        boxes
          ..fillRange(b * 6, b * 6 + 3, double.infinity)
          ..fillRange(b * 6 + 3, b * 6 + 6, double.negativeInfinity);
      }
      for (var i = from; i < to; i++) {
        final t = _order[i];
        final b = min(
          _bins - 1,
          ((_middle(t, axis) - low) / (high - low) * _bins).toInt(),
        );
        counts[b]++;
        for (var k = 0; k < 3; k++) {
          boxes[b * 6 + k] = min(boxes[b * 6 + k], _own[t * 6 + k]);
          boxes[b * 6 + 3 + k] = max(boxes[b * 6 + 3 + k], _own[t * 6 + 3 + k]);
        }
      }
      final cost = Float64List(_bins);
      for (final back in const [false, true]) {
        final box = Float64List.fromList([
          double.infinity, double.infinity, double.infinity, //
          double.negativeInfinity,
          double.negativeInfinity,
          double.negativeInfinity,
        ]);
        var many = 0;
        for (var i = 0; i < _bins - 1; i++) {
          final b = back ? _bins - 1 - i : i;
          many += counts[b];
          for (var k = 0; k < 3; k++) {
            box[k] = min(box[k], boxes[b * 6 + k]);
            box[k + 3] = max(box[k + 3], boxes[b * 6 + 3 + k]);
          }
          cost[back ? b : b + 1] += many == 0 ? 0 : many * _area(box);
        }
      }
      for (var b = 1; b < _bins; b++) {
        if (cost[b] < best && cost[b] > 0) {
          best = cost[b];
          bestAxis = axis;
          bestAt = low + (high - low) * b / _bins;
        }
      }
    }
    final whole = Float64List.fromList([
      double.infinity, double.infinity, double.infinity, //
      double.negativeInfinity, double.negativeInfinity, double.negativeInfinity,
    ]);
    for (var i = from; i < to; i++) {
      for (var k = 0; k < 3; k++) {
        whole[k] = min(whole[k], _own[_order[i] * 6 + k]);
        whole[k + 3] = max(whole[k + 3], _own[_order[i] * 6 + 3 + k]);
      }
    }
    final area = _area(whole);
    if (to - from <= leaf &&
        (bestAxis < 0 || best / max(area, 1e-12) + 1.5 >= to - from)) {
      return node;
    }
    var left = from;
    if (bestAxis >= 0) {
      var right = to - 1;
      while (left <= right) {
        if (_middle(_order[left], bestAxis) < bestAt) {
          left++;
          continue;
        }
        final other = _order[right];
        _order[right--] = _order[left];
        _order[left] = other;
      }
    }
    if (left == from || left == to) left = (from + to) ~/ 2;
    _size[node] = 0;
    _left[node] = _split(from, left);
    _right[node] = _split(left, to);
    return node;
  }

  static double _area(Float64List box) {
    final x = box[3] - box[0];
    final y = box[4] - box[1];
    final z = box[5] - box[2];
    return x * y + y * z + z * x;
  }

  /// Gives every node its place in one order, nearest child first.
  void _lay(int node, int way) {
    final at = _next++;
    _links[way * _nodes + at] = node;
    if (_size[node] == 0) {
      final a = _left[node];
      final b = _right[node];
      final swap = orders > 1 && _along(b, way) < _along(a, way);
      _lay(swap ? b : a, way);
      _lay(swap ? a : b, way);
    }
    final own = (way * _nodes + at) * 8;
    nodes[own + 3] = _next >= _nodes ? -1 : _next.toDouble();
    nodes[own + 7] = _size[node] == 0
        ? -1
        : (_first[node] * 8 + _size[node]).toDouble();
  }

  /// How far the middle of a node's triangles lies along a group of directions.
  double _along(int node, int way) {
    var sum = 0.0;
    var many = 0;
    void add(int n) {
      if (_size[n] == 0) {
        add(_left[n]);
        add(_right[n]);
        return;
      }
      for (var i = _first[n]; i < _first[n] + _size[n]; i++) {
        for (var k = 0; k < 3; k++) {
          sum += _middle(_order[i], k) * (way >> k & 1 == 1 ? -1 : 1);
        }
        many++;
      }
    }

    add(node);
    return sum / many;
  }

  /// Follows triangles that moved. The tree keeps its shape.
  void refit(Float32List corners) {
    for (var i = 0; i < count; i++) {
      final t = _order[i] * 9;
      final at = i * 12;
      for (var k = 0; k < 3; k++) {
        triangles[at + k] = corners[t + k];
        triangles[at + 4 + k] = corners[t + 3 + k] - corners[t + k];
        triangles[at + 8 + k] = corners[t + 6 + k] - corners[t + k];
      }
      triangles[at + 3] = marks?[_order[i]] ?? 0;
    }
    for (var node = _nodes - 1; node >= 0; node--) {
      final box = node * 6;
      if (_size[node] == 0) {
        final a = _left[node] * 6;
        final b = _right[node] * 6;
        for (var k = 0; k < 3; k++) {
          _boxes[box + k] = min(_boxes[a + k], _boxes[b + k]);
          _boxes[box + 3 + k] = max(_boxes[a + 3 + k], _boxes[b + 3 + k]);
        }
        continue;
      }
      final from = _first[node];
      for (var k = 0; k < 3; k++) {
        var low = double.infinity;
        var high = double.negativeInfinity;
        for (var i = from; i < from + _size[node]; i++) {
          final corner = _order[i] * 9 + k;
          for (var at = corner; at < corner + 9; at += 3) {
            final v = corners[at];
            if (v < low) low = v;
            if (v > high) high = v;
          }
        }
        _boxes[box + k] = low;
        _boxes[box + 3 + k] = high;
      }
    }
    for (var at = 0; at < _links.length; at++) {
      final box = _links[at] * 6;
      final own = at * 8;
      for (var k = 0; k < 3; k++) {
        nodes[own + k] = _boxes[box + k];
        nodes[own + 4 + k] = _boxes[box + 3 + k];
      }
    }
  }
}
