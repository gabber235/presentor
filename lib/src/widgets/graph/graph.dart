import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// Builds the view of node [index] of a graph.
typedef GraphNodeBuilder = Widget Function(BuildContext context, int index);

/// A force directed graph whose nodes are actors that stand in a [board],
/// another actor, and whose edges the board draws between them.
///
/// Example:
///
/// ```dart
/// final board = BoxActor("board", boardSlot, (context) => graph.edgeView());
/// final graph = GraphProperties(
///   board: board,
///   nodeCount: 5,
///   edges: [(0, 1), (1, 2), (2, 3), (3, 4), (0, 4)],
///   node: (context, index) => NodeWidget(index),
///   debugLabel: "my graph",
/// );
/// final message = BoxActor(
///   "message",
///   Place.beside(graph.nodes[0]),
///   (context) => const Icon(Icons.mail),
///   parent: board,
///   order: 1,
/// );
///
/// // In the animation:
/// yield* ref(board.fadeIn(duration: Duration.zero));
/// yield* ref(graph.visibility({...graph.nodes, message}));
/// yield* ref(message.to(Place.beside(graph.nodes[3]), 600.ms));
/// ```
///
/// How the graph is wired is state, the [wiring] signal. A script gives the
/// same nodes other edges and another layout with
/// [GraphRewireExtension.rewire]:
///
/// ```dart
/// final ring = GraphWiring(
///   nodes: [0, 1, 2, 3, 4],
///   edges: [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)],
/// );
///
/// // The nodes glide to where the ring has them, the edge (0, 4) fades out.
/// yield* ref(graph.rewire(ring, 1.seconds));
/// yield* ref(graph.edgesVisibility());
/// ```
class GraphProperties {
  /// Lays out [nodeCount] nodes connected by [edges], given as pairs of node
  /// indices, with a force directed layout that fits the box of [board] and
  /// keeps the [nodeRoom] of every node free ([ForceWiring.nodeRoom]).
  /// [node] builds the view of every node.
  ///
  /// That is the wiring the graph starts with. No pair may be given twice.
  factory GraphProperties({
    required Actor board,
    required int nodeCount,
    required List<(int, int)> edges,
    required GraphNodeBuilder node,
    BoxConstraints constraint = const BoxConstraints(),
    Alignment alignment = Alignment.center,
    String? debugLabel,
    int iterations = 50,
    int seed = 42,
    double spacing = 1.0,
    double edgeStrength = 1.0,
    double repulsion = 1.0,
    Rect nodeRoom = Rect.zero,
  }) {
    assert(nodeCount > 0, "Node count must be greater than 0");
    assert(
      edges.every((e) => e.$1 < nodeCount && e.$2 < nodeCount),
      "Edges must be within node count, got ${edges.map((e) => "(${e.$1}, ${e.$2})").join(", ")} for $nodeCount nodes ($debugLabel)",
    );
    assert(
      edges.toSet().length == edges.length,
      "An edge may be given only once ($debugLabel)",
    );

    return GraphProperties.wired(
      board: board,
      nodeCount: nodeCount,
      node: node,
      wiring: GraphWiring(
        nodes: [for (var node = 0; node < nodeCount; node++) node],
        edges: edges,
        iterations: iterations,
        seed: seed,
        spacing: spacing,
        edgeStrength: edgeStrength,
        repulsion: repulsion,
        nodeRoom: nodeRoom,
      ),
      constraint: constraint,
      alignment: alignment,
      debugLabel: debugLabel,
    );
  }

  /// A graph of [nodeCount] nodes in [board] that starts with [wiring],
  /// which fits its layout to the board's box held to [constraint], placed
  /// in it as [alignment] says.
  GraphProperties.wired({
    required this.board,
    required int nodeCount,
    required GraphWiring wiring,
    required GraphNodeBuilder node,
    this.constraint = const BoxConstraints(),
    this.alignment = Alignment.center,
    this.debugLabel,
  }) : _node = node,
       wiring = Signal<GraphWiring>.constant(
         wiring,
         debugLabel: childDebugLabel(debugLabel, "wiring"),
       ) {
    for (var index = 0; index < nodeCount; index++) {
      addNode();
    }
  }

  /// The actor the graph stands in: every node is laid out in its box, and
  /// its view draws the edges ([edgeView]).
  final Actor board;

  /// What the signals and actors of this graph are called.
  final String? debugLabel;

  final GraphNodeBuilder _node;

  /// Which nodes are laid out and which edges run between them at this
  /// moment. Change it with [GraphRewireExtension.rewire]; while the graph
  /// is on its way it holds a [WiringTransition].
  final Signal<GraphWiring> wiring;

  /// What the size of the [board]'s box is held to before the wiring is
  /// laid out in it.
  final BoxConstraints constraint;

  /// Where the laid out graph stands in the [board]'s box, from -1 at the
  /// top or left to 1 at the bottom or right.
  final Alignment alignment;

  (Size, GraphWiring, GraphLayout)? _lastLayout;

  /// Where [wiring] puts the nodes in a board of [boardSize]: laid out in
  /// that size held to [constraint] and placed as [alignment] says.
  ///
  /// The world asks for it once per node ([GraphNodePlace]), so the last
  /// layout is kept and worked out again only when the size or the wiring
  /// changes.
  GraphLayout layoutIn(Size boardSize, GraphWiring wiring) {
    if (_lastLayout case (
      final size,
      final known,
      final layout,
    ) when size == boardSize && known == wiring) {
      return layout;
    }
    final fitted = constraint.constrain(boardSize);
    final layout = wiring
        .layoutIn(fitted)
        .shifted(alignment.inscribe(fitted, Offset.zero & boardSize).topLeft);
    _lastLayout = (boardSize, wiring, layout);
    return layout;
  }

  final _nodes = <GraphNode>[];
  final _edgeProperties = <(int, int), EdgeProperties>{};

  /// The nodes, in the order of the node indices of the edges. A node keeps
  /// its actor, and with it its transition and anything that stands beside
  /// it, however the graph is rewired.
  List<GraphNode> get nodes => List.unmodifiable(_nodes);

  /// Adds a node off stage, with the next node index, for a later wiring to
  /// lay out. A node no wiring lays out stands in the middle of the board.
  GraphNode addNode() {
    final node = GraphNode._(this, _nodes.length);
    _nodes.add(node);
    return node;
  }

  /// How far the edge between the nodes of [edge] is drawn. An edge keeps
  /// its progress while the graph is rewired, so an edge that was shown is
  /// there again when a later wiring brings it back.
  EdgeProperties edge((int, int) edge) => _edgeProperties.putIfAbsent(
    edge,
    () => EdgeProperties.constant(
      debugLabel: childDebugLabel(debugLabel, "edge_${edge.$1}_${edge.$2}"),
    ),
  );

  /// The edges the graph has at this moment, each drawn as far as its
  /// [edge] progress says and as faded as the wiring says while the graph
  /// is being rewired, between where the world stands their nodes. Give it
  /// as the view of the [board], or as part of it.
  Widget edgeView({Color color = Colors.grey, double width = 4.0}) =>
      ConsumerBuilder(
        builder: (context, ref) {
          final layout = ref.watch(wiring).edgeLayout;
          return ActorEdges(
            edges: [
              for (final edge in layout.edges)
                ActorEdge(
                  _nodes[edge.$1],
                  _nodes[edge.$2],
                  progress: this.edge(edge),
                  opacity: layout.opacityOf(edge),
                ),
            ],
            color: color,
            width: width,
          );
        },
      );

  /// The edges that are drawn at this moment: first those of the layout, in
  /// its order, then those that were shown under an earlier wiring.
  List<(int, int)> shownEdges(AnimationRef ref) => {
    ...ref.read(wiring).edgeLayout.edges,
    ..._edgeProperties.keys,
  }.where((edge) => isEdgeVisible(ref, edge)).toList();

  /// Whether node [index] is visible.
  bool isNodeVisible(AnimationRef ref, int index) =>
      _nodes[index].isVisible(ref);

  /// Whether the edge between the nodes of [edge] has been shown.
  bool isEdgeVisible(AnimationRef ref, (int, int) edge) =>
      this.edge(edge).isVisible(ref);
}

/// A node of a [GraphProperties]: an actor in the graph's board that stands
/// where the graph's wiring lays out node [index] ([GraphNodePlace]), with
/// the top left corner of its view on that spot.
///
/// Its place follows the wiring signal, so a rewire moves it and a jump, a
/// step back or a resume lays the graph out from the board's real size in
/// its first frame.
class GraphNode extends Actor {
  GraphNode._(this.graph, this.index)
    : super("${graph.debugLabel ?? "graph"} node $index");

  /// The graph this node is part of.
  final GraphProperties graph;

  /// The node index of this node, as in the edges of the graph's wiring.
  final int index;

  @override
  Place box(DerivedSignals signals) => GraphNodePlace(
    graph,
    index,
    signals.read(graph.wiring),
  ).inside(graph.board);

  @override
  Widget build(BuildContext context) => graph._node(context, index);
}

/// The place where [wiring] lays node [index] of [graph] out in the box of
/// the actor's parent ([GraphProperties.layoutIn]), with the view's top
/// left corner on that spot, or in the middle of the box for a node the
/// wiring leaves out.
///
/// The place holds the wiring, not a laid out position, so a graph reached
/// by a jump, a step back or a resume is laid out from its real size in
/// its first frame.
final class GraphNodePlace extends LaidOutPlace {
  /// Creates the place of node [index] of [graph] as [wiring] lays it out.
  const GraphNodePlace(this.graph, this.index, this.wiring);

  /// The graph the node is part of.
  final GraphProperties graph;

  /// The index of the node in the graph.
  final int index;

  /// The layout that places the node.
  final GraphWiring wiring;

  @override
  Offset cornerIn(Size parent, Size own) =>
      graph.layoutIn(parent, wiring).nodePositions[index] ??
      parent.center(Offset.zero);

  @override
  bool operator ==(Object other) =>
      other is GraphNodePlace &&
      identical(other.graph, graph) &&
      other.index == index &&
      other.wiring == wiring;

  @override
  int get hashCode => Object.hash(identityHashCode(graph), index, wiring);

  @override
  String toString() => "GraphNodePlace($index)";
}

/// Tells whether an actor can be seen.
extension ActorVisibility on Actor {
  /// Whether this actor is on stage and can be seen at this moment.
  bool isVisible(AnimationRef ref) =>
      ref.read(Cast.onStage).contains(this) && ref.read(presence) > 0;
}
