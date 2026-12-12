import "package:flutter/rendering.dart";
import "package:flutter/widgets.dart";

/// Paints [shadow] inside [clipRRect] on [canvas], as if the box were pressed into the surface.
void paintInnerShadow(
  Canvas canvas,
  Rect bounds,
  RRect clipRRect,
  BoxShadow shadow, {
  Offset canvasOffset = Offset.zero,
}) {
  final shadowRect = bounds.shift(shadow.offset);
  final shadowRRect = RRect.fromRectAndCorners(
    shadowRect,
    topLeft: clipRRect.tlRadius,
    topRight: clipRRect.trRadius,
    bottomLeft: clipRRect.blRadius,
    bottomRight: clipRRect.brRadius,
  );

  final outerRect = bounds.inflate(shadow.blurRadius * 2);
  final outerRRect = RRect.fromRectAndCorners(
    outerRect,
    topLeft: clipRRect.tlRadius,
    topRight: clipRRect.trRadius,
    bottomLeft: clipRRect.blRadius,
    bottomRight: clipRRect.brRadius,
  );

  canvas
    ..save()
    ..translate(canvasOffset.dx, canvasOffset.dy)
    ..clipRRect(clipRRect);

  final paint = Paint()
    ..color = shadow.color
    ..maskFilter = MaskFilter.blur(BlurStyle.normal, shadow.blurSigma);

  final path = Path()
    ..addRRect(outerRRect)
    ..addRRect(shadowRRect)
    ..fillType = PathFillType.evenOdd;

  canvas
    ..drawPath(path, paint)
    ..restore();
}

/// Draws [shadow] inside the edges of its child, as if the child were pressed into the surface.
class InnerShadow extends SingleChildRenderObjectWidget {
  /// Creates an inner shadow around [child].
  const InnerShadow({
    required this.shadow,
    this.borderRadius = BorderRadius.zero,
    this.clipBehavior = Clip.antiAlias,
    super.child,
    super.key,
  });

  /// The shadow painted inside the edges.
  final BoxShadow shadow;

  /// The rounding of the corners the shadow follows.
  final BorderRadius borderRadius;

  /// How the shadow is clipped to the corners.
  final Clip clipBehavior;

  @override
  RenderObject createRenderObject(BuildContext context) {
    return RenderInnerShadow(
      shadow: shadow,
      borderRadius: borderRadius,
      clipBehavior: clipBehavior,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    RenderInnerShadow renderObject,
  ) {
    renderObject
      ..shadow = shadow
      ..borderRadius = borderRadius
      ..clipBehavior = clipBehavior;
  }
}

/// The render object of [InnerShadow].
class RenderInnerShadow extends RenderProxyBox {
  /// Creates the render object with the given shadow and corners.
  RenderInnerShadow({
    required BoxShadow shadow,
    required BorderRadius borderRadius,
    required Clip clipBehavior,
  }) : _shadow = shadow,
       _borderRadius = borderRadius,
       _clipBehavior = clipBehavior;

  BoxShadow _shadow;

  /// The shadow painted inside the edges.
  BoxShadow get shadow => _shadow;

  /// Changes the shadow and repaints.
  set shadow(BoxShadow value) {
    if (_shadow == value) return;
    _shadow = value;
    markNeedsPaint();
  }

  BorderRadius _borderRadius;

  /// The rounding of the corners the shadow follows.
  BorderRadius get borderRadius => _borderRadius;

  /// Changes the corners and repaints.
  set borderRadius(BorderRadius value) {
    if (_borderRadius == value) return;
    _borderRadius = value;
    markNeedsPaint();
  }

  Clip _clipBehavior;

  /// How the shadow is clipped to the corners.
  Clip get clipBehavior => _clipBehavior;

  /// Changes the clipping and repaints.
  set clipBehavior(Clip value) {
    if (_clipBehavior == value) return;
    _clipBehavior = value;
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null) return;

    final localBounds = Offset.zero & size;
    final clipRRect = _borderRadius.toRRect(localBounds);

    void paintContent(PaintingContext context, Offset childOffset) {
      context.paintChild(child!, childOffset);
      paintInnerShadow(
        context.canvas,
        localBounds,
        clipRRect,
        _shadow,
        canvasOffset: childOffset,
      );
    }

    if (_clipBehavior == Clip.none) {
      paintContent(context, offset);
      return;
    }

    if (_borderRadius == BorderRadius.zero) {
      context.pushClipRect(
        needsCompositing,
        offset,
        localBounds,
        paintContent,
        clipBehavior: _clipBehavior,
      );
      return;
    }

    context.pushClipRRect(
      needsCompositing,
      offset,
      localBounds,
      clipRRect,
      paintContent,
      clipBehavior: _clipBehavior,
    );
  }
}
