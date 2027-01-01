import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:path_parsing/path_parsing.dart";

/// The colours of the toy theatre: cut card under one lamp.
abstract final class Tint {
  /// The night behind everything.
  static const ink = Color(0xFF101A30);

  /// The darkest card, for what stands in front of the night.
  static const deep = Color(0xFF080F21);

  /// Walls in moonlight.
  static const slate = Color(0xFF233454);

  /// The curtain.
  static const lacquer = Color(0xFFB4353F);

  /// The curtain's folds.
  static const wine = Color(0xFF671C36);

  /// Roofs, leaves and the sea.
  static const sea = Color(0xFF167471);

  /// The crest of a wave.
  static const foam = Color(0xFF75C5AD);

  /// Lamplight and paper.
  static const cream = Color(0xFFFFEDC5);

  /// The moon and every gilt line.
  static const brass = Color(0xFFEFB74D);

  /// The photograph's lamp glow.
  static const glow = Color(0xFFF3C175);

  /// The photograph's shade.
  static const amber = Color(0xFFD3874B);

  /// A flushed cheek.
  static const blush = Color(0xFFCF4E41);
}

/// The talk's type: a bold book serif for names and lines, and its true
/// italic for what is said.
enum Serif {
  /// A name or a line.
  bold(FontWeight.w700, FontStyle.normal, 1.05),

  /// Something said.
  said(FontWeight.w400, FontStyle.italic, 1.12);

  const Serif(this._weight, this._style, this._height);

  final FontWeight _weight;
  final FontStyle _style;
  final double _height;

  /// This face, [size] high.
  TextStyle call(double size, {Color color = Tint.cream}) => TextStyle(
    fontFamily: "MothSerif",
    package: "moon_thief",
    fontWeight: _weight,
    fontStyle: _style,
    fontSize: size,
    height: _height,
    color: color,
  );
}

extension PageShape on Size {
  /// Whether the page stands upright, as on a phone.
  bool get upright => height > width;

  /// How large one unit of the art is drawn: the art is designed on a wide
  /// page of 1920 by 1080 units, and on an upright one 1080 units wide.
  double get unit =>
      upright ? width / 1080 : math.min(width / 1920, height / 1080);
}

final _cuts = <String, Path>{};

/// The shape [data] describes, in the notation of an SVG path.
Path cut(String data) => _cuts[data] ??= (_Scissors()..follow(data)).path;

class _Scissors extends PathProxy {
  final path = Path();

  void follow(String data) => writeSvgPathDataToPath(data, this);

  @override
  void close() => path.close();

  @override
  void cubicTo(
    double x1,
    double y1,
    double x2,
    double y2,
    double x3,
    double y3,
  ) => path.cubicTo(x1, y1, x2, y2, x3, y3);

  @override
  void lineTo(double x, double y) => path.lineTo(x, y);

  @override
  void moveTo(double x, double y) => path.moveTo(x, y);
}

const _spark =
    "M0 -1Q.06 -.05 .74 0Q.06 .06 0 1Q-.06 .06 -.74 0Q-.06 -.06 0 -1";

extension CutCard on Canvas {
  /// Fills the shape [data] with [color].
  void card(String data, Color color) =>
      drawPath(cut(data), Paint()..color = color);

  /// Draws the line [data] in [color], [width] wide.
  void thread(String data, Color color, double width) => drawPath(
    cut(data),
    Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width,
  );

  /// Fills an oval around [center].
  void disc(Offset center, double radius, Color color, {double? tall}) =>
      drawOval(
        Rect.fromCenter(
          center: center,
          width: radius * 2,
          height: (tall ?? radius) * 2,
        ),
        Paint()..color = color,
      );

  /// Draws the edge of a circle around [center].
  void ring(Offset center, double radius, Color color, double width) =>
      drawCircle(
        center,
        radius,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = width,
      );

  /// Fills a box.
  void slab(
    double left,
    double top,
    double width,
    double height,
    Color color,
  ) =>
      drawRect(Rect.fromLTWH(left, top, width, height), Paint()..color = color);

  /// The house's four point star, [size] from its middle to a long tip.
  void spark(Offset at, double size, Color color, {double turn = 0}) =>
      placed(at, scale: size, turn: turn, () => card(_spark, color));

  /// Draws [paint] moved to [at], turned by [turn] radians and scaled.
  void placed(
    Offset at,
    VoidCallback paint, {
    double turn = 0,
    double scale = 1,
    bool flipped = false,
  }) {
    save();
    translate(at.dx, at.dy);
    if (turn != 0) rotate(turn);
    if (scale != 1 || flipped) this.scale(flipped ? -scale : scale, scale);
    paint();
    restore();
  }

  /// Draws [paint] and its mirror image across the vertical axis.
  void mirrored(VoidCallback paint) {
    paint();
    placed(Offset.zero, paint, flipped: true);
  }
}

/// Degrees as radians.
extension Degrees on num {
  double get degrees => this * math.pi / 180;
}

/// A drawing made in [design] units, shown as large as fits its box and
/// centred in it. What it draws may reach outside the box.
class Cutout extends StatelessWidget {
  const Cutout({
    required this.design,
    required this.paint,
    this.state,
    this.align = Alignment.center,
    this.cover = false,
    super.key,
  });

  /// The part of the drawing the box frames.
  final Rect design;

  /// Draws in design units.
  final void Function(Canvas canvas) paint;

  /// What the drawing depends on: it is drawn again when this changes.
  final Object? state;

  /// Where the drawing sits when the box has another shape.
  final Alignment align;

  /// Whether the drawing fills the box, cut by its edges, where it would
  /// otherwise fit inside it.
  final bool cover;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: CustomPaint(
      painter: _CutoutPainter(design, paint, state, align, cover),
      size: Size.infinite,
    ),
  );
}

class _CutoutPainter extends CustomPainter {
  const _CutoutPainter(
    this.design,
    this.paintDesign,
    this.state,
    this.align,
    this.cover,
  );

  final Rect design;
  final void Function(Canvas canvas) paintDesign;
  final Object? state;
  final Alignment align;
  final bool cover;

  @override
  void paint(Canvas canvas, Size size) {
    final across = size.width / design.width;
    final down = size.height / design.height;
    final scale = cover ? math.max(across, down) : math.min(across, down);
    final spare = Size(
      size.width - design.width * scale,
      size.height - design.height * scale,
    );
    final origin = align.alongSize(spare);
    canvas
      ..save()
      ..translate(origin.dx, origin.dy)
      ..scale(scale)
      ..translate(-design.left, -design.top);
    paintDesign(canvas);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CutoutPainter old) =>
      old.state != state || old.design != design || old.cover != cover;
}
