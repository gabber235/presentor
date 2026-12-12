import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

void main() {
  group("GraphLayout.compute", () {
    const size = Size(400, 300);
    const edges = [(0, 1), (2, 3)];

    GraphLayout layout({int seed = 42, int nodeCount = 4}) =>
        GraphLayout.compute(
          nodeCount: nodeCount,
          edges: edges,
          size: size,
          seed: seed,
        );

    test("returns an empty layout without nodes", () {
      final empty = GraphLayout.compute(
        nodeCount: 0,
        edges: const [],
        size: size,
      );

      expect(empty.nodeCount, equals(0), reason: "No nodes means no positions");
    });

    test("is deterministic for the same seed", () {
      expect(
        layout().nodePositions,
        equals(layout().nodePositions),
        reason: "Slides rely on the same layout every time they are shown",
      );
      expect(
        layout(seed: 7).nodePositions,
        isNot(equals(layout().nodePositions)),
        reason: "A different seed should produce a different layout",
      );
    });

    test("keeps every node inside the canvas", () {
      final positions = layout(nodeCount: 12).nodePositions.values;

      for (final position in positions) {
        expect(
          (Offset.zero & size).contains(position),
          isTrue,
          reason: "Node at $position should stay within $size",
        );
      }
    });

    test("keeps the room of every node inside the canvas and free", () {
      // A tile of 40 by 40 under its spot, with a label of 20 above it.
      const room = Rect.fromLTRB(0, -20, 40, 40);
      final rooms = [
        for (final spot in GraphLayout.compute(
          nodeCount: 20,
          edges: [for (var node = 1; node < 20; node++) (0, node)],
          size: size,
          spacing: 0.3,
          nodeRoom: room,
        ).nodePositions.values)
          room.shift(spot),
      ];

      for (final (index, placed) in rooms.indexed) {
        expect(
          (Offset.zero & size).inflate(0.01).contains(placed.topLeft) &&
              (Offset.zero & size).inflate(0.01).contains(placed.bottomRight),
          isTrue,
          reason: "Room $placed should stay within $size",
        );
        for (final other in rooms.skip(index + 1)) {
          final shared = placed.intersect(other);
          expect(
            shared.width > 0.01 && shared.height > 0.01,
            isFalse,
            reason: "Rooms $placed and $other should not overlap",
          );
        }
      }
    });

    test("pulls connected nodes closer than unconnected ones", () {
      final positions = layout().nodePositions;
      final connected = (positions[0]! - positions[1]!).distance;
      final unconnected = (positions[0]! - positions[2]!).distance;

      expect(
        connected,
        lessThan(unconnected),
        reason: "Edges attract their nodes while all nodes repel each other",
      );
    });

    test("keeps the edges it was given", () {
      expect(
        layout().edges,
        equals(edges),
        reason: "The layout should expose the edges for painting",
      );
    });
  });
}
