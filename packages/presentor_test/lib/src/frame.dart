import "dart:math";
import "dart:typed_data";
import "dart:ui" as ui;

import "package:flutter/rendering.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/src/take.dart";

/// The ends of a straight line on the canvas and half its width.
typedef LineEnds = ({Offset from, Offset to, double halfWidth});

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
  }) : drawn = drawn ?? bounds;

  /// What kind of thing it is.
  final ShapeKind kind;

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

/// What is visible on the canvas of a take.
extension TakeFrames on Take {
  /// Everything visible on the canvas at the moment shown now.
  ///
  /// Walks what the slide laid out: text, filled and bordered boxes,
  /// pictures and [Inspect] regions, and replays every [CustomPainter] on a
  /// canvas that records what it draws. Content that is fully transparent,
  /// offstage or clipped away is left out.
  Frame frame() {
    final root = canvas;
    final walk = _FrameWalk(root)
      ..visit(
        root,
        opacity: 1,
        clip: Offset.zero & root.size,
        regions: const [],
        page: null,
      );
    return Frame(
      canvas: root.size,
      shapes: walk.shapes,
      background: walk.background,
    );
  }
}

/// Where the letters of a [LetterText] stand in a take.
extension TakeLetters on Take {
  /// Where the first letter of the [LetterText] whose properties are
  /// labelled [label] stands now: the top left of its first piece.
  Offset firstLetter(String label) =>
      frame().textWithin(label).first.bounds.topLeft;

  /// Where the first letter of [label] stands at [typing], while the text
  /// is typed, and at [typed], once it is typed out, in [stage]: the two
  /// are the same when the text is typed where it ends.
  Future<({Offset typing, Offset typed})> firstLetterWhileTyped(
    String label, {
    required int stage,
    required Duration typing,
    required Duration typed,
  }) async {
    await seek(stage: stage, time: typing);
    final during = firstLetter(label);
    await seek(stage: stage, time: typed);
    return (typing: during, typed: firstLetter(label));
  }
}

/// Opacity below which a shape counts as invisible.
const _invisible = 0.02;

class _FrameWalk {
  _FrameWalk(this.root);

  final RenderBox root;
  final shapes = <Shape>[];

  /// The colour of the topmost fill of the whole canvas so far.
  Color? background;

  void visit(
    RenderObject object, {
    required double opacity,
    required Rect clip,
    required List<Shape> regions,
    required int? page,
  }) {
    if (object is RenderOffstage && object.offstage) return;
    final alpha = opacity * _ownOpacity(object);
    if (alpha < _invisible) return;
    // The room of a slot draws nothing of its own, and the view it lays
    // out to measure is never painted. It draws the actors that stand in
    // it in the page's paint order, right here in the picture, as faded
    // and cut as the page around it; every other actor is drawn by its
    // world, and seen there.
    if (object is RenderSlotBox) {
      object.visitPainted(
        (view, presence) => visit(
          view,
          opacity: alpha * presence,
          clip: clip,
          regions: regions,
          page: page,
        ),
      );
      return;
    }
    var inside = regions;
    var bounds = clip;

    if (object is RenderBox && object.hasSize) {
      final transform = object.getTransformTo(root);
      Rect onCanvas(Rect local) => MatrixUtils.transformRect(transform, local);
      final box = onCanvas(Offset.zero & object.size);

      if (object.clips) bounds = bounds.intersect(box);
      if (bounds.isEmpty) return;

      /// Adds the shape of [kind] at [rect] to the frame when it is seen,
      /// and returns it either way.
      Shape add(
        ShapeKind kind,
        Rect rect, {
        String? label,
        bool solid = false,
        Color? color,
        double? fontSize,
        EdgeInsets? overflow,
      }) {
        final cut = rect.intersect(bounds);
        final shape = Shape(
          kind: kind,
          bounds: cut,
          drawn: rect,
          source: object.runtimeType.toString(),
          label: label,
          solid: solid,
          color: color,
          fontSize: fontSize,
          opacity: alpha,
          regions: inside,
          page: page,
          overflow: overflow,
        );
        if (cut.width <= 0 || cut.height <= 0) return shape;
        // A fill of the whole canvas is the slide's background; a see
        // through one, such as a layer that dims the slide, tints the
        // background below it.
        if (solid &&
            color != null &&
            kind == ShapeKind.box &&
            cut == Offset.zero & root.size) {
          final seen = color.withValues(alpha: color.a * alpha);
          if (seen.a >= 1) {
            background = seen;
            return shape;
          }
          if (background case final below?) {
            background = Color.alphaBlend(seen, below);
            return shape;
          }
        }
        shapes.add(shape);
        return shape;
      }

      switch (object) {
        case RenderLiveStandIn(:final label):
          add(ShapeKind.image, box, label: label, solid: true);
        case RenderInspect(:final name):
          inside = [...regions, add(ShapeKind.region, box, label: name)];
        case RenderParagraph():
          final text = object.text.toPlainText();
          final local = object.inkBounds;
          if (text.trim().isNotEmpty && local != null) {
            final scale = transform.getMaxScaleOnAxis();
            add(
              _isIcon(text) ? ShapeKind.icon : ShapeKind.text,
              onCanvas(local),
              label: text,
              solid: true,
              color: object.text.styled((style) => style.color),
              fontSize: switch (object.fontSize) {
                final size? => size * scale,
                null => null,
              },
            );
          }
        case RenderDecoratedBox(:final BoxDecoration decoration):
          final plain = decoration.gradient == null && decoration.image == null;
          final filled = (decoration.color?.a ?? 0) > _invisible || !plain;
          if (filled) {
            add(
              ShapeKind.box,
              box,
              solid: true,
              color: plain ? decoration.color : null,
            );
          } else if (decoration.border != null) {
            add(ShapeKind.outline, box);
          }
        case RenderDecoratedBox(:final ShapeDecoration decoration):
          final plain = decoration.gradient == null && decoration.image == null;
          final filled = (decoration.color?.a ?? 0) > _invisible || !plain;
          if (filled) {
            add(
              ShapeKind.box,
              box,
              solid: true,
              color: plain ? decoration.color : null,
            );
          } else if (decoration.shape case OutlinedBorder(
            :final side,
          ) when side.style != BorderStyle.none) {
            add(ShapeKind.outline, box);
          }
        case RenderImage(:final image?):
          if (image.width > 0) add(ShapeKind.image, box, solid: true);
        case RenderPhysicalModel(:final color) ||
            RenderPhysicalShape(:final color):
          if (color.a > _invisible) {
            add(ShapeKind.box, box, solid: true, color: color);
          }
        case RenderCustomPaint():
          for (final painter in [object.painter, object.foregroundPainter]) {
            if (painter == null) continue;
            final recorder = _RecordingCanvas(
              transform: transform,
              clip: bounds,
              opacity: alpha,
              source: painter.runtimeType.toString(),
              regions: inside,
              page: page,
              shapes: shapes,
            );
            painter.paint(recorder, object.size);
          }
        case ShapePainting():
          object.paintShapes(
            _RecordingCanvas(
              transform: transform,
              clip: bounds,
              opacity: alpha,
              source: object.runtimeType.toString(),
              regions: inside,
              page: page,
              shapes: shapes,
            ),
          );
        case DebugOverflowIndicatorMixin():
          if (object.overflow case final overflow?) {
            add(ShapeKind.overflow, box, overflow: overflow);
          }
        default:
          // Flutter keeps the render object of ColoredBox, which Container
          // uses for its colour, private, so it is found by its type name.
          if (object.runtimeType.toString() == "_RenderColoredBox") {
            final color = (object as dynamic).color as Color;
            if (color.a > _invisible) {
              add(ShapeKind.box, box, solid: true, color: color);
            }
          }
      }
    }

    // What a stand-in for live content draws is never seen live.
    if (object is RenderLiveStandIn) return;
    // A world paints only the actors that show, each as present as it is.
    // What the page of a slide draws is on that page; every other actor
    // stands over the pages, on none of them.
    if (object is RenderWorld) {
      object.visitPainted(
        (view, presence) => visit(
          view,
          opacity: alpha * presence,
          clip: bounds,
          regions: inside,
          page: switch (view.parentData) {
            WorldParentData(actor: SlidePage(:final index)) => index,
            _ => null,
          },
        ),
      );
      return;
    }
    // A parent may leave children out, such as an indexed stack that paints
    // only the child it shows, and cut each child to a part of its own, such
    // as a wipe between two pages.
    object.visitChildren((child) {
      if (!object.paintsChild(child)) return;
      final cut = object.describeApproximatePaintClip(child);
      final clip = switch (cut) {
        final cut? when object is RenderBox && object.hasSize =>
          bounds.intersect(
            MatrixUtils.transformRect(object.getTransformTo(root), cut),
          ),
        _ => bounds,
      };
      if (clip.isEmpty) return;
      visit(child, opacity: alpha, clip: clip, regions: inside, page: page);
    });
  }

  static double _ownOpacity(RenderObject object) => switch (object) {
    RenderOpacity(:final opacity) => opacity,
    RenderAnimatedOpacity(:final opacity) => opacity.value,
    // A wash covers what the box draws with the page: it shows as far as
    // the wash leaves it.
    RenderWashed(:final wash) => 1 - wash.clamp(0.0, 1.0),
    _ => 1,
  };

  /// Whether [text] is a single glyph of an icon font, which use the
  /// private use area of Unicode.
  static bool _isIcon(String text) {
    final runes = text.runes.toList();
    return runes.length == 1 &&
        runes.single >= 0xE000 &&
        runes.single <= 0xF8FF;
  }
}

extension on RenderBox {
  /// Whether it cuts what its children paint to its own box, the way it
  /// paints itself.
  bool get clips => switch (this) {
    RenderClipRect(:final clipBehavior) ||
    RenderClipRRect(:final clipBehavior) ||
    RenderClipOval(:final clipBehavior) ||
    RenderClipPath(:final clipBehavior) ||
    RenderClipRSuperellipse(:final clipBehavior) ||
    RenderPhysicalModel(:final clipBehavior) ||
    RenderPhysicalShape(:final clipBehavior) ||
    RenderFlow(:final clipBehavior) ||
    // A viewport clips only once its content overflows it, and what it
    // would cut is scrolled out of it, so it counts as always clipping.
    RenderViewportBase(:final clipBehavior) ||
    RenderListWheelViewport(:final clipBehavior) => clipBehavior != Clip.none,
    // These clip only once what is in them overflows them.
    RenderFlex(:final clipBehavior, :final direction) =>
      clipBehavior != Clip.none && _overflows(along: direction),
    RenderStack(:final clipBehavior) ||
    RenderWrap(:final clipBehavior) ||
    RenderFittedBox(:final clipBehavior) ||
    RenderAnimatedSize(:final clipBehavior) ||
    RenderConstraintsTransformBox(
      :final clipBehavior,
    ) => clipBehavior != Clip.none && _overflows(),
    _ => false,
  };

  /// Whether a child reaches outside this box, [along] one axis only when
  /// given, as a [RenderFlex] counts only its main axis.
  bool _overflows({Axis? along}) {
    final reach = _reach(along: along);
    return [
      reach.left,
      reach.top,
      reach.right,
      reach.bottom,
    ].any((side) => side > 0.5);
  }

  /// How far its children reach past each edge of this box, [along] one
  /// axis only when given.
  EdgeInsets _reach({Axis? along}) {
    final horizontal = along != Axis.vertical;
    final vertical = along != Axis.horizontal;
    var reach = EdgeInsets.zero;
    visitChildren((child) {
      if (child is! RenderBox || !child.hasSize) return;
      final rect = MatrixUtils.transformRect(
        child.getTransformTo(this),
        Offset.zero & child.size,
      );
      reach = EdgeInsets.fromLTRB(
        horizontal ? max(reach.left, -rect.left) : 0,
        vertical ? max(reach.top, -rect.top) : 0,
        horizontal ? max(reach.right, rect.right - size.width) : 0,
        vertical ? max(reach.bottom, rect.bottom - size.height) : 0,
      );
    });
    return reach;
  }

  /// How far its content reaches past each edge of its box where Flutter
  /// marks it as overflowing with yellow and black stripes
  /// ([DebugOverflowIndicatorMixin]), or `null` when it does not.
  ///
  /// Whether it overflows is Flutter's own judgement, which it shows in
  /// [toStringShort] outside release builds; how far is measured from the
  /// children, along the main axis only for a [RenderFlex], as Flutter
  /// counts it. A [RenderConstraintsTransformBox] marks an overflow only
  /// when it does not clip it.
  EdgeInsets? get overflow {
    if (this is! DebugOverflowIndicatorMixin) return null;
    if (this case RenderConstraintsTransformBox(
      :final clipBehavior,
    ) when clipBehavior != Clip.none) {
      return null;
    }
    if (!toStringShort().endsWith(" OVERFLOWING")) return null;
    return _reach(
      along: switch (this) {
        RenderFlex(:final direction) => direction,
        _ => null,
      },
    );
  }
}

extension on RenderParagraph {
  /// The size of its text before the canvas scales it.
  double? get fontSize => switch (text.styled((style) => style.fontSize)) {
    final size? => textScaler.scale(size),
    null => null,
  };

  /// The area the glyphs of its text cover, in its own coordinates: each
  /// line's width, and from its baseline as high and low as glyphs reach.
  ///
  /// White space is left out of the width: the space a line wraps at hangs
  /// past the paragraph, but shows nothing there.
  Rect? get inkBounds {
    final boxes = [
      for (final word in RegExp(r"\S+").allMatches(text.toPlainText()))
        ...getBoxesForSelection(
          TextSelection(baseOffset: word.start, extentOffset: word.end),
        ),
    ].map((box) => box.toRect()).toList();
    if (boxes.isEmpty) return null;
    final lines = boxes.reduce((all, box) => all.expandToInclude(box));
    final em = fontSize;
    final baseline = getDryBaseline(constraints, TextBaseline.alphabetic);
    if (em == null || baseline == null) return lines;
    // Every line sits as far below the top of its box as the first.
    final drop = baseline - boxes.first.top;
    return boxes
        .map((box) => _ink(box.left, box.right, box.top + drop, em))
        .reduce((all, line) => all.expandToInclude(line));
  }
}

extension on InlineSpan {
  /// The first [value] the styles of this span and the spans in it give.
  T? styled<T>(T? Function(TextStyle style) value) {
    if (style case final style? when value(style) != null) return value(style);
    T? found;
    visitDirectChildren((child) {
      found = child.styled(value);
      return found == null;
    });
    return found;
  }
}

extension on Color {
  /// Such as `#ff3366ff`, with its alpha first.
  String get hex => "#${toARGB32().toRadixString(16).padLeft(8, "0")}";
}

/// Where the glyphs of a line of text whose letters are [em] tall are:
/// capitals and ascenders reach three quarters of it above the [baseline],
/// descenders a quarter below it.
Rect _ink(double left, double right, double baseline, double em) =>
    Rect.fromLTRB(left, baseline - em * 0.75, right, baseline + em * 0.25);

/// The bounds of the arc of [oval] from [start] through [sweep] radians,
/// with its centre when [withCentre], which a pie slice reaches.
Rect _arcBounds(Rect oval, double start, double sweep, bool withCentre) {
  if (sweep.abs() >= 2 * pi) return oval;
  Offset at(double angle) =>
      oval.center +
      Offset(cos(angle) * oval.width / 2, sin(angle) * oval.height / 2);
  final (from, to) = sweep >= 0
      ? (start, start + sweep)
      : (start + sweep, start);
  final points = [
    at(from),
    at(to),
    if (withCentre) oval.center,
    // The arc reaches the side of the oval at every quarter turn it passes.
    for (var turn = (from / (pi / 2)).ceil(); turn * pi / 2 <= to; turn++)
      at(turn * pi / 2),
  ];
  return points
      .map((point) => Rect.fromPoints(point, point))
      .reduce((all, point) => all.expandToInclude(point));
}

/// A canvas that records the bounds of what a painter draws, following the
/// painter's transforms, clips and layers.
class _RecordingCanvas implements InspectingCanvas {
  _RecordingCanvas({
    required Matrix4 transform,
    required Rect clip,
    required double opacity,
    required this.source,
    required this.regions,
    required this.page,
    required this.shapes,
  }) : _state = _CanvasState(transform.clone(), clip, opacity);

  final String source;
  final List<Shape> regions;
  final int? page;
  final List<Shape> shapes;

  _CanvasState _state;
  final _saved = <_CanvasState>[];
  String? _nextName;
  Rect? _nextChart;

  @override
  void nameNext(String name, {Rect? chart}) {
    _nextName = name;
    _nextChart = chart == null
        ? null
        : MatrixUtils.transformRect(_state.transform, chart);
  }

  void _record(
    ShapeKind kind,
    Rect local,
    Paint paint, {
    bool area = true,
    List<LineEnds>? line,
  }) {
    final (name, chart) = (_nextName, _nextChart);
    _nextName = null;
    _nextChart = null;
    final alpha = _state.opacity * (paint.shader == null ? paint.color.a : 1);
    if (alpha < _invisible) return;
    final stroked = paint.style == PaintingStyle.stroke || !area;
    // A stroke of width 0 is a hairline, drawn one pixel wide.
    final onCanvas = MatrixUtils.transformRect(
      _state.transform,
      stroked ? local.inflate(max(paint.strokeWidth, 1) / 2) : local,
    );
    final bounds = onCanvas.intersect(_state.clip);
    if (bounds.width <= 0 || bounds.height <= 0) return;
    shapes.add(
      Shape(
        kind: kind,
        bounds: bounds,
        drawn: onCanvas,
        source: source,
        label: name,
        solid: !stroked,
        // A shader paints many colours; painted text hides its colour.
        color: paint.shader != null || kind == ShapeKind.text
            ? null
            : paint.color,
        opacity: alpha,
        regions: regions,
        page: page,
        line: line,
        chart: chart,
      ),
    );
  }

  @override
  void save() => _saved.add(_state.copy());

  @override
  void saveLayer(Rect? bounds, Paint paint) {
    save();
    _state.opacity *= paint.color.a;
  }

  @override
  void restore() {
    if (_saved.isNotEmpty) _state = _saved.removeLast();
  }

  @override
  void restoreToCount(int count) {
    while (_saved.length >= count && _saved.isNotEmpty) {
      restore();
    }
  }

  @override
  int getSaveCount() => _saved.length + 1;

  @override
  void translate(double dx, double dy) =>
      _state.transform.translateByDouble(dx, dy, 0, 1);

  @override
  void scale(double sx, [double? sy]) =>
      _state.transform.scaleByDouble(sx, sy ?? sx, 1, 1);

  @override
  void rotate(double radians) => _state.transform.rotateZ(radians);

  @override
  void skew(double sx, double sy) =>
      _state.transform.multiply(Matrix4.skew(sx, sy));

  @override
  void transform(Float64List matrix4) =>
      _state.transform.multiply(Matrix4.fromFloat64List(matrix4));

  @override
  Float64List getTransform() => Float64List.fromList(_state.transform.storage);

  void _clipTo(Rect local) {
    _state.clip = _state.clip.intersect(
      MatrixUtils.transformRect(_state.transform, local),
    );
  }

  @override
  void clipRect(
    Rect rect, {
    ui.ClipOp clipOp = ui.ClipOp.intersect,
    bool doAntiAlias = true,
  }) {
    if (clipOp == ui.ClipOp.intersect) _clipTo(rect);
  }

  @override
  void clipRRect(RRect rrect, {bool doAntiAlias = true}) =>
      _clipTo(rrect.outerRect);

  @override
  void clipRSuperellipse(
    ui.RSuperellipse rsuperellipse, {
    bool doAntiAlias = true,
  }) => _clipTo(rsuperellipse.outerRect);

  @override
  void clipPath(Path path, {bool doAntiAlias = true}) =>
      _clipTo(path.getBounds());

  @override
  Rect getLocalClipBounds() {
    final inverse = Matrix4.tryInvert(_state.transform);
    if (inverse == null) return Rect.zero;
    return MatrixUtils.transformRect(inverse, _state.clip);
  }

  @override
  Rect getDestinationClipBounds() => _state.clip;

  @override
  void drawColor(Color color, BlendMode blendMode) {}

  @override
  void drawPaint(Paint paint) {}

  @override
  void drawLine(Offset p1, Offset p2, Paint paint) => _record(
    ShapeKind.line,
    Rect.fromPoints(p1, p2),
    paint,
    area: false,
    line: [
      (
        from: MatrixUtils.transformPoint(_state.transform, p1),
        to: MatrixUtils.transformPoint(_state.transform, p2),
        halfWidth: _halfWidth(paint),
      ),
    ],
  );

  /// Half the width of a stroke of [paint] on the canvas. A stroke of
  /// width 0 is a hairline, drawn one pixel wide.
  double _halfWidth(Paint paint) =>
      max(paint.strokeWidth, 1) / 2 * _state.transform.getMaxScaleOnAxis();

  /// The straight pieces a stroke of [path] runs along on the canvas, a
  /// point every [_curveStep] pixels of its length, so a curve is followed
  /// within a pixel.
  List<LineEnds> _pieces(Path path, Paint paint) {
    final halfWidth = _halfWidth(paint);
    final pieces = <LineEnds>[];
    for (final contour in path.computeMetrics()) {
      if (contour.length == 0) continue;
      Offset at(double along) => MatrixUtils.transformPoint(
        _state.transform,
        contour.getTangentForOffset(along)!.position,
      );
      var from = at(0);
      for (var along = 0.0; along < contour.length;) {
        along = min(along + _curveStep, contour.length);
        final to = at(along);
        pieces.add((from: from, to: to, halfWidth: halfWidth));
        from = to;
      }
    }
    return pieces;
  }

  /// How far apart, along a path, [_pieces] takes its points.
  static const _curveStep = 2.0;

  @override
  void drawRect(Rect rect, Paint paint) => _record(ShapeKind.rect, rect, paint);

  @override
  void drawRRect(RRect rrect, Paint paint) =>
      _record(ShapeKind.roundedRect, rrect.outerRect, paint);

  @override
  void drawDRRect(RRect outer, RRect inner, Paint paint) =>
      _record(ShapeKind.roundedRect, outer.outerRect, paint, area: false);

  @override
  void drawRSuperellipse(ui.RSuperellipse rsuperellipse, Paint paint) =>
      _record(ShapeKind.roundedRect, rsuperellipse.outerRect, paint);

  @override
  void drawOval(Rect rect, Paint paint) => _record(ShapeKind.oval, rect, paint);

  @override
  void drawCircle(Offset c, double radius, Paint paint) => _record(
    ShapeKind.circle,
    Rect.fromCircle(center: c, radius: radius),
    paint,
  );

  @override
  void drawArc(
    Rect rect,
    double startAngle,
    double sweepAngle,
    bool useCenter,
    Paint paint,
  ) => _record(
    ShapeKind.arc,
    _arcBounds(rect, startAngle, sweepAngle, useCenter),
    paint,
    area: useCenter,
  );

  @override
  void drawPath(Path path, Paint paint) => _record(
    ShapeKind.path,
    path.getBounds(),
    paint,
    line: switch (paint.style) {
      PaintingStyle.stroke => switch (_pieces(path, paint)) {
        final pieces when pieces.isNotEmpty => pieces,
        _ => null,
      },
      PaintingStyle.fill => null,
    },
  );

  @override
  void drawImage(ui.Image image, Offset offset, Paint paint) => _record(
    ShapeKind.image,
    offset & Size(image.width.toDouble(), image.height.toDouble()),
    paint,
  );

  @override
  void drawImageRect(ui.Image image, Rect src, Rect dst, Paint paint) =>
      _record(ShapeKind.image, dst, paint);

  @override
  void drawImageNine(ui.Image image, Rect center, Rect dst, Paint paint) =>
      _record(ShapeKind.image, dst, paint);

  @override
  void drawPicture(ui.Picture picture) {}

  @override
  void drawParagraph(ui.Paragraph paragraph, Offset offset) {
    // Lines know where they start, which aligned text moves away from the
    // left edge, and an empty paragraph has none. The em of painted text
    // is not known, so its font's ascent, which is close to it, stands in.
    final lines = [
      for (final line in paragraph.computeLineMetrics())
        if (line.width > 0)
          _ink(
            line.left,
            line.left + line.width,
            line.baseline,
            line.unscaledAscent,
          ).shift(offset),
    ];
    if (lines.isEmpty) {
      _nextName = null;
      return;
    }
    // The colour of painted text is not known, so it counts as opaque.
    _record(
      ShapeKind.text,
      lines.reduce((all, line) => all.expandToInclude(line)),
      Paint()..color = const Color(0xFF000000),
    );
  }

  @override
  void drawPoints(ui.PointMode pointMode, List<Offset> points, Paint paint) {
    if (points.isEmpty) return;
    var bounds = Rect.fromPoints(points.first, points.first);
    for (final point in points) {
      bounds = bounds.expandToInclude(Rect.fromPoints(point, point));
    }
    _record(ShapeKind.points, bounds, paint, area: false);
  }

  @override
  void drawRawPoints(ui.PointMode pointMode, Float32List points, Paint paint) =>
      drawPoints(pointMode, [
        for (var index = 0; index + 1 < points.length; index += 2)
          Offset(points[index], points[index + 1]),
      ], paint);

  @override
  void drawVertices(ui.Vertices vertices, BlendMode blendMode, Paint paint) {}

  @override
  void drawAtlas(
    ui.Image atlas,
    List<RSTransform> transforms,
    List<Rect> rects,
    List<Color>? colors,
    BlendMode? blendMode,
    Rect? cullRect,
    Paint paint,
  ) {}

  @override
  void drawRawAtlas(
    ui.Image atlas,
    Float32List rstTransforms,
    Float32List rects,
    Int32List? colors,
    BlendMode? blendMode,
    Rect? cullRect,
    Paint paint,
  ) {}

  @override
  void drawShadow(
    Path path,
    Color color,
    double elevation,
    bool transparentOccluder,
  ) {}
}

class _CanvasState {
  _CanvasState(this.transform, this.clip, this.opacity);

  final Matrix4 transform;
  Rect clip;
  double opacity;

  _CanvasState copy() => _CanvasState(transform.clone(), clip, opacity);
}
