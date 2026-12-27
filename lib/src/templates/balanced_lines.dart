import "package:flutter/rendering.dart";
import "package:material_ui/material_ui.dart";

/// Breaks the lines of [child] so they are about as long as each other: a
/// text of two lines never leaves one word alone on the second.
///
/// The child is given the narrowest width at which it has as many lines as
/// at its full width, and stands at the start of the room. A child of one
/// line is left as it is. Use it for a few lines, such as a bullet or a
/// quote; a paragraph reads better with full lines.
///
/// ```dart
/// BalancedLines(child: Text("Square edges line up", style: tokens.body));
/// ```
class BalancedLines extends SingleChildRenderObjectWidget {
  /// Balances the lines of [child].
  const BalancedLines({required Widget super.child, super.key});

  @override
  RenderBalancedLines createRenderObject(BuildContext context) =>
      RenderBalancedLines();
}

/// See [BalancedLines].
class RenderBalancedLines extends RenderProxyBox {
  /// How close to the narrowest width the search stops, in pixels.
  static const _close = 1.0;

  /// The narrowest width at which [child] is as high as at the most
  /// [constraints] allow, or `null` when that width is not bounded.
  double? _balanced(RenderBox child, BoxConstraints constraints) {
    final most = constraints.maxWidth;
    if (!most.isFinite) return null;
    final loose = constraints.loosen();
    final height = child.getDryLayout(loose).height;
    var narrow = child.getMinIntrinsicWidth(double.infinity);
    var wide = most;
    while (wide - narrow > _close) {
      final middle = (narrow + wide) / 2;
      final tried = child.getDryLayout(loose.copyWith(maxWidth: middle));
      if (tried.height > height) {
        narrow = middle;
      } else {
        wide = middle;
      }
    }
    return wide;
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final child = this.child;
    if (child == null) return constraints.smallest;
    final width = _balanced(child, constraints);
    return constraints.constrain(
      child.getDryLayout(constraints.loosen().copyWith(maxWidth: width)),
    );
  }

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    final width = _balanced(child, constraints);
    child.layout(
      constraints.loosen().copyWith(maxWidth: width),
      parentUsesSize: true,
    );
    size = constraints.constrain(child.size);
  }
}
