import "package:flutter/rendering.dart";
import "package:presentor/presentor.dart";

/// The ends of a straight line on the canvas and half its width.
typedef LineEnds = ({Offset from, Offset to, double halfWidth});

/// Draws one shape, and nothing else, where it is on the canvas.
typedef DrawAlone = void Function(Canvas canvas);

/// What kind of thing a [Shape] is.
enum ShapeKind {
  /// Text, laid out by a widget or painted by a painter.
  text,

  /// A glyph of an icon font.
  icon,

  /// A filled box of a widget, such as a coloured container or a card.
  box,

  /// A box of a widget with a border and no fill.
  outline,

  /// A picture.
  image,

  /// Painted shapes.
  rect,

  /// A painted rectangle with rounded corners.
  roundedRect,

  /// A painted circle.
  circle,

  /// A painted oval.
  oval,

  /// A painted arc, part of an oval's outline.
  arc,

  /// A painted path of any shape.
  path,

  /// A painted straight line.
  line,

  /// Painted points or a polyline.
  points,

  /// A part of the slide named with [Inspect].
  region,

  /// A box whose content does not fit in it, which Flutter marks with
  /// yellow and black stripes, such as a [Row] too narrow for its text.
  overflow,
}

/// One visible thing on a slide's canvas at one moment: a text, a box, a
/// picture, a painted shape or a named region.
class Shape {
  /// Creates a shape; [drawn] defaults to [bounds].
  const Shape({
    required this.kind,
    required this.bounds,
    required this.source,
    Rect? drawn,
    this.label,
    this.solid = false,
    this.color,
    this.fontSize,
    this.opacity = 1,
    this.regions = const [],
    this.page,
    this.line,
    this.chart,
    this.overflow,
    this.lettersWithoutFont = const [],
    this.letterHeight,
    this.drawAlone,
    this.meant,
  }) : drawn = drawn ?? bounds;

  /// What kind of thing it is.
  final ShapeKind kind;

  /// The letters of this text that none of its fonts has
  /// (`LettersWithoutFont`), each once: for text laid out by a widget, and
  /// for text a painter draws once it says which words they are
  /// ([InspectText.paintWords]).
  final List<String> lettersWithoutFont;

  /// The box on the canvas of the chart this is data of, a series or a
  /// dot on one, as its painter said with [InspectCanvas.inspectAs], or
  /// `null` when it is no data. The data of one chart shares it.
  final Rect? chart;

  /// Where a line runs on the canvas, before the clips around it, as the
  /// straight pieces it is made of in the order it is drawn, each with half
  /// its width: a slanted or curved line covers far less than its
  /// [bounds]. One piece for a straight line; a stroked path, such as the
  /// curve of a chart, follows its curve within a pixel. `null` for every
  /// other shape, such as a fill.
  final List<LineEnds>? line;

  /// Where it is on the canvas, in canvas pixels, cut to the clips around
  /// it. For text, the area its glyphs cover, which is less tall than its
  /// lines.
  final Rect bounds;

  /// Where it is drawn before the clips around it, including the canvas
  /// edges, cut it to [bounds].
  final Rect drawn;

  /// Whether a clip or the canvas edge cuts part of it away.
  bool get isCut =>
      drawn.width - bounds.width > 1 || drawn.height - bounds.height > 1;

  /// What drew it: the painter's type for painted shapes, otherwise the
  /// type of its render object.
  final String source;

  /// The text it shows, or the name it was given with [Inspect] or
  /// [InspectCanvas.inspectAs], or `null` when it has neither.
  final String? label;

  /// Whether it covers its area, such as a fill, a picture or text, as
  /// opposed to a line or an outline that only draws an edge.
  final bool solid;

  /// The colour it is painted with: the colour of its text, or the fill of
  /// a box or a painted shape. `null` when it has no single colour, such as
  /// a picture, a gradient or text that a painter draws.
  final Color? color;

  /// The size its text is drawn at on the canvas, after scaling, for text
  /// laid out by a widget.
  final double? fontSize;

  /// How tall its letters are on the canvas: the [fontSize] of text laid out
  /// by a widget, and close to its size for text a painter draws, which is
  /// not known. `null` for what is no text.
  final double? letterHeight;

  /// Draws it on a canvas of the slide's size, for a check that needs to
  /// know what it draws within its [bounds]. It leaves out the clips and the
  /// opacity around it, and only works while the frame it is of is shown.
  /// `null` when it is a plain fill of its [bounds], or when it cannot be
  /// drawn on its own.
  final DrawAlone? drawAlone;

  /// The overlap its slide says is meant, given with its name.
  final MeantOverlap? meant;

  /// How opaque it is drawn, from 0 to 1, after the opacity of everything
  /// around it.
  final double opacity;

  /// The [Inspect] regions it is in, outermost first: the very regions,
  /// so of several regions with one name, such as a card per copy of a
  /// message, it is in its own.
  final List<Shape> regions;

  /// The names of the [Inspect] regions it is in, outermost first.
  List<String> get within => [for (final region in regions) region.label!];

  /// The slide whose page it is drawn on ([SlidePage.index], counting from
  /// 0), with the actors that page draws in its own paint order, or `null`
  /// when it is on no page: an actor over the pages, or a canvas without
  /// any. While the deck turns from one slide to the next, two pages are
  /// seen at once, and this tells their shapes apart.
  final int? page;

  /// How far the content of an [ShapeKind.overflow] reaches past each edge
  /// of its box, in the box's own pixels, or `null` for any other shape.
  final EdgeInsets? overflow;

  /// Whether it shows text, as text or as an icon.
  bool get isText => kind == ShapeKind.text || kind == ShapeKind.icon;

  /// The shape as JSON, for the `deck` command's report.
  Map<String, Object?> toJson() => {
    "kind": kind.name,
    "label": ?label,
    "bounds": [
      for (final value in [
        bounds.left,
        bounds.top,
        bounds.width,
        bounds.height,
      ])
        double.parse(value.toStringAsFixed(1)),
    ],
    "source": source,
    if (solid) "solid": true,
    if (color case final color?) "color": color.hex,
    if (fontSize case final size?)
      "fontSize": double.parse(size.toStringAsFixed(1)),
    if (opacity < 1) "opacity": double.parse(opacity.toStringAsFixed(2)),
    if (within.isNotEmpty) "within": within,
    "page": ?page,
    if (overflow case final overflow?)
      "overflow": [
        for (final value in [
          overflow.left,
          overflow.top,
          overflow.right,
          overflow.bottom,
        ])
          double.parse(value.toStringAsFixed(1)),
      ],
  };

  @override
  String toString() =>
      "${kind.name}${label == null ? "" : ' "$label"'} at $bounds from $source";
}

/// Everything visible on a slide's canvas at one moment, in paint order.
class Frame {
  /// Creates a frame of [shapes] on a canvas of size [canvas].
  const Frame({required this.canvas, required this.shapes, this.background});

  /// The size of the canvas, which every bound is relative to.
  final Size canvas;

  /// The colour of the fill of the whole canvas, the slide's background,
  /// which [shapes] leaves out, or `null` when there is none.
  final Color? background;

  /// Every visible shape, in paint order, without the background.
  final List<Shape> shapes;

  /// The [Inspect] regions called [name].
  Iterable<Shape> named(String name) => shapes.where(
    (shape) => shape.kind == ShapeKind.region && shape.label == name,
  );

  /// The shapes inside the [Inspect] region called [name].
  Iterable<Shape> within(String name) =>
      shapes.where((shape) => shape.within.contains(name));

  /// The text inside the [Inspect] region called [name], in paint order:
  /// the letters of a [LetterText] whose properties are labelled [name].
  Iterable<Shape> textWithin(String name) =>
      within(name).where((shape) => shape.kind == ShapeKind.text);

  /// The frame as JSON, for the `deck` command's report.
  Map<String, Object?> toJson() => {
    "canvas": [canvas.width, canvas.height],
    if (background case final background?) "background": background.hex,
    "shapes": [for (final shape in shapes) shape.toJson()],
  };
}

extension on Color {
  /// Such as `#ff3366ff`, with its alpha first.
  String get hex => "#${toARGB32().toRadixString(16).padLeft(8, "0")}";
}
