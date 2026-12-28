import "dart:math";
import "dart:ui" as ui;

import "package:flutter/rendering.dart";
import "package:presentor_test/src/frame/shape.dart";

/// Whether two shapes whose boxes meet also meet in what they draw: a box
/// is often far larger than the letters, the leaf or the glow in it.
extension OverlapInk on Shape {
  /// Whether [cover], painted after this text, hides part of its letters.
  Future<bool> isHiddenBy(Shape cover) async {
    final area = bounds.intersect(cover.bounds);
    final (letters, over) = await (_inkIn(area), cover._inkIn(area)).wait;
    var hidden = 0;
    for (var pixel = 0; pixel < letters.length; pixel++) {
      if (letters.isInk(pixel) && over.isSeen(pixel)) hidden++;
    }
    return hidden > _speck;
  }

  /// Whether an edge of [ground], painted before this text, runs through
  /// it, so some of its letters stand on [ground] and others do not. A glow
  /// that fades to nothing has no edge.
  Future<bool> isCrossedBy(Shape ground) async {
    final (letters, under) = await (_inkIn(bounds), ground._inkIn(bounds)).wait;
    var on = 0;
    var off = 0;
    var edge = 0;
    for (var pixel = 0; pixel < letters.length; pixel++) {
      if (under.isEdge(pixel)) edge++;
      if (!letters.isInk(pixel)) continue;
      under.isSeen(pixel) ? on++ : off++;
    }
    return min(on, off) > _speck && edge > _speck;
  }

  /// The pixels of ink too few to notice: a dot a tenth of the letters high
  /// and wide, such as where two letters of a tight word touch.
  double get _speck => pow((letterHeight ?? bounds.height) / 10, 2).toDouble();

  /// What this shape draws in [area] of the canvas, with nothing else drawn.
  /// A shape that does not know how to draw itself fills its [bounds].
  Future<_Ink> _inkIn(Rect area) async {
    final pixels = Rect.fromLTRB(
      area.left.floorToDouble(),
      area.top.floorToDouble(),
      area.right.ceilToDouble(),
      area.bottom.ceilToDouble(),
    );
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..translate(-pixels.left, -pixels.top)
      ..clipRect(bounds);
    switch (drawAlone) {
      case final draw?:
        draw(canvas);
      case null:
        canvas.drawRect(bounds, Paint());
    }
    final picture = recorder.endRecording();
    final (width, height) = (pixels.width.toInt(), pixels.height.toInt());
    final image = await picture.toImage(width, height);
    try {
      final bytes = await image.toByteData();
      return _Ink(bytes!.buffer.asUint8List(), width);
    } finally {
      image.dispose();
      picture.dispose();
    }
  }
}

/// How opaque a shape draws every pixel of an area, from 0 to 255.
class _Ink {
  _Ink(this._rgba, this._width);

  final List<int> _rgba;
  final int _width;

  int get length => _rgba.length ~/ 4;

  int _alpha(int pixel) => _rgba[pixel * 4 + 3];

  /// Whether a letter fills this pixel, more than the soft rim of its lines.
  bool isInk(int pixel) => _alpha(pixel) >= 128;

  /// Whether the shape can be told from what is below it here.
  bool isSeen(int pixel) => _alpha(pixel) >= _step;

  /// Whether the shape starts or ends within two pixels of this one, to the
  /// right or down. Two, since the rim of a shape is drawn soft.
  bool isEdge(int pixel) {
    final (x, right, down) = (pixel % _width, pixel + 2, pixel + 2 * _width);
    final alpha = _alpha(pixel);
    return (x + 2 < _width && (_alpha(right) - alpha).abs() >= _step) ||
        (down < length && (_alpha(down) - alpha).abs() >= _step);
  }

  /// A tenth of full opacity, the least a viewer notices.
  static const _step = 26;
}
