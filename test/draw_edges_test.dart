import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

void main() {
  test("draws edges one after another, each from tail to head", () {
    final edges = EdgeProperties.list(3, label: "edge");
    final harness = AnimationHarness((ref) sync* {
      yield* ref(edges.draw(each: 300.ms, apart: 100.ms));
    })..run(150.ms);

    expect(
      [for (final edge in edges) harness.read(edge.headProgress) > 0],
      [true, true, false],
      reason: "The third edge should wait two steps of apart",
    );
    expect(
      [for (final edge in edges) harness.read(edge.tailProgress)],
      [0, 0, 0],
      reason: "Every edge should grow from its tail",
    );

    harness.run(400.ms);
    expect(
      [for (final edge in edges) harness.read(edge.headProgress)],
      [1, 1, 1],
    );
  });

  test("arrives once the last edge is drawn", () {
    final edges = EdgeProperties.list(4);
    final harness = AnimationHarness((ref) sync* {});
    expect(
      edges.draw(each: 300.ms, apart: 100.ms).arrival(harness.ref),
      600.ms,
    );
    expect(<EdgeProperties>[].draw().arrival(harness.ref), Duration.zero);
  });
}
