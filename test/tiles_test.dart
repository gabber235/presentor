import "dart:math";

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

extension on WidgetTester {
  Future<void> pumpTiles(Widget child) async {
    view
      ..physicalSize = const Size(1920, 1080)
      ..devicePixelRatio = 1;
    addTearDown(view.reset);
    await pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Align(alignment: Alignment.topLeft, child: child),
      ),
    );
  }

  /// The shape and color of every [Tile] on screen, in paint order.
  List<(TileShape, Color, Color?, int)> get tiles => [
    for (final tile in widgetList<Tile>(find.byType(Tile)))
      (tile.shape, tile.color, tile.background, tile.turns),
  ];
}

void main() {
  test("a stable hash is the same for the same text only", () {
    expect(
      ("Binary".stableHash, "Binary".stableHash == "Decimal".stableHash),
      equals((1998671388, false)),
      reason: "Decoration seeds must not change between runs or platforms",
    );
  });

  testWidgets("a mark is picked from its seed", (tester) async {
    await tester.pumpTiles(
      const Column(
        children: [
          TileMark("Adding in Binary", size: 48),
          TileMark("Adding in Binary", size: 48),
          TileMark("Brainstorm & Scope", size: 48),
        ],
      ),
    );
    final [first, again, other] = tester.tiles;

    expect(
      (first == again, first == other),
      equals((true, false)),
      reason: "The same seed gives the same mark and another seed another",
    );
  });

  testWidgets("small marks only use solid shapes", (tester) async {
    await tester.pumpTiles(
      Column(
        children: [
          for (var i = 0; i < 40; i++) TileMark("bullet $i", size: 18),
        ],
      ),
    );

    expect(
      tester.tiles
          .map((tile) => tile.$1)
          .toSet()
          .difference(TileShape.solid.toSet()),
      isEmpty,
      reason: "Thin or cut shapes read as glitches at bullet size",
    );
  });

  test("a dealt shape always stands out from its background", () {
    final dealer = TileDealer(
      Random(3),
      colors: SlidePalette.light.shapes,
      paper: SlidePalette.light.paper,
    );
    final gaps =
        [for (var i = 0; i < 200; i++) dealer.next(10, emptyChance: 0.2)].map(
          (tile) =>
              (tile.color.computeLuminance() -
                      tile.background!.computeLuminance())
                  .abs(),
        );

    expect(
      gaps.every((gap) => gap > TileDealer.minContrast),
      isTrue,
      reason: "A shape should never fade into the tile behind it",
    );
  });

  testWidgets("a tile wall is the same for the same seed", (tester) async {
    await tester.pumpTiles(const TileWall("Networks"));
    final first = tester.tiles;
    await tester.pumpTiles(const TileWall("Networks"));
    final again = tester.tiles;
    await tester.pumpTiles(const TileWall("Encapsulation"));
    final other = tester.tiles;

    expect(
      first,
      allOf(hasLength(20), equals(again), isNot(equals(other))),
      reason: "Each deck title should give its own stable wall of 4 by 5",
    );
  });

  testWidgets("a tile wall shows its window over the middle", (tester) async {
    await tester.pumpTiles(
      const TileWall("Networks", window: Icon(Icons.pets)),
    );

    expect(
      tester.getCenter(find.byIcon(Icons.pets)),
      equals(tester.getCenter(find.byType(TileWall))),
      reason: "The artwork should sit in the middle of the wall",
    );
  });
}
