import "dart:math" as math;

import "package:collection/collection.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// Where the nodes of a graph stand and which edges run between them: the
/// result of laying out a [GraphWiring] in a size.
@immutable
class GraphLayout {
  /// A layout with every node at its place in [nodePositions] and the
  /// [edges] between them. An edge that [edgeOpacities] does not name is
  /// drawn in full.
  const GraphLayout({
    required this.nodePositions,
    required this.edges,
    this.edgeOpacities = const {},
  });

  /// Computes node positions using the Fruchterman-Reingold force-directed
  /// algorithm, keeping the [nodeRoom] of every node inside [size] and
  /// apart from the room of every other node ([GraphWiring.nodeRoom]).
  factory GraphLayout.compute({
    required int nodeCount,
    required List<(int, int)> edges,
    required Size size,
    int iterations = 50,
    int seed = 42,
    double spacing = 1.0,
    double edgeStrength = 1.0,
    double repulsion = 1.0,
    Rect nodeRoom = Rect.zero,
  }) => GraphLayout(
    nodePositions: _settle(
      nodes: [for (var node = 0; node < nodeCount; node++) node],
      edges: edges,
      size: size,
      iterations: iterations,
      seed: seed,
      spacing: spacing,
      edgeStrength: edgeStrength,
      repulsion: repulsion,
      nodeRoom: nodeRoom,
    ),
    edges: nodeCount == 0 ? const [] : edges,
  );

  /// The layout [t] of the way from [from] to [to], with [t] from 0 to 1.
  ///
  /// A node both layouts place glides in a straight line; a node only one of
  /// them places stands where that one has it. The edges are those of both.
  /// An edge only [from] has fades out over the first half of the way and
  /// an edge only [to] has fades in over the second half, so the picture
  /// never shows both sets of edges in full on nodes that are half way.
  factory GraphLayout.between(GraphLayout from, GraphLayout to, double t) {
    final leaving = from.edges.toSet().difference(to.edges.toSet());
    final joining = to.edges.toSet().difference(from.edges.toSet());
    return GraphLayout(
      nodePositions: {
        for (final MapEntry(key: node, value: position)
            in from.nodePositions.entries)
          node: Offset.lerp(position, to.nodePositions[node] ?? position, t)!,
        for (final MapEntry(key: node, value: position)
            in to.nodePositions.entries)
          if (!from.nodePositions.containsKey(node)) node: position,
      },
      edges: [...from.edges, ...to.edges.where(joining.contains)],
      edgeOpacities: {
        for (final edge in from.edges)
          if (leaving.contains(edge))
            edge: from.opacityOf(edge) * (1 - 2 * t).clamp(0.0, 1.0)
          else
            edge:
                from.opacityOf(edge) +
                (to.opacityOf(edge) - from.opacityOf(edge)) * t,
        for (final edge in joining)
          edge: to.opacityOf(edge) * (2 * t - 1).clamp(0.0, 1.0),
      },
    );
  }

  /// Lets [nodes] settle in [size] under the forces of [edges]: every pair
  /// of nodes pushes apart and every edge pulls its two nodes together.
  /// Then nodes whose [nodeRoom]s still overlap are pushed apart until
  /// every room stands free.
  ///
  /// A node starts at its place in [start], or at a random place drawn from
  /// [seed] without one. Edges to nodes outside [nodes] are ignored.
  static Map<int, Offset> _settle({
    required List<int> nodes,
    required List<(int, int)> edges,
    required Size size,
    required int iterations,
    required int seed,
    required double spacing,
    required double edgeStrength,
    required double repulsion,
    required Rect nodeRoom,
    Map<int, Offset> start = const {},
  }) {
    if (nodes.isEmpty) return const {};

    final canvasArea = size.width * size.height;
    final optimalDistance = math.sqrt(canvasArea / nodes.length) * spacing;

    final random = math.Random(seed);
    final positions = <int, Offset>{};
    final margin = math.min(5.0, math.min(size.width, size.height) * 0.1);
    // Where a node's spot may stand so that its room stays in the size.
    final spots = Rect.fromLTRB(
      margin - nodeRoom.left,
      margin - nodeRoom.top,
      size.width - margin - nodeRoom.right,
      size.height - margin - nodeRoom.bottom,
    );
    assert(
      spots.width >= 0 && spots.height >= 0,
      "A node's room $nodeRoom does not fit in $size",
    );
    Offset inside(Offset spot) => Offset(
      spot.dx.clamp(spots.left, spots.right),
      spot.dy.clamp(spots.top, spots.bottom),
    );

    for (final node in nodes) {
      final drawn = Offset(
        margin + random.nextDouble() * (size.width - 2 * margin),
        margin + random.nextDouble() * (size.height - 2 * margin),
      );
      positions[node] = start[node] ?? drawn;
    }
    final pulling = [
      for (final (from, to) in edges)
        if (positions.containsKey(from) && positions.containsKey(to))
          (from, to),
    ];

    // Fruchterman-Reingold algorithm
    for (var iteration = 0; iteration < iterations; iteration++) {
      final forces = <int, Offset>{};

      for (final node in nodes) {
        forces[node] = Offset.zero;
      }

      for (var i = 0; i < nodes.length; i++) {
        for (var j = i + 1; j < nodes.length; j++) {
          final first = nodes[i];
          final second = nodes[j];
          var delta = positions[first]! - positions[second]!;
          // Two nodes on the same spot, pushed into the same corner for
          // example, have no direction to part in and would stay on top of
          // each other, so they get one that depends only on the pair.
          if (delta == Offset.zero) {
            delta = Offset.fromDirection((i + j) * 2.4, 0.01);
          }
          final distance = delta.distance;

          final repulsiveForce =
              (optimalDistance * optimalDistance) / distance * repulsion;
          final force = delta / distance * repulsiveForce;

          forces[first] = forces[first]! + force;
          forces[second] = forces[second]! - force;
        }
      }

      for (final (from, to) in pulling) {
        final posFrom = positions[from]!;
        final posTo = positions[to]!;
        final delta = posTo - posFrom;
        final distance = delta.distance;

        if (distance > 0) {
          final attractiveForce =
              (distance * distance) / optimalDistance * edgeStrength;
          final force = delta / distance * attractiveForce;

          forces[from] = forces[from]! + force;
          forces[to] = forces[to]! - force;
        }
      }

      final temperature =
          optimalDistance * (iterations - iteration) / iterations;

      for (final node in nodes) {
        final force = forces[node]!;
        final forceMagnitude = force.distance;

        if (forceMagnitude > 0) {
          final limitedForce =
              force / forceMagnitude * math.min(forceMagnitude, temperature);
          positions[node] = inside(positions[node]! + limitedForce);
        }
      }
    }

    _separate(positions, nodes, nodeRoom, inside);
    return positions;
  }

  /// How often [_separate] goes over every pair of nodes at most.
  static const _separationRounds = 200;

  /// Pushes apart every two of [nodes] whose [room]s overlap at their
  /// [positions], each half the way along the axis on which they overlap
  /// least, until no rooms overlap. [inside] keeps a spot in the size, so a
  /// node against the edge leaves the rest of the way to the other one in
  /// the next round. Rooms without area never overlap.
  static void _separate(
    Map<int, Offset> positions,
    List<int> nodes,
    Rect room,
    Offset Function(Offset spot) inside,
  ) {
    for (var round = 0; round < _separationRounds; round++) {
      var overlapped = false;
      for (var i = 0; i < nodes.length; i++) {
        for (var j = i + 1; j < nodes.length; j++) {
          final first = nodes[i];
          final second = nodes[j];
          final a = room.shift(positions[first]!);
          final b = room.shift(positions[second]!);
          final across = math.min(a.right - b.left, b.right - a.left);
          final down = math.min(a.bottom - b.top, b.bottom - a.top);
          if (across <= 0 || down <= 0) continue;
          overlapped = true;
          // Two nodes level on that axis part in a direction of their own
          // pair.
          double side(double delta) =>
              delta != 0 ? delta.sign : ((i + j).isEven ? 1 : -1);
          final apart = a.center - b.center;
          final push = across < down
              ? Offset(across * side(apart.dx), 0)
              : Offset(0, down * side(apart.dy));
          positions[first] = inside(positions[first]! + push / 2);
          positions[second] = inside(positions[second]! - push / 2);
        }
      }
      if (!overlapped) return;
    }
  }

  /// The place of every node that is laid out, by node index.
  final Map<int, Offset> nodePositions;

  /// The edges, as pairs of node indices.
  final List<(int, int)> edges;

  /// How much there is of the edges that are fading, from 0 to 1.
  final Map<(int, int), double> edgeOpacities;

  /// How many nodes are laid out.
  int get nodeCount => nodePositions.length;

  /// How much there is of [edge], from 0 to 1: less than 1 only while the
  /// graph moves between two wirings of which one does not have the edge.
  double opacityOf((int, int) edge) => edgeOpacities[edge] ?? 1.0;

  /// This layout moved by [offset].
  GraphLayout shifted(Offset offset) => GraphLayout(
    nodePositions: {
      for (final MapEntry(key: node, value: position) in nodePositions.entries)
        node: position + offset,
    },
    edges: edges,
    edgeOpacities: edgeOpacities,
  );
}

/// Which nodes of a graph are laid out and which edges run between them.
///
/// A wiring is a value: two wirings with the same nodes, edges and forces
/// are equal and give the same [GraphLayout] in the same size. The wiring of
/// a [GraphProperties] is a signal, so a script changes how a graph is wired
/// like any other state, with [GraphRewireExtension.rewire].
@immutable
sealed class GraphWiring {
  /// A wiring that lets [nodes] settle under the forces of [edges], both
  /// given as node indices of the graph.
  ///
  /// With [from] the nodes start where that wiring has them instead of at
  /// random places, so nodes that stand together there stay neighbours
  /// here and the way between the two wirings has few crossings. Nodes that
  /// [from] does not lay out start at random places drawn from [seed].
  ///
  /// [nodeRoom] is the room a node takes around its spot
  /// ([ForceWiring.nodeRoom]); the layout keeps it inside the size and
  /// apart from the room of every other node.
  const factory GraphWiring({
    required List<int> nodes,
    required List<(int, int)> edges,
    int iterations,
    int seed,
    double spacing,
    double edgeStrength,
    double repulsion,
    Rect nodeRoom,
    GraphWiring? from,
  }) = ForceWiring;

  const GraphWiring._();

  /// Where this wiring puts its nodes in [size], and its edges.
  GraphLayout layoutIn(Size size);

  /// The edges this wiring draws and how much there is of each, which do
  /// not depend on a size. It places no nodes: scripts read the edges from
  /// it, and the world places the nodes at layout ([GraphNodePlace]).
  GraphLayout get edgeLayout;
}

/// A [GraphWiring] laid out by the Fruchterman-Reingold force directed
/// algorithm.
class ForceWiring extends GraphWiring {
  /// Creates a force layout of [nodes] joined by [edges].
  const ForceWiring({
    required this.nodes,
    required this.edges,
    this.iterations = 50,
    this.seed = 42,
    this.spacing = 1.0,
    this.edgeStrength = 1.0,
    this.repulsion = 1.0,
    this.nodeRoom = Rect.zero,
    this.from,
  }) : super._();

  /// The nodes that are laid out. A node that is left out stands in the
  /// middle of the board.
  final List<int> nodes;

  /// The edges, as pairs of node indices.
  final List<(int, int)> edges;

  /// How many rounds the force layout runs; more rounds settle the graph further.
  final int iterations;

  /// The seed of the random start positions, so the same graph lays out the same way every time.
  final int seed;

  /// How far apart the nodes want to be, as a factor of the default.
  final double spacing;

  /// How strongly edges pull the nodes they join together.
  final double edgeStrength;

  /// How strongly nodes push each other apart.
  final double repulsion;

  /// The room a node takes around its spot, the point the layout places.
  ///
  /// The world puts a node's top left corner on its spot
  /// ([GraphNodePlace]), so a node of 66 by 66 with a label of 40 high
  /// above it takes `Rect.fromLTWH(0, -40, 66, 106)`. The layout keeps the
  /// room of every node inside the size it lays out in and apart from the
  /// room of every other node, so no node covers another or what is
  /// anchored to it. The default room has no area: a node is its spot, and
  /// nodes are only kept apart by their forces.
  final Rect nodeRoom;

  /// The wiring whose layout the nodes start from, or `null` to start from
  /// random places.
  final GraphWiring? from;

  static const _ints = ListEquality<int>();
  static const _pairs = ListEquality<(int, int)>();

  @override
  GraphLayout get edgeLayout =>
      GraphLayout(nodePositions: const {}, edges: nodes.isEmpty ? [] : edges);

  /// The layouts worked out last, so that a graph on its way between two
  /// wirings does not settle both again for every frame.
  static final _layouts = <(ForceWiring, Size), GraphLayout>{};
  static const _rememberedLayouts = 32;

  @override
  GraphLayout layoutIn(Size size) {
    final known = _layouts[(this, size)];
    if (known != null) return known;

    final layout = GraphLayout(
      nodePositions: GraphLayout._settle(
        nodes: nodes,
        edges: edges,
        size: size,
        iterations: iterations,
        seed: seed,
        spacing: spacing,
        edgeStrength: edgeStrength,
        repulsion: repulsion,
        nodeRoom: nodeRoom,
        start: from?.layoutIn(size).nodePositions ?? const {},
      ),
      edges: nodes.isEmpty ? const [] : edges,
    );
    if (_layouts.length >= _rememberedLayouts) {
      _layouts.remove(_layouts.keys.first);
    }
    return _layouts[(this, size)] = layout;
  }

  @override
  bool operator ==(Object other) =>
      other is ForceWiring &&
      _ints.equals(nodes, other.nodes) &&
      _pairs.equals(edges, other.edges) &&
      iterations == other.iterations &&
      seed == other.seed &&
      spacing == other.spacing &&
      edgeStrength == other.edgeStrength &&
      repulsion == other.repulsion &&
      nodeRoom == other.nodeRoom &&
      from == other.from;

  @override
  int get hashCode => Object.hash(
    _ints.hash(nodes),
    _pairs.hash(edges),
    iterations,
    seed,
    spacing,
    edgeStrength,
    repulsion,
    nodeRoom,
    from,
  );
}

/// A graph [t] of the way from the wiring [first] to the wiring [second]:
/// what the wiring signal holds while a graph is being rewired. Its layout
/// is [GraphLayout.between] the layouts of the two.
class WiringTransition extends GraphWiring {
  /// Creates the wiring [t] of the way from [first] to [second].
  const WiringTransition({
    required this.first,
    required this.second,
    required this.t,
  }) : super._();

  /// The wiring the move starts from.
  final GraphWiring first;

  /// The wiring the move ends at.
  final GraphWiring second;

  /// How far the move has come, from 0 to 1.
  final double t;

  @override
  GraphLayout layoutIn(Size size) =>
      GraphLayout.between(first.layoutIn(size), second.layoutIn(size), t);

  @override
  GraphLayout get edgeLayout =>
      GraphLayout.between(first.edgeLayout, second.edgeLayout, t);

  @override
  bool operator ==(Object other) =>
      other is WiringTransition &&
      first == other.first &&
      second == other.second &&
      t == other.t;

  @override
  int get hashCode => Object.hash(first, second, t);
}

/// Moves a wiring signal from one wiring to another through
/// [WiringTransition]s, and ends on exactly the end wiring.
class GraphWiringTween extends Tween<GraphWiring> {
  /// Creates a tween from [begin] to [end].
  GraphWiringTween({required GraphWiring begin, required GraphWiring end})
    : super(begin: begin, end: end);

  @override
  GraphWiring lerp(double t) =>
      WiringTransition(first: begin!, second: end!, t: t);
}
