import "dart:math" as math;

import "package:flutter/rendering.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// Shows [child] as large as fits its room: a few words fill the room, and
/// the more there is the smaller it is drawn, so nothing is cut off and
/// nothing stands small in a corner.
///
/// The child is laid out again at every size tried, so its lines break
/// where they would at that size, and everything in it (text, gaps, marks)
/// keeps its proportions. A size at which a word would have to break in
/// the middle does not fit. The child is never drawn larger than [largest]
/// times its own size.
///
/// A child that is as large as it may be and still leaves room below it
/// is laid out up to [stretch] times as high as it needs, so a column
/// that spreads its children (`MainAxisAlignment.spaceBetween`) opens up
/// over the room instead of standing as a small block in it.
///
/// The room is the most the parent allows, so give it a bounded one, such
/// as an [Expanded] or a [SizedBox]. The child stands in it by
/// [alignment]. Without a bounded room the child is shown at its own size.
/// The child is tried at widths narrower than it needs, so it has to be
/// able to get narrower: text that wraps, or a row with an [Expanded]. For
/// one line that never wraps use a `FittedBox`. The child cannot hold a
/// `LayoutBuilder`, which has no size to ask for.
///
/// ```dart
/// Expanded(
///   child: SlideFit(child: Text("One statement", style: tokens.display)),
/// );
/// ```
class SlideFit extends SingleChildRenderObjectWidget {
  /// Shows [child] as large as fits, up to [largest] times its own size.
  const SlideFit({
    required Widget super.child,
    this.largest = 2,
    this.stretch = 1,
    this.alignment = Alignment.topLeft,
    super.key,
  }) : assert(largest > 0, "largest must be more than 0"),
       assert(stretch >= 1, "stretch must be at least 1");

  /// The most the child is enlarged.
  final double largest;

  /// How many times as high as it needs the child is laid out at most,
  /// when the room has that height to spare.
  final double stretch;

  /// Where the child stands in the room it does not fill.
  final Alignment alignment;

  @override
  RenderSlideFit createRenderObject(BuildContext context) =>
      RenderSlideFit(largest: largest, stretch: stretch, alignment: alignment);

  @override
  void updateRenderObject(BuildContext context, RenderSlideFit renderObject) {
    renderObject
      ..largest = largest
      ..stretch = stretch
      ..alignment = alignment;
  }
}

/// See [SlideFit].
class RenderSlideFit extends RenderProxyBox {
  /// Creates the render object of a [SlideFit].
  RenderSlideFit({
    required double largest,
    required Alignment alignment,
    double stretch = 1,
  }) : _largest = largest,
       _stretch = stretch,
       _alignment = alignment;

  /// Each size tried is this share of the one before.
  static const step = 0.92;

  /// The smallest size tried, below which the child may overflow.
  static const smallest = 0.1;

  /// The most the child is enlarged.
  double get largest => _largest;
  double _largest;
  set largest(double value) {
    if (value == _largest) return;
    _largest = value;
    markNeedsLayout();
  }

  /// How many times as high as it needs the child is laid out at most.
  double get stretch => _stretch;
  double _stretch;
  set stretch(double value) {
    if (value == _stretch) return;
    _stretch = value;
    markNeedsLayout();
  }

  /// Where the child stands in the room it does not fill.
  Alignment get alignment => _alignment;
  Alignment _alignment;
  set alignment(Alignment value) {
    if (value == _alignment) return;
    _alignment = value;
    markNeedsLayout();
  }

  /// How much larger than its own size the child is drawn.
  double get scale => _scale;
  double _scale = 1;

  Offset _origin = Offset.zero;

  /// How many steps down from the largest size the child was last drawn.
  int _steps = 0;

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      constraints.biggest.isFinite ? constraints.biggest : constraints.smallest;

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    final room = constraints.biggest;
    if (!room.width.isFinite || !room.height.isFinite) {
      child.layout(constraints.loosen(), parentUsesSize: true);
      _scale = 1;
      _origin = Offset.zero;
      size = constraints.constrain(child.size);
      return;
    }
    final unbreakable = child.getMinIntrinsicWidth(double.infinity);
    final cap = unbreakable > 0
        ? math.min(largest, room.width / unbreakable)
        : largest;
    double at(int steps) => cap * math.pow(step, steps);
    bool fits(int steps) {
      final scale = at(steps);
      child.layout(
        BoxConstraints(maxWidth: room.width / scale),
        parentUsesSize: true,
      );
      return child.size.height * scale <= room.height + 0.5 &&
          child.size.width * scale <= room.width + 0.5;
    }

    // A layout that changes a little, such as text being typed, most often
    // fits at the size it had, so that size is tried first.
    var steps = _steps;
    if (!fits(steps)) {
      while (at(steps) > smallest && !fits(++steps)) {}
    } else {
      while (steps > 0 && fits(steps - 1)) {
        steps--;
      }
      fits(steps);
    }
    _steps = steps;
    final scale = at(steps);
    _scale = scale;
    final stretched = math.min(
      room.height / scale,
      child.size.height * stretch,
    );
    if (stretched > child.size.height) {
      child.layout(
        BoxConstraints(maxWidth: room.width / scale, minHeight: stretched),
        parentUsesSize: true,
      );
    }
    final drawn = child.size * scale;
    size = constraints.constrain(drawn);
    _origin = alignment.alongOffset((size - drawn) as Offset);
  }

  Matrix4 get _transform =>
      Matrix4.translationValues(_origin.dx, _origin.dy, 0)
        ..scaleByDouble(_scale, _scale, 1, 1);

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null) return;
    layer = context.pushTransform(
      needsCompositing,
      offset,
      _transform,
      super.paint,
      oldLayer: layer as TransformLayer?,
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) =>
      transform.multiply(_transform);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      result.addWithPaintTransform(
        transform: _transform,
        position: position,
        hitTest: (result, position) =>
            super.hitTestChildren(result, position: position),
      );
}

/// Sizes a text style to the room its texts have.
extension FittingTextStyle on TextStyle {
  /// This style at the largest size at which every one of [texts] fits
  /// [room] without breaking a word, up to [largest] times this size, so
  /// texts that belong together, such as those of a row of cards, all get
  /// the same size.
  ///
  /// Sizes are tried in the steps of a [SlideFit].
  TextStyle fitting(Iterable<String> texts, Size room, {double largest = 2}) {
    final base = fontSize;
    if (base == null || room.isEmpty || !room.isFinite) return this;
    bool fits(TextStyle style) {
      for (final text in texts) {
        // A word is only measured whole when the text has all the room.
        final painter = TextPainter(
          text: TextSpan(text: text, style: style),
          textDirection: TextDirection.ltr,
        )..layout();
        final unbroken = painter.minIntrinsicWidth <= room.width + 0.5;
        painter.layout(maxWidth: room.width);
        final whole = unbroken && painter.height <= room.height + 0.5;
        painter.dispose();
        if (!whole) return false;
      }
      return true;
    }

    var scale = largest;
    while (true) {
      final style = copyWith(fontSize: base * scale);
      if (fits(style) || scale <= RenderSlideFit.smallest) return style;
      scale *= RenderSlideFit.step;
    }
  }
}

/// Measures how high texts stand in a style.
extension TallestText on TextStyle {
  /// How high the tallest of [texts] stands in this style when it wraps at
  /// [width].
  double tallest(Iterable<String> texts, double width) {
    var tallest = 0.0;
    for (final text in texts) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: this),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: width);
      tallest = math.max(tallest, painter.height);
      painter.dispose();
    }
    return tallest;
  }
}

/// Keeps the small text of a slide readable from the back of a room.
extension ReadableTextStyle on TextStyle {
  /// The share of the page's shorter side that the smallest label is high,
  /// such as a value along the axis of a chart.
  static const label = 0.03;

  /// The share of the page's shorter side that a caption or a name is high.
  static const caption = 0.037;

  /// The share of the page's shorter side that words are high that lead
  /// what stands next to them, such as the value of a bar or the name of a
  /// card.
  static const leading = 0.044;

  /// This style at no less than [share] of the shorter side of [page].
  TextStyle readableOn(Size page, {double share = caption}) {
    final least = page.shortestSide * share;
    return (fontSize ?? 0) >= least ? this : copyWith(fontSize: least);
  }
}

/// Keeps the words of a slide from outgrowing its heading.
extension HeadingLeads on SlideTheme {
  /// The most [style] is enlarged under the running heading ([title]):
  /// up to the heading's own size, which then still leads by its weight,
  /// its place and its mark.
  double largestUnderHeading(TextStyle style) {
    final heading = title.fontSize;
    final size = style.fontSize;
    if (heading == null || size == null || size <= 0) return 1;
    return heading / size;
  }
}
