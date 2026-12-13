import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

const _size = Size(400, 300);

/// Nodes 0 to 3 in a line.
const _line = GraphWiring(nodes: [0, 1, 2, 3], edges: [(0, 1), (1, 2), (2, 3)]);

/// Nodes 1 to 4 around node 4: node 0 is left out and node 4 is new.
const _star = GraphWiring(
  nodes: [1, 2, 3, 4],
  edges: [(1, 4), (2, 4), (3, 4), (1, 2)],
  seed: 7,
);

/// A board of [_size] at the top left of the world, which draws nothing
/// itself.
BoxActor _board() => BoxActor(
  "board",
  Place.rect(Offset.zero & _size),
  (context) => const SizedBox(),
);

/// A node of 10 by 10 that shows its index.
Widget _node(BuildContext context, int index) =>
    SizedBox.square(dimension: 10, child: Text("$index"));

GraphProperties _graph() => GraphProperties.wired(
  board: _board(),
  nodeCount: 5,
  wiring: _line,
  node: _node,
  debugLabel: "rewired",
);

extension on AnimationHarness {
  /// Where the wiring the graph has now puts its nodes in a board of
  /// [_size].
  GraphLayout layoutOf(GraphProperties graph) =>
      graph.layoutIn(_size, read(graph.wiring));
}

void main() {
  group("GraphWiring", () {
    test("is a value: equal wirings give the same layout", () {
      const same = GraphWiring(
        nodes: [0, 1, 2, 3],
        edges: [(0, 1), (1, 2), (2, 3)],
      );

      expect(same, _line);
      expect(same.hashCode, _line.hashCode);
      expect(_star, isNot(_line));
      expect(
        same.layoutIn(_size).nodePositions,
        _line.layoutIn(_size).nodePositions,
      );
    });

    test("lays out as GraphLayout.compute does for the same graph", () {
      final computed = GraphLayout.compute(
        nodeCount: 4,
        edges: const [(0, 1), (1, 2), (2, 3)],
        size: _size,
      );

      expect(_line.layoutIn(_size).nodePositions, computed.nodePositions);
    });

    test("lays out only the nodes it names", () {
      expect(_star.layoutIn(_size).nodePositions.keys, [1, 2, 3, 4]);
    });

    test("starts from the layout of the wiring it comes from", () {
      const settled = GraphWiring(nodes: [0, 1, 2, 3], edges: [], from: _line);
      const still = GraphWiring(
        nodes: [0, 1, 2, 3],
        edges: [],
        iterations: 0,
        from: _line,
      );

      expect(
        still.layoutIn(_size).nodePositions,
        _line.layoutIn(_size).nodePositions,
        reason: "Without iterations the nodes should stay where they start",
      );
      expect(
        settled.layoutIn(_size).nodePositions,
        isNot(
          const GraphWiring(
            nodes: [0, 1, 2, 3],
            edges: [],
          ).layoutIn(_size).nodePositions,
        ),
        reason: "Where the nodes start should shape where they end",
      );
    });
  });

  group("GraphLayout.between", () {
    final from = _line.layoutIn(_size);
    final to = _star.layoutIn(_size);
    final half = GraphLayout.between(from, to, 0.5);
    final quarter = GraphLayout.between(from, to, 0.25);
    final late = GraphLayout.between(from, to, 0.75);

    test("glides the nodes both layouts place in a straight line", () {
      expect(
        half.nodePositions[1],
        Offset.lerp(from.nodePositions[1], to.nodePositions[1], 0.5),
      );
    });

    test("keeps a node only one layout places where that one has it", () {
      expect(half.nodePositions[0], from.nodePositions[0]);
      expect(half.nodePositions[4], to.nodePositions[4]);
    });

    test("fades old edges out first, then new edges in", () {
      expect(half.edges, [(0, 1), (1, 2), (2, 3), (1, 4), (2, 4), (3, 4)]);
      expect(
        [quarter.opacityOf((0, 1)), quarter.opacityOf((1, 4))],
        [0.5, 0.0],
        reason: "Old edges should go before new ones come",
      );
      expect(
        [late.opacityOf((0, 1)), late.opacityOf((1, 4))],
        [0.0, 0.5],
        reason: "New edges should come once the old ones are gone",
      );
      expect(
        [quarter.opacityOf((1, 2)), half.opacityOf((1, 2))],
        [1.0, 1.0],
        reason: "An edge both layouts have should stay",
      );
    });
  });

  group("GraphProperties.rewire", () {
    test("moves the nodes to the new layout and keeps their actors", () {
      final graph = _graph();
      final nodes = graph.nodes;
      final harness = AnimationHarness((ref) sync* {
        yield* ref(graph.rewire(_star, 1.seconds));
      });
      final before = harness.layoutOf(graph);
      harness.run(500.ms);
      final midway = harness.layoutOf(graph);
      harness.run(1.seconds);
      final after = harness.layoutOf(graph);

      expect(harness.read(graph.wiring), _star);
      expect(
        after.nodePositions,
        _star.layoutIn(_size).nodePositions,
        reason: "The graph should end on the layout of the new wiring",
      );
      expect(
        (midway.nodePositions[1]! - before.nodePositions[1]!).distance,
        lessThan((after.nodePositions[1]! - before.nodePositions[1]!).distance),
        reason: "A node should be on its way while the graph is rewired",
      );
      expect(
        graph.nodes,
        nodes,
        reason: "Rewiring should not replace the actors of the nodes",
      );
    });

    testWidgets("places a node at the layout position of its real size and "
        "the rest in the middle", (tester) async {
      final graph = _graph();
      final harness = AnimationHarness((ref) sync* {
        yield* ref(graph.rewire(_star, Duration.zero));
      })..run(100.ms);
      // Only the board and its nodes: not the page the harness turned to.
      final actors = [graph.board, ...graph.nodes];
      harness.signals.set(Cast.onStage, Cast(actors));
      for (final actor in actors) {
        harness.signals.set(actor.presence, 1.0);
      }
      await tester.pumpWidget(
        presentationHarness(harness.signals, const World()),
      );
      Offset topLeftOf(int index) => tester.getTopLeft(find.text("$index"));

      expect(
        topLeftOf(4),
        _star.layoutIn(_size).nodePositions[4],
        reason: "The first frame should lay the graph out in its real size",
      );
      expect(
        topLeftOf(0),
        _size.center(Offset.zero),
        reason: "A node the wiring leaves out should stand in the middle",
      );
    });

    test("keeps shown edges both wirings have and leaves new ones hidden", () {
      final graph = _graph();
      final harness = AnimationHarness((ref) sync* {
        yield* ref.stage("one", (ref) sync* {
          yield* ref(graph.visibility(graph.nodes.take(4)));
          yield* ref(graph.rewire(_star, 500.ms));
        });
        yield* ref(graph.visibility(graph.nodes.skip(1)));
      })..run(10.seconds);

      expect(
        graph.shownEdges(harness.ref),
        [(1, 2), (0, 1), (2, 3)],
        reason:
            "The edge both wirings have should stay shown, and rewiring "
            "should not show the new edges by itself",
      );
      expect(harness.layoutOf(graph).edges, [(1, 4), (2, 4), (3, 4), (1, 2)]);

      harness.animator.nextStage(harness.ref);
      harness.run(10.seconds);

      expect(
        graph.shownEdges(harness.ref),
        [(1, 4), (2, 4), (3, 4), (1, 2)],
        reason:
            "Showing the nodes should grow the edges of the new wiring "
            "and put away those of the old one",
      );
    });

    test("going back a stage restores the wiring and its layout", () {
      final graph = _graph();
      final harness = AnimationHarness((ref) sync* {
        yield* ref.stage("one", (ref) sync* {});
        yield* ref.stage("two", (ref) sync* {
          yield* ref(graph.rewire(_star, 500.ms));
        });
      })..run(100.ms);
      harness.animator.nextStage(harness.ref);
      harness.run(1.seconds);
      expect(harness.read(graph.wiring), _star);

      harness.animator.previousStage(harness.ref);
      harness.tick();

      expect(harness.read(graph.wiring), _line);
      expect(
        harness.layoutOf(graph).nodePositions,
        _line.layoutIn(_size).nodePositions,
      );
    });
  });

  group("GraphProperties.visibility", () {
    test("shows the edges between visible nodes", () {
      final graph = _graph();
      final label = BoxActor(
        "label",
        Place.beside(graph.nodes[0]),
        (context) => const Text("label"),
        parent: graph.board,
      );
      final harness = AnimationHarness((ref) sync* {
        yield* ref(graph.visibility({graph.nodes[0], graph.nodes[1], label}));
      })..run(3.seconds);

      expect(
        [for (var i = 0; i < 3; i++) graph.isNodeVisible(harness.ref, i)],
        [true, true, false],
        reason: "Nodes should be numbered from 0, like in the edges",
      );
      expect(
        [
          for (final edge in const [(0, 1), (1, 2)])
            graph.isEdgeVisible(harness.ref, edge),
        ],
        [true, false],
        reason: "Only the edge between two visible nodes should show",
      );
      expect(
        label.isVisible(harness.ref),
        isTrue,
        reason: "Other actors of the board can be shown with the nodes",
      );
    });

    test("pops a hidden actor out and takes it off stage", () {
      final graph = _graph();
      final harness = AnimationHarness((ref) sync* {
        yield* ref(graph.visibility(graph.nodes.take(2)));
        yield* ref(graph.visibility(graph.nodes.take(1)));
      })..run(5.seconds);

      expect(graph.isNodeVisible(harness.ref, 0), isTrue);
      expect(
        harness.read(Cast.onStage).contains(graph.nodes[1]),
        isFalse,
        reason: "A node that is hidden should leave the stage",
      );
      expect(graph.isEdgeVisible(harness.ref, (0, 1)), isFalse);
    });

    test("edgesVisibility without edges shows those between visible nodes", () {
      final graph = _graph();
      final harness = AnimationHarness((ref) sync* {
        yield* ref(graph.nodes[1].fadeIn(duration: Duration.zero));
        yield* ref(graph.nodes[2].fadeIn(duration: Duration.zero));
        yield* ref(graph.edgesVisibility());
      })..run(3.seconds);

      expect(
        [
          for (final edge in const [(0, 1), (1, 2)])
            graph.isEdgeVisible(harness.ref, edge),
        ],
        [false, true],
        reason:
            "The edge between nodes 1 and 2 should show, not the one to "
            "the hidden node 0",
      );
    });
  });
}
