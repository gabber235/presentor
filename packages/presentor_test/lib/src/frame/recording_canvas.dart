import "dart:math";
import "dart:typed_data";
import "dart:ui" as ui;

import "package:flutter/rendering.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/src/frame/ink.dart";
import "package:presentor_test/src/frame/shape.dart";

/// A canvas that records the bounds of what a painter draws, following the
/// painter's transforms, clips and layers.
class RecordingCanvas implements InspectingCanvas {
  /// A canvas that starts with [transform], [clip] and [opacity], the way
  /// the object that paints on it stands on the slide.
  RecordingCanvas({
    required Matrix4 transform,
    required Rect clip,
    required double opacity,
    required this.source,
    required this.regions,
    required this.page,
    required this.shapes,
  }) : _state = _CanvasState(transform.clone(), clip, opacity);

  /// The widget or painter that draws, named in every shape.
  final String source;

  /// The [Inspect] regions it paints in, outermost first.
  final List<Shape> regions;

  /// The slide whose page it paints, when it paints a slide's page.
  final int? page;

  /// Where every visible shape is added, from the bottom up.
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
    Path Function()? outline,
  }) {
    final (name, chart) = (_nextName, _nextChart);
    _nextName = null;
    _nextChart = null;
    final alpha = _state.opacity * (paint.shader == null ? paint.color.a : 1);
    if (alpha < invisible) return;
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
        outline: stroked ? null : _within(outline),
      ),
    );
  }

  /// Whether a point of the canvas is in the path [of] gives, drawn here.
  bool Function(Offset)? _within(Path Function()? of) {
    if (of == null) return null;
    final back = Matrix4.tryInvert(_state.transform);
    if (back == null) return null;
    final path = of();
    return (point) => path.contains(MatrixUtils.transformPoint(back, point));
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
  void drawRect(Rect rect, Paint paint) => _record(
    ShapeKind.rect,
    rect,
    paint,
    outline: () => Path()..addRect(rect),
  );

  @override
  void drawRRect(RRect rrect, Paint paint) => _record(
    ShapeKind.roundedRect,
    rrect.outerRect,
    paint,
    outline: () => Path()..addRRect(rrect),
  );

  @override
  void drawDRRect(RRect outer, RRect inner, Paint paint) =>
      _record(ShapeKind.roundedRect, outer.outerRect, paint, area: false);

  @override
  void drawRSuperellipse(ui.RSuperellipse rsuperellipse, Paint paint) =>
      _record(
        ShapeKind.roundedRect,
        rsuperellipse.outerRect,
        paint,
        outline: () => Path()..addRSuperellipse(rsuperellipse),
      );

  @override
  void drawOval(Rect rect, Paint paint) => _record(
    ShapeKind.oval,
    rect,
    paint,
    outline: () => Path()..addOval(rect),
  );

  @override
  void drawCircle(Offset c, double radius, Paint paint) => _record(
    ShapeKind.circle,
    Rect.fromCircle(center: c, radius: radius),
    paint,
    outline: () => Path()..addOval(Rect.fromCircle(center: c, radius: radius)),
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
    outline: () => Path()
      ..moveTo(rect.center.dx, rect.center.dy)
      ..arcTo(rect, startAngle, sweepAngle, false)
      ..close(),
  );

  @override
  void drawPath(Path path, Paint paint) => _record(
    ShapeKind.path,
    path.getBounds(),
    paint,
    outline: () => Path.from(path),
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
          inkIn(
            offset.dx + line.left,
            offset.dx + line.left + line.width,
            offset.dy + line.baseline,
            line.unscaledAscent,
          ),
    ];
    if (lines.isEmpty) {
      _nextName = null;
      return;
    }
    // The colour of painted text is not known, so it counts as opaque.
    _record(
      ShapeKind.text,
      lines.around,
      Paint()..color = const Color(0xFF000000),
      outline: () =>
          lines.fold(Path(), (path, line) => path..addRect(line.body)),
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
