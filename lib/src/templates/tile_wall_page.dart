import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// How a [TileWall] moves on a slide: it comes in tile by tile and then
/// keeps turning a tile over now and then for as long as the slide shows.
///
/// A slide holds one, shows the wall with [TileWallPage] (or a
/// [TileWall] of its own that reads [shown] and [time]) and plays it in
/// its first stage:
///
/// ```dart
/// yield fork(wall.turn);
/// yield wall.enter;
/// ```
class TileWallMotion {
  /// Creates the motion of the wall called [label].
  TileWallMotion(String label)
    : shown = Signal.constant(0.0, debugLabel: "$label wall"),
      time = Signal.constant(0.0, debugLabel: "$label wall time");

  /// How long the wall takes to come in.
  static const entering = Duration(milliseconds: 1100);

  /// How far the wall has come in, see [TileWall.shown].
  final Signal<double> shown;

  /// The moment the wall shows, see [TileWall.time].
  final Signal<double> time;

  /// Brings the wall in, tile by tile.
  Script get enter => shown(1, entering, curve: Curves.linear);

  /// Turns tiles over for as long as the slide shows. Fork it, since it
  /// never ends by itself.
  Script get turn => time(
    TileWall.period,
    Duration(milliseconds: (TileWall.period * 1000).round()),
    from: 0,
    curve: Curves.linear,
  ).loop();
}

/// A page with a [TileWall] along one edge and [child] in the rest: beside
/// the words on a wide page, under them on an upright one. The wall is
/// picked from [seed], cut by the page edge, and moves as [motion] says.
///
/// The wall is five tiles high on a wide page and at most [columns] tiles
/// wide, fewer when that would leave the words less than about half of the
/// page. With [wallFirst] it stands on the left (or on top) instead.
class TileWallPage extends StatelessWidget {
  /// Creates a page with [child] next to a wall picked from [seed].
  const TileWallPage({
    required this.seed,
    required this.motion,
    required this.child,
    this.columns = 4,
    this.wallFirst = false,
    this.window,
    super.key,
  });

  /// The text the wall's pattern is picked from.
  final String seed;

  /// How the wall comes in and keeps moving.
  final TileWallMotion motion;

  /// What stands next to the wall.
  final Widget child;

  /// How many tiles wide the wall is at most.
  final int columns;

  /// Whether the wall comes before [child]: on the left, or on top.
  final bool wallFirst;

  /// What shows in the round opening of the wall, see [TileWall.window].
  final Widget? window;

  /// How many tiles fit along the short side of the page.
  static const tilesAcross = 5;

  /// The most of the page the wall takes.
  static const most = 0.46;

  @override
  Widget build(BuildContext context) {
    final page = MediaQuery.sizeOf(context);
    final upright = page.height > page.width;
    final tile = page.shortestSide / tilesAcross;
    final long = upright ? page.height : page.width;
    final count = math.max(
      1,
      math.min(upright ? columns - 1 : columns, (long * most / tile).floor()),
    );
    final wall = SizedBox(
      width: upright ? null : count * tile,
      height: upright ? count * tile : null,
      child: ConsumerBuilder(
        builder: (context, ref) => TileWall(
          seed,
          tile: tile,
          time: ref.watch(motion.time),
          shown: ref.watch(motion.shown),
          window: window,
        ),
      ),
    );
    return Flex(
      direction: upright ? Axis.vertical : Axis.horizontal,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (wallFirst) wall,
        Expanded(child: child),
        if (!wallFirst) wall,
      ],
    );
  }
}
