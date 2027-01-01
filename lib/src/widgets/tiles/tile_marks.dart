import "dart:math" as math;

import "package:flutter/foundation.dart" show internal;
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A single shape picked from [seed], such as the mark before a title or a
/// bullet.
///
/// The same seed always gives the same shape and color, and different
/// seeds give different ones, so marks vary across slides without anyone
/// choosing them. The color comes from [SlideTheme.shapes] unless [color]
/// is set. Below 30 units only solid shapes are picked.
class TileMark extends StatelessWidget {
  /// Creates a mark picked from [seed].
  const TileMark(this.seed, {required this.size, this.color, super.key});

  /// The text the shape and colour are picked from.
  final String seed;

  /// The width and height of the mark.
  final double size;

  /// The colour of the shape, or `null` to pick one from [SlideTheme.shapes].
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final hash = seed.stableHash;
    final shapes = size < 30 ? TileShape.solid : TileShape.values;
    final colors = context.slide.shapes;
    return Tile(
      shape: shapes[hash % shapes.length],
      turns: (hash >> 4) % 4,
      color: color ?? colors[(hash >> 7) % colors.length],
      size: size,
    );
  }
}

/// A row of [count] touching tiles picked from [seed], such as the ornament
/// at the end of a heading row.
class TileRow extends StatelessWidget {
  /// Creates a row of [count] tiles picked from [seed].
  const TileRow(this.seed, {required this.size, this.count = 3, super.key});

  /// The text the tiles are picked from.
  final String seed;

  /// The width and height of each tile.
  final double size;

  /// How many tiles the row has.
  final int count;

  /// What deals the tiles of a row picked from [seed], in turn.
  @internal
  static TileDealer dealerFor(BuildContext context, String seed) => TileDealer(
    math.Random("$seed row".stableHash),
    colors: context.slide.shapes,
    paper: Theme.of(context).colorScheme.surface,
  );

  @override
  Widget build(BuildContext context) {
    final dealer = dealerFor(context, seed);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [for (var i = 0; i < count; i++) dealer.next(size)],
    );
  }
}

/// A wall of [columns] by [rows] touching tiles picked from [seed], with
/// [window] in a round opening over its middle when it is set.
///
/// The title slide shows one next to its title; each deck title gives its
/// own pattern.
class TileWall extends StatelessWidget {
  /// Creates a wall of tiles picked from [seed].
  const TileWall(
    this.seed, {
    this.columns = 4,
    this.rows = 5,
    this.tile = 216,
    this.window,
    super.key,
  });

  /// The text the pattern is picked from.
  final String seed;

  /// How many tiles wide the wall is.
  final int columns;

  /// How many tiles high the wall is.
  final int rows;

  /// The size of one tile.
  final double tile;

  /// What shows in the round opening, such as an animated mascot.
  final Widget? window;

  /// How often a tile is left as plain background, which gives the wall
  /// room to breathe.
  static const emptyChance = 0.18;

  @override
  Widget build(BuildContext context) {
    final paper = Theme.of(context).colorScheme.surface;
    final dealer = TileDealer(
      math.Random(seed.stableHash),
      colors: context.slide.shapes,
      paper: paper,
    );
    final opening = tile * 2;
    return SizedBox(
      width: tile * columns,
      height: tile * rows,
      child: Stack(
        children: [
          for (var row = 0; row < rows; row++)
            for (var column = 0; column < columns; column++)
              Positioned(
                left: column * tile,
                top: row * tile,
                child: dealer.next(tile, emptyChance: emptyChance),
              ),
          if (window != null)
            Positioned(
              left: (tile * columns - opening) / 2,
              top: (tile * rows - opening) / 2,
              width: opening,
              height: opening,
              child: DecoratedBox(
                decoration: BoxDecoration(color: paper, shape: BoxShape.circle),
                child: Center(
                  child: SizedBox.square(
                    dimension: opening * 0.8,
                    child: window,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
