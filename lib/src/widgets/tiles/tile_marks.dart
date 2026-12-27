import "dart:math" as math;

import "package:flutter/foundation.dart";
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

  @override
  Widget build(BuildContext context) {
    final dealer = TileDealer(
      math.Random("$seed row".stableHash),
      colors: context.slide.shapes,
      paper: Theme.of(context).colorScheme.surface,
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [for (var i = 0; i < count; i++) dealer.next(size)],
    );
  }
}

/// A wall of touching tiles picked from [seed] that fills its room, with
/// [window] in a round opening over its middle when it is set.
///
/// The wall starts in its top left corner and is cut where its room ends,
/// so a room that is not a whole number of tiles shows part of the last
/// row or column. Each deck title gives its own pattern.
///
/// The wall is a pure function of [time], in seconds: now and then one of
/// its tiles turns over to another tile and, half a [period] later, back.
/// Give it a time that runs to keep the wall alive while a slide is held.
/// [shown] brings the wall in: from 0 to 1 its tiles open one after
/// another, from the top left corner to the bottom right.
class TileWall extends StatelessWidget {
  /// Creates a wall of tiles picked from [seed].
  const TileWall(
    this.seed, {
    this.tile = 216,
    this.time = 0,
    this.shown = 1,
    this.window,
    super.key,
  });

  /// The text the pattern is picked from.
  final String seed;

  /// The size of one tile.
  final double tile;

  /// The moment shown, in seconds, see [TileWall].
  final double time;

  /// How far the wall has come in, from 0 (nothing) to 1 (every tile).
  final double shown;

  /// What shows in the round opening, such as an animated mascot.
  final Widget? window;

  /// How often a tile is left as plain background, which gives the wall
  /// room to breathe.
  static const emptyChance = 0.18;

  /// After how many seconds the wall shows the same picture again, so a
  /// [time] that starts over every period shows no jump.
  static const period = 60.0;

  /// How many seconds a tile takes to turn over.
  static const turning = 0.7;

  /// For how many seconds from the start of a period no tile turns, so a
  /// wall that has just come in stands still at first.
  static const still = 5.0;

  @override
  Widget build(BuildContext context) {
    final paper = Theme.of(context).colorScheme.surface;
    final wall = ClipRect(
      child: CustomPaint(
        size: Size.infinite,
        painter: _WallPainter(
          seed: seed,
          tile: tile,
          time: time,
          shown: shown,
          colors: context.slide.shapes,
          paper: paper,
        ),
      ),
    );
    final window = this.window;
    if (window == null) return wall;
    return Stack(
      fit: StackFit.expand,
      children: [
        wall,
        Center(
          child: SizedBox.square(
            dimension: tile * 2,
            child: DecoratedBox(
              decoration: BoxDecoration(color: paper, shape: BoxShape.circle),
              child: Center(
                child: SizedBox.square(dimension: tile * 1.6, child: window),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _WallPainter extends CustomPainter {
  _WallPainter({
    required this.seed,
    required this.tile,
    required this.time,
    required this.shown,
    required this.colors,
    required this.paper,
  });

  final String seed;
  final double tile;
  final double time;
  final double shown;
  final List<Color> colors;
  final Color paper;

  /// The share of the way in a wall is when its last tile starts to open.
  static const _lastStart = 0.6;

  @override
  void paint(Canvas canvas, Size size) {
    if (shown <= 0 || size.isEmpty) return;
    final columns = (size.width / tile).ceil();
    final rows = (size.height / tile).ceil();
    final diagonal = math.max(1, columns + rows - 2);
    final hash = seed.stableHash;
    final moment = time % TileWall.period;
    for (var row = 0; row < rows; row++) {
      for (var column = 0; column < columns; column++) {
        final start = (column + row) / diagonal * _lastStart;
        final open = Curves.easeOutCubic.transform(
          ((shown - start) / (1 - _lastStart)).clamp(0.0, 1.0),
        );
        if (open <= 0) continue;
        final random = math.Random(hash + (row * 64 + column) * 7919);
        final dealer = TileDealer(random, colors: colors, paper: paper);
        final faces = [
          dealer.next(tile, emptyChance: TileWall.emptyChance),
          dealer.next(tile, emptyChance: TileWall.emptyChance),
        ];
        final (face, width) = _faceAt(moment, random.nextDouble());
        final origin = Offset(column * tile, row * tile);
        final squash = open * width;
        if (squash >= 1) {
          faces[face].paint(canvas, origin);
          continue;
        }
        canvas
          ..save()
          ..translate(origin.dx + tile / 2, 0)
          ..scale(squash, 1)
          ..translate(-origin.dx - tile / 2, 0);
        faces[face].paint(canvas, origin);
        canvas.restore();
      }
    }
  }

  /// Which face a tile shows at [moment] of the period and how wide, from
  /// 0 to 1, it is drawn while it turns: it turns to its second face
  /// [phase] of the way through the first half period, and back half a
  /// period later, and never turns in the first [TileWall.still] seconds.
  static (int face, double width) _faceAt(double moment, double phase) {
    const half = TileWall.period / 2;
    final first =
        TileWall.still + phase * (half - TileWall.turning - TileWall.still);
    for (final (turn, start) in [first, first + half].indexed) {
      final turned = (moment - start) / TileWall.turning;
      if (turned < 0) return (turn, 1);
      if (turned < 1) {
        return (turned < 0.5 ? turn : 1 - turn, Flip.widthAt(turned));
      }
    }
    return (0, 1);
  }

  @override
  bool shouldRepaint(_WallPainter old) =>
      old.seed != seed ||
      old.tile != tile ||
      old.time != time ||
      old.shown != shown ||
      old.paper != paper ||
      !listEquals(old.colors, colors);
}
