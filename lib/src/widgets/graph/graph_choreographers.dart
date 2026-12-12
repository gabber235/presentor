import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

SimultaneousChoreographer _animateShowEdges(
  AnimationRef ref,
  (int, int) edge,
  Set<int> alreadyVisibleNodes,
  EdgeProperties properties,
  Duration duration,
) {
  final (startNode, endNode) = edge;
  final startVisible = alreadyVisibleNodes.contains(startNode);
  final endVisible = alreadyVisibleNodes.contains(endNode);

  final from = !startVisible && endVisible ? 1.0 : 0.0;
  return [
    properties.tailProgress(from: from, 0, duration),
    properties.headProgress(from: from, 1, duration),
  ].all();
}

SimultaneousChoreographer _animateHideEdges(
  AnimationRef ref,
  (int, int) edge,
  Set<int> resultingVisibleNodes,
  EdgeProperties properties,
  Duration duration,
) {
  final (startNode, endNode) = edge;
  final startVisible = resultingVisibleNodes.contains(startNode);
  final endVisible = resultingVisibleNodes.contains(endNode);

  final to = switch ((startVisible, endVisible)) {
    (false, false) => 0.5,
    (true, _) => 0.0,
    (false, true) => 1.0,
  };

  return [
    properties.tailProgress(to, duration),
    properties.headProgress(to, duration),
  ].all();
}

extension on GraphProperties {
  /// The indices of the nodes that are visible at this moment.
  Set<int> visibleNodes(AnimationRef ref) => {
    for (final (index, node) in nodes.indexed)
      if (node.isVisible(ref)) index,
  };
}

/// A choreographer that animates edge visibility for GraphProperties.
class GraphEdgesVisibilityChoreographer extends Choreographer {
  /// Creates a change of which edges of [properties] are shown.
  const GraphEdgesVisibilityChoreographer({
    required this.properties,
    this.visibleEdges,
    this.duration = const Duration(milliseconds: 1000),
    this.stagger = const Duration(milliseconds: 100),
  });

  /// The graph whose edges change.
  final GraphProperties properties;

  /// The edges to show, as pairs of node indices, or `null` for every edge between visible nodes.
  final Set<(int, int)>? visibleEdges;

  /// How long each edge takes to grow or shrink.
  final Duration duration;

  /// How long after one edge starts the next one starts.
  final Duration stagger;

  @override
  Performer generate(AnimationRef ref) {
    final layout = ref.read(properties.wiring).edgeLayout;
    final visibleNodes = properties.visibleNodes(ref);
    final targetEdges =
        visibleEdges ??
        layout.edges
            .where(
              (edge) =>
                  visibleNodes.contains(edge.$1) &&
                  visibleNodes.contains(edge.$2),
            )
            .toSet();
    final shown = properties.shownEdges(ref);

    if (targetEdges.isEmpty) {
      return ref.all([
        for (final edge in shown)
          _animateHideEdges(
            ref,
            edge,
            visibleNodes,
            properties.edge(edge),
            duration,
          ),
      ]);
    }

    final showing = targetEdges.where(layout.edges.contains).toSet();

    return ref.stagger([
      for (final edge in shown)
        if (!showing.contains(edge))
          _animateHideEdges(
            ref,
            edge,
            visibleNodes,
            properties.edge(edge),
            duration,
          ),
      for (final edge in showing)
        if (!properties.isEdgeVisible(ref, edge))
          _animateShowEdges(
            ref,
            edge,
            visibleNodes,
            properties.edge(edge),
            duration,
          ),
    ], stagger: stagger);
  }
}

/// A choreographer that shows exactly [visible] of the actors of a graph's
/// board, nodes and others, and the edges between the visible nodes.
class GraphCombinedVisibilityChoreographer extends Choreographer {
  /// Creates a change that shows exactly [visible] of the graph.
  const GraphCombinedVisibilityChoreographer({
    required this.properties,
    required this.visible,
    this.duration = const Duration(milliseconds: 1000),
    this.stagger = const Duration(milliseconds: 100),
  });

  /// The graph whose actors change.
  final GraphProperties properties;

  /// The actors to show; every other actor of the board is hidden.
  final Set<Actor> visible;

  /// How long each change takes.
  final Duration duration;

  /// How long after one actor or edge starts the next one starts.
  final Duration stagger;

  @override
  Performer generate(AnimationRef ref) {
    final layout = ref.read(properties.wiring).edgeLayout;

    final resultingVisibleNodes = {
      for (final (index, node) in properties.nodes.indexed)
        if (visible.contains(node)) index,
    };

    final showing = layout.edges.where((edge) {
      return resultingVisibleNodes.contains(edge.$1) &&
          resultingVisibleNodes.contains(edge.$2);
    }).toSet();

    final alreadyVisibleNodes = properties.visibleNodes(ref);

    return SequencePerformerFactory(
      performers: [
        ref.stagger([
          for (final edge in properties.shownEdges(ref))
            if (!showing.contains(edge))
              _animateHideEdges(
                ref,
                edge,
                resultingVisibleNodes,
                properties.edge(edge),
                duration,
              ),
        ], stagger: stagger),
        _actorVisibility(ref),
        ref.stagger([
          for (final edge in showing)
            if (!properties.isEdgeVisible(ref, edge))
              _animateShowEdges(
                ref,
                edge,
                alreadyVisibleNodes,
                properties.edge(edge),
                duration,
              ),
        ], stagger: stagger),
      ],
    );
  }

  /// Shows exactly [visible] of the actors of the board and hides the rest:
  /// the nodes in the order of their indices, then the other actors that
  /// stand in the board in the order they entered, then the rest of
  /// [visible].
  ///
  /// Hiding and showing start together. Hidden actors pop out over the
  /// first 40% of [duration] and leave the stage; when something was
  /// already visible, shown actors wait for that and pop in over the
  /// remaining 60%. Both groups are staggered by [stagger].
  Performer _actorVisibility(AnimationRef ref) {
    final reader = DerivedSignals(signals: ref.signals);
    final board = properties.board;
    final actors = {
      ...properties.nodes,
      for (final actor in ref.read(Cast.onStage).actors)
        if (identical(actor.standsIn(reader), board)) actor,
      ...visible,
    };
    final shown = {
      for (final actor in actors)
        if (actor.isVisible(ref)) actor,
    };
    final adding = [
      for (final actor in actors)
        if (visible.contains(actor) && !shown.contains(actor)) actor,
    ];
    final removing = [
      for (final actor in actors)
        if (shown.contains(actor) && !visible.contains(actor)) actor,
    ];
    if (adding.isEmpty && removing.isEmpty) return const EmptyPerformer();

    final showDuration = duration * 0.6;
    final hideDuration = duration * 0.4;
    final showDelay = shown.isNotEmpty
        ? duration - showDuration
        : Duration.zero;

    return SimultaneousPerformerFactory(
      animatorTime: ref.animator.animatorTime,
      performers: [
        ref.stagger([
          for (final actor in adding)
            actor.enter(Entrance.pop.over(showDuration)).delayed(showDelay),
        ], stagger: stagger),
        ref.stagger([
          for (final actor in removing) actor.popOut(hideDuration),
        ], stagger: stagger),
      ],
    );
  }
}

/// Shows and hides parts of a graph.
extension GraphPropertiesExtension on GraphProperties {
  /// Shows exactly the edges [visibleEdges], given as pairs of node indices,
  /// or the edges between visible nodes without it, and hides the rest.
  /// Only edges the graph has at this moment can be shown.
  GraphEdgesVisibilityChoreographer edgesVisibility({
    Set<(int, int)>? visibleEdges,
    Duration duration = const Duration(milliseconds: 1000),
    Duration stagger = const Duration(milliseconds: 100),
  }) {
    return GraphEdgesVisibilityChoreographer(
      properties: this,
      visibleEdges: visibleEdges,
      duration: duration,
      stagger: stagger,
    );
  }

  /// Shows exactly the actors in [visible], nodes and any others that stand
  /// in the [GraphProperties.board], with the edges between the visible
  /// nodes, and hides the rest: a shown actor enters with a pop, a hidden
  /// one pops out and leaves the stage. Hidden edges go first, then the
  /// actors change, then new edges grow.
  GraphCombinedVisibilityChoreographer visibility(
    Iterable<Actor> visible, {
    Duration duration = const Duration(milliseconds: 1000),
    Duration stagger = const Duration(milliseconds: 100),
  }) {
    return GraphCombinedVisibilityChoreographer(
      properties: this,
      visible: visible.toSet(),
      duration: duration,
      stagger: stagger,
    );
  }
}

/// Changes how a graph is wired.
extension GraphRewireExtension on GraphProperties {
  /// Rewires the graph to [wiring] over [duration], from however it is
  /// wired when the move starts.
  ///
  /// Every node keeps its actor and its visibility. A node both wirings lay
  /// out glides from its old place to its new one; a node only the new one
  /// lays out stands at its new place at once, so show it when it should
  /// appear; a node the new one leaves out goes to the middle of the board
  /// when the move ends, so hide it first. Edges only the old wiring has
  /// fade out over the first half and edges only the new one has fade in
  /// over the second half. A new edge is drawn only once it has been shown,
  /// with [GraphPropertiesExtension.visibility] or
  /// [GraphPropertiesExtension.edgesVisibility].
  ///
  /// The wiring is a signal, so going back or jumping restores it, and the
  /// layout with it.
  SignalTweenChoreographer<GraphWiring> rewire(
    GraphWiring wiring,
    Duration duration, {
    Curve curve = Curves.easeInOutCubic,
  }) => SignalTweenChoreographer.constant(
    signal: this.wiring,
    end: wiring,
    duration: duration,
    curve: curve,
    builder: (begin, end) => GraphWiringTween(begin: begin, end: end),
  );
}

/// Draws edges one after another.
extension DrawEdgesExtension on List<EdgeProperties> {
  /// Draws these edges one after another, in this order, each from its tail
  /// to its head over [each], the next starting [apart] after the one
  /// before.
  ///
  /// It arrives once the last edge is drawn, so in an
  /// [InTurnExtension.inTurn] the edges can follow the nodes they join:
  ///
  /// ```dart
  /// yield* ref([nodes.enter(Entrance.pop), edges.draw()].inTurn());
  /// ```
  DrawEdgesChoreographer draw({
    Duration each = const Duration(milliseconds: 320),
    Duration apart = const Duration(milliseconds: 90),
    Curve curve = Curves.easeInOut,
  }) => DrawEdgesChoreographer(
    edges: this,
    each: each,
    apart: apart,
    curve: curve,
  );
}

/// See [DrawEdgesExtension.draw].
class DrawEdgesChoreographer extends ArrivingChoreographer {
  /// Creates a drawing of [edges].
  const DrawEdgesChoreographer({
    required this.edges,
    required this.each,
    required this.apart,
    required this.curve,
  });

  /// The edges to draw, in order.
  final List<EdgeProperties> edges;

  /// How long each edge takes to draw.
  final Duration each;

  /// How long after one edge starts the next one starts.
  final Duration apart;

  /// The easing of each edge.
  final Curve curve;

  @override
  Duration arrival(AnimationRef ref) =>
      edges.isEmpty ? Duration.zero : apart * (edges.length - 1) + each;

  @override
  Performer generate(AnimationRef ref) => ref.stagger([
    for (final edge in edges)
      [
        edge.tailProgress(0, Duration.zero),
        edge.headProgress(1, each, from: 0, curve: curve),
      ].all(),
  ], stagger: apart);
}
