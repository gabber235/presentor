import "dart:math" as math;

import "package:material_ui/material_ui.dart";

/// The shapes a [Tile] can hold.
enum TileShape {
  /// A circle that fills the tile.
  circle,

  /// A quarter circle around one corner, reaching the opposite edges.
  quarter,

  /// A half circle standing on one edge.
  half,

  /// A rounded square inside the tile.
  square,

  /// A thick ring.
  ring,

  /// A square standing on one corner.
  diamond,

  /// Two small squares on a diagonal, like two set bits.
  bits;

  /// The shapes that stay clear at small sizes: thin or cut shapes read as
  /// glitches in a bullet or next to a heading.
  static const solid = [circle, square, diamond];
}

/// A square of [size] holding a [shape] in [color], on [background] or on
/// nothing, turned by [turns] quarter turns clockwise.
///
/// Tiles are the building block of the slide look: marks before titles,
/// bullets, the ornament of a heading row and the wall of the title slide.
class Tile extends StatelessWidget {
  /// Creates a tile with [shape] in [color].
  const Tile({
    required this.shape,
    required this.color,
    required this.size,
    this.background,
    this.turns = 0,
    super.key,
  });

  /// The shape on the tile.
  final TileShape shape;

  /// The colour of the shape.
  final Color color;

  /// The width and height of the tile.
  final double size;

  /// The colour behind the shape, or `null` for none.
  final Color? background;

  /// Quarter turns clockwise, which only change asymmetric shapes.
  final int turns;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(size: Size.square(size), painter: _TilePainter(this));
  }

  /// Paints this tile on [canvas] with its top left corner at [origin], for
  /// painters that draw many tiles at once.
  void paint(Canvas canvas, Offset origin) {
    final s = size;
    final square = Offset.zero & Size.square(s);
    canvas
      ..save()
      ..translate(origin.dx, origin.dy);
    if (background case final background?) {
      canvas.drawRect(square, Paint()..color = background);
    }
    canvas
      ..translate(s / 2, s / 2)
      ..rotate(turns * math.pi / 2)
      ..translate(-s / 2, -s / 2);
    final paint = Paint()..color = color;
    switch (shape) {
      case TileShape.circle:
        canvas.drawCircle(Offset(s / 2, s / 2), s / 2, paint);
      case TileShape.quarter:
        canvas.drawArc(
          Rect.fromCircle(center: Offset.zero, radius: s),
          0,
          math.pi / 2,
          true,
          paint,
        );
      case TileShape.half:
        canvas.drawArc(
          Rect.fromCircle(center: Offset(s / 2, s), radius: s / 2),
          math.pi,
          math.pi,
          true,
          paint,
        );
      case TileShape.square:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            square.deflate(s * 0.14),
            Radius.circular(s * 0.16),
          ),
          paint,
        );
      case TileShape.ring:
        canvas.drawCircle(
          Offset(s / 2, s / 2),
          s * 0.34,
          paint
            ..style = PaintingStyle.stroke
            ..strokeWidth = s * 0.16,
        );
      case TileShape.diamond:
        canvas.drawPath(
          Path()
            ..moveTo(s / 2, s * 0.06)
            ..lineTo(s * 0.94, s / 2)
            ..lineTo(s / 2, s * 0.94)
            ..lineTo(s * 0.06, s / 2)
            ..close(),
          paint,
        );
      case TileShape.bits:
        final bit = s * 0.36;
        for (final corner in [
          Offset(s * 0.1, s * 0.1),
          Offset(s * 0.54, s * 0.54),
        ]) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              corner & Size.square(bit),
              Radius.circular(bit * 0.2),
            ),
            paint,
          );
        }
    }
    canvas.restore();
  }
}

class _TilePainter extends CustomPainter {
  _TilePainter(this.tile);

  final Tile tile;

  @override
  void paint(Canvas canvas, Size size) => tile.paint(canvas, Offset.zero);

  @override
  bool shouldRepaint(_TilePainter old) =>
      old.tile.shape != tile.shape ||
      old.tile.color != tile.color ||
      old.tile.background != tile.background ||
      old.tile.turns != tile.turns ||
      old.tile.size != tile.size;
}

/// Picks tiles at random from [colors], always with a shape that stands out
/// from its background.
///
/// The same [random] seed gives the same tiles, so decoration that looks
/// random stays the same on every run.
class TileDealer {
  /// Creates a dealer that picks with [random] from [colors], on [paper].
  TileDealer(this.random, {required this.colors, required this.paper});

  /// The source of randomness; the same seed deals the same tiles.
  final math.Random random;

  /// The colors of backgrounds and shapes.
  final List<Color> colors;

  /// The color behind the tiles, also used for empty tiles and as a shape
  /// color.
  final Color paper;

  /// The lightness gap between a background and its shape, so the shape
  /// never fades into it.
  static const minContrast = 0.22;

  /// A tile of [size] on a [colors] background, or on [paper] with
  /// [emptyChance].
  Tile next(double size, {double emptyChance = 0}) {
    final empty = random.nextDouble() < emptyChance;
    final background = empty ? paper : colors[random.nextInt(colors.length)];
    return Tile(
      shape: TileShape.values[random.nextInt(TileShape.values.length)],
      turns: random.nextInt(4),
      background: background,
      color: contrasting(background),
      size: size,
    );
  }

  /// A color of [colors] or [paper] that stands out on [background].
  Color contrasting(Color background) {
    final lightness = background.computeLuminance();
    final options = [
      for (final color in [...colors, paper])
        if ((color.computeLuminance() - lightness).abs() > minContrast) color,
    ];
    if (options.isEmpty) return paper;
    return options[random.nextInt(options.length)];
  }
}
