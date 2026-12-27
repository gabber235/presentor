import "dart:math";

import "package:flutter/foundation.dart";
import "package:flutter/rendering.dart";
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

  /// The pixels of a 400 by 300 picture with [wall] in a [room] in its top
  /// left corner, as RGBA.
  Future<Uint8List> wallPixels(
    TileWall wall, {
    Size room = const Size(400, 300),
  }) async {
    await pumpTiles(
      RepaintBoundary(
        child: SizedBox(
          width: 400,
          height: 300,
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox.fromSize(size: room, child: wall),
          ),
        ),
      ),
    );
    final boundary = renderObject<RenderRepaintBoundary>(
      find.byType(RepaintBoundary).last,
    );
    final data = await runAsync(() async {
      final image = await boundary.toImage();
      final bytes = await image.toByteData();
      image.dispose();
      return bytes;
    });
    return data!.buffer.asUint8List();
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
    final first = await tester.wallPixels(const TileWall("Networks"));
    final again = await tester.wallPixels(const TileWall("Networks"));
    final other = await tester.wallPixels(const TileWall("Encapsulation"));

    expect(
      (listEquals(first, again), listEquals(first, other)),
      equals((true, false)),
      reason: "Each deck title should give its own stable wall",
    );
  });

  testWidgets("a tile wall fills its room and is cut by its edge", (
    tester,
  ) async {
    final pixels = await tester.wallPixels(
      const TileWall("Networks", tile: 100),
      room: const Size(250, 150),
    );
    bool painted(int x, int y) => pixels[(y * 400 + x) * 4 + 3] != 0;

    expect(
      [
        for (var x = 5; x < 250; x += 20)
          for (var y = 5; y < 150; y += 20) painted(x, y),
      ],
      contains(true),
      reason: "The wall should draw tiles in its room",
    );
    expect(
      [
        for (var y = 0; y < 300; y += 10) painted(255, y),
        for (var x = 0; x < 400; x += 10) painted(x, 155),
      ],
      everyElement(isFalse),
      reason: "A tile that crosses the edge of the room should be cut there",
    );
  });

  testWidgets("a tile wall stands still at first, then turns a tile over, "
      "and looks the same a period later", (tester) async {
    Future<Uint8List> at(double time) =>
        tester.wallPixels(TileWall("Networks", time: time));
    final start = await at(0);

    expect(
      listEquals(start, await at(TileWall.still - 0.1)),
      isTrue,
      reason: "No tile should turn while the wall has only just come in",
    );
    final later = [
      for (var time = TileWall.still + 1; time < TileWall.period / 2; time += 3)
        await at(time),
    ];
    expect(
      later.any((pixels) => !listEquals(pixels, start)),
      isTrue,
      reason: "Tiles should turn over while the wall is held",
    );
    expect(
      listEquals(start, await at(TileWall.period)),
      isTrue,
      reason: "A time that starts over every period should show no jump",
    );
  });

  testWidgets("a tile wall comes in from nothing to every tile", (
    tester,
  ) async {
    final none = await tester.wallPixels(const TileWall("Networks", shown: 0));
    final half = await tester.wallPixels(
      const TileWall("Networks", shown: 0.5),
    );
    final all = await tester.wallPixels(const TileWall("Networks"));
    int painted(Uint8List pixels) => [
      for (var index = 3; index < pixels.length; index += 4)
        if (pixels[index] != 0) index,
    ].length;

    expect(
      painted(none),
      equals(0),
      reason: "A wall that has not come in should draw nothing",
    );
    expect(
      painted(half),
      allOf(greaterThan(0), lessThan(painted(all))),
      reason: "A wall half way in should show part of its tiles",
    );
  });

  testWidgets("a tile wall shows its window over the middle", (tester) async {
    await tester.pumpTiles(
      const SizedBox(
        width: 800,
        height: 600,
        child: TileWall("Networks", window: Icon(Icons.pets)),
      ),
    );

    expect(
      tester.getCenter(find.byIcon(Icons.pets)),
      equals(tester.getCenter(find.byType(TileWall))),
      reason: "The artwork should sit in the middle of the wall",
    );
  });
}
