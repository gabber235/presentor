import 'package:scene3d/src/node.dart' show Node;
import 'package:scene3d/src/render/render_scene.dart';

/// Orders [a] and [b] by their nodes' place in the scene's pre-order walk,
/// then by creation, the tie-break after every other draw sort key.
int compareTreeOrder(RenderItem a, RenderItem b) {
  final nodeA = a.sourceNode;
  final nodeB = b.sourceNode;
  final byTree = (nodeA is Node ? nodeA.treeIndex : -1).compareTo(
    nodeB is Node ? nodeB.treeIndex : -1,
  );
  return byTree != 0 ? byTree : a.sequence.compareTo(b.sequence);
}

/// The places of the pipelines, materials and geometries that the draws of a
/// scene share, by where the scene's walk first meets each of them.
///
/// Draws are grouped by what they share. Where two groups draw at the same
/// depth, the order of the groups decides which one is seen, so it has to come
/// from the scene: an identity hash is another one in every run. A place stays
/// once it is given, so two groups never change places while the camera moves
/// and parts leave the view.
class SharedPlaces {
  var _places = Expando<int>();
  var _next = 0;
  final _firstUsers = Map<Object, RenderItem>.identity();

  /// Notes that [item] draws with [shared].
  void add(Object shared, RenderItem item) {
    if (_places[shared] != null) return;
    final first = _firstUsers[shared];
    if (first != null && compareTreeOrder(first, item) <= 0) return;
    _firstUsers[shared] = item;
  }

  /// Gives everything new that was added its place, after all others.
  void settle() {
    if (_firstUsers.isEmpty) return;
    final order = _firstUsers.entries.toList()
      ..sort((a, b) => compareTreeOrder(a.value, b.value));
    for (final MapEntry(key: shared) in order) {
      _places[shared] = _next++;
    }
    _firstUsers.clear();
  }

  /// The place of [shared], once [settle] has given it one.
  int operator [](Object shared) => _places[shared]!;

  /// Takes all places back, so the next picture gives them out as the first
  /// one did.
  void clear() {
    _places = Expando<int>();
    _next = 0;
    _firstUsers.clear();
  }
}
