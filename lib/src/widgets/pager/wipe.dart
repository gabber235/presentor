import "package:flutter/rendering.dart";
import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";
import "package:presentor/src/widgets/effects/inner_shadow.dart";

/// Wipes from one child to the next as [signal] moves between page indices.
///
/// Every child fills the whole widget and stays in place; only the line
/// between the shown page and the next one moves, so at 1.5 the left half
/// shows page 1 and the right half page 2. Use [SignaledPageView] to slide
/// the pages themselves.
class SignaledWipe extends ConsumerWidget {
  /// Creates a wipe between [children] that follows [signal].
  const SignaledWipe({
    required this.signal,
    required this.children,
    this.scrollDirection = Axis.horizontal,
    this.reverse = false,
    this.spacing = 0.0,
    this.outerBorderRadius,
    this.innerBorderRadius,
    this.clipBehavior = Clip.antiAlias,
    this.innerShadow,
    super.key,
  });

  /// The page shown, from 0; between two pages the line between them moves across.
  final Signal<double> signal;

  /// The pages, in order.
  final List<Widget> children;

  /// Whether the wipe runs across or down.
  final Axis scrollDirection;

  /// Whether the wipe runs the other way.
  final bool reverse;

  /// The gap between the shown page and the next one.
  final double spacing;

  /// The rounding of the outer edge of the whole widget.
  final BorderRadius? outerBorderRadius;

  /// The rounding of each page along the moving line.
  final BorderRadius? innerBorderRadius;

  /// How the pages are clipped.
  final Clip clipBehavior;

  /// A shadow painted inside each page, if any.
  final BoxShadow? innerShadow;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = ref.watch(signal);

    return _Wipe(
      page: page,
      scrollDirection: scrollDirection,
      reverse: reverse,
      spacing: spacing,
      outerBorderRadius: outerBorderRadius,
      innerBorderRadius: innerBorderRadius,
      clipBehavior: clipBehavior,
      innerShadow: innerShadow,
      children: children,
    );
  }
}

class _Wipe extends MultiChildRenderObjectWidget {
  const _Wipe({
    required this.page,
    required super.children,
    required this.scrollDirection,
    required this.reverse,
    required this.spacing,
    required this.outerBorderRadius,
    required this.innerBorderRadius,
    required this.clipBehavior,
    required this.innerShadow,
  });

  final double page;
  final Axis scrollDirection;
  final bool reverse;
  final double spacing;
  final BorderRadius? outerBorderRadius;
  final BorderRadius? innerBorderRadius;
  final Clip clipBehavior;
  final BoxShadow? innerShadow;

  @override
  RenderObject createRenderObject(BuildContext context) {
    return RenderWipe(
      page: page,
      scrollDirection: scrollDirection,
      reverse: reverse,
      spacing: spacing,
      outerBorderRadius: outerBorderRadius,
      innerBorderRadius: innerBorderRadius,
      clipBehavior: clipBehavior,
      innerShadow: innerShadow,
    );
  }

  @override
  void updateRenderObject(BuildContext context, RenderWipe renderObject) {
    renderObject
      ..page = page
      ..scrollDirection = scrollDirection
      ..reverse = reverse
      ..spacing = spacing
      ..outerBorderRadius = outerBorderRadius
      ..innerBorderRadius = innerBorderRadius
      ..clipBehavior = clipBehavior
      ..innerShadow = innerShadow;
  }
}

/// What a [RenderWipe] keeps about each child.
class WipeParentData extends ContainerBoxParentData<RenderBox> {
  /// The page this child is, from 0.
  int? index;
}

/// The render object of [SignaledWipe].
class RenderWipe extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, WipeParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, WipeParentData> {
  /// Creates the render object with the given page and look.
  RenderWipe({
    required double page,
    required Axis scrollDirection,
    required bool reverse,
    required double spacing,
    required BorderRadius? outerBorderRadius,
    required BorderRadius? innerBorderRadius,
    required Clip clipBehavior,
    required BoxShadow? innerShadow,
  }) : _page = page,
       _scrollDirection = scrollDirection,
       _reverse = reverse,
       _spacing = spacing,
       _outerBorderRadius = outerBorderRadius,
       _innerBorderRadius = innerBorderRadius,
       _clipBehavior = clipBehavior,
       _innerShadow = innerShadow;

  double _page;

  /// The page shown, from 0.
  double get page => _page;

  /// Changes the page and repaints.
  set page(double value) {
    if (_page == value) return;
    _page = value;
    markNeedsPaint();
  }

  Axis _scrollDirection;

  /// Whether the wipe runs across or down.
  Axis get scrollDirection => _scrollDirection;

  /// Changes the direction and repaints.
  set scrollDirection(Axis value) {
    if (_scrollDirection == value) return;
    _scrollDirection = value;
    markNeedsLayout();
  }

  bool _reverse;

  /// Whether the wipe runs the other way.
  bool get reverse => _reverse;

  /// Changes whether the wipe is reversed and repaints.
  set reverse(bool value) {
    if (_reverse == value) return;
    _reverse = value;
    markNeedsPaint();
  }

  double _spacing;

  /// The gap between the shown page and the next one.
  double get spacing => _spacing;

  /// Changes the gap and repaints.
  set spacing(double value) {
    if (_spacing == value) return;
    _spacing = value;
    markNeedsPaint();
  }

  BorderRadius? _outerBorderRadius;

  /// The rounding of the outer edge.
  BorderRadius? get outerBorderRadius => _outerBorderRadius;

  /// Changes the outer rounding and repaints.
  set outerBorderRadius(BorderRadius? value) {
    if (_outerBorderRadius == value) return;
    _outerBorderRadius = value;
    markNeedsPaint();
  }

  BorderRadius? _innerBorderRadius;

  /// The rounding of each page along the moving line.
  BorderRadius? get innerBorderRadius => _innerBorderRadius;

  /// Changes the inner rounding and repaints.
  set innerBorderRadius(BorderRadius? value) {
    if (_innerBorderRadius == value) return;
    _innerBorderRadius = value;
    markNeedsPaint();
  }

  Clip _clipBehavior;

  /// How the pages are clipped.
  Clip get clipBehavior => _clipBehavior;

  /// Changes the clipping and repaints.
  set clipBehavior(Clip value) {
    if (_clipBehavior == value) return;
    _clipBehavior = value;
    markNeedsPaint();
  }

  BoxShadow? _innerShadow;

  /// A shadow painted inside each page, if any.
  BoxShadow? get innerShadow => _innerShadow;

  /// Changes the shadow and repaints.
  set innerShadow(BoxShadow? value) {
    if (_innerShadow == value) return;
    _innerShadow = value;
    markNeedsPaint();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! WipeParentData) {
      child.parentData = WipeParentData();
    }
  }

  @override
  void performLayout() {
    if (childCount == 0) {
      size = constraints.smallest;
      return;
    }

    size = constraints.biggest;

    final childConstraints = BoxConstraints.tight(size);

    var child = firstChild;
    var index = 0;

    while (child != null) {
      child.layout(childConstraints, parentUsesSize: false);
      final childParentData = child.parentData! as WipeParentData
        ..index = index
        ..offset = Offset.zero;

      child = childParentData.nextSibling;
      index++;
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (childCount == 0) return;

    final betweenPages = _page.floor() != _page.ceil();
    var child = firstChild;
    while (child != null) {
      final childParentData = child.parentData! as WipeParentData;
      if (paintsChild(child)) {
        _paintPage(
          context,
          offset,
          child,
          childParentData.offset,
          describeApproximatePaintClip(child)!,
          betweenPages: betweenPages,
        );
      }
      child = childParentData.nextSibling;
    }
  }

  /// Whether [child] is a page the wipe shows now, in full or in part.
  @override
  bool paintsChild(RenderBox child) =>
      !(describeApproximatePaintClip(child)?.isEmpty ?? true);

  /// The part of the view that [child] shows now, or `null` when the wipe
  /// does not show it.
  @override
  Rect? describeApproximatePaintClip(RenderObject child) =>
      _clipRectFor((child.parentData! as WipeParentData).index!);

  /// Paints [child] clipped to [clip], inside the outer rounded corners of
  /// the view and, while two pages share the view, with rounded corners of
  /// its own.
  void _paintPage(
    PaintingContext context,
    Offset offset,
    RenderBox child,
    Offset childOffset,
    Rect clip, {
    required bool betweenPages,
  }) {
    final fullRect = Offset.zero & size;
    final outer = _outerBorderRadius?.toRRect(fullRect);
    final inner = betweenPages ? _innerBorderRadius?.toRRect(clip) : null;
    final shadowShape =
        inner ?? outer ?? RRect.fromRectAndRadius(clip, Radius.zero);

    void paintContent(PaintingContext context, Offset offset) {
      context.paintChild(child, offset + childOffset);
      if (_innerShadow == null) return;
      _paintInnerShadow(context.canvas, clip, shadowShape, offset);
    }

    void paintClipped(PaintingContext context, Offset offset) {
      if (inner == null) {
        context.pushClipRect(
          needsCompositing,
          offset,
          clip,
          paintContent,
          clipBehavior: _clipBehavior,
        );
        return;
      }
      context.pushClipRRect(
        needsCompositing,
        offset,
        clip,
        inner,
        paintContent,
        clipBehavior: _clipBehavior,
      );
    }

    if (outer == null) return paintClipped(context, offset);
    context.pushClipRRect(
      needsCompositing,
      offset,
      fullRect,
      outer,
      paintClipped,
      clipBehavior: _clipBehavior,
    );
  }

  Rect? _clipRectFor(int index) {
    final currentPageIndex = _page.floor();
    final nextPageIndex = _page.ceil();
    if (index != currentPageIndex && index != nextPageIndex) return null;
    if (currentPageIndex == nextPageIndex) return Offset.zero & size;

    final horizontal = _scrollDirection == Axis.horizontal;
    final extent = horizontal ? size.width : size.height;
    final boundary = (_page - currentPageIndex) * extent;

    var start = index == currentPageIndex ? boundary + _spacing / 2 : 0.0;
    var end = index == currentPageIndex ? extent : boundary - _spacing / 2;
    if (_reverse) (start, end) = (extent - end, extent - start);

    if (horizontal) return Rect.fromLTRB(start, 0, end, size.height);
    return Rect.fromLTRB(0, start, size.width, end);
  }

  void _paintInnerShadow(
    Canvas canvas,
    Rect bounds,
    RRect clipRRect,
    Offset offset,
  ) {
    paintInnerShadow(
      canvas,
      bounds,
      clipRRect,
      _innerShadow!,
      canvasOffset: offset,
    );
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    if (childCount == 0) return false;

    var child = lastChild;
    while (child != null) {
      final childParentData = child.parentData! as WipeParentData;
      final clipRect = _clipRectFor(childParentData.index!);

      if (clipRect != null && clipRect.contains(position)) {
        if (child.hitTest(
          result,
          position: position - childParentData.offset,
        )) {
          return true;
        }
      }

      child = childParentData.previousSibling;
    }

    return false;
  }
}
