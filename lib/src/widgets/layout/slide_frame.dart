import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// The outer layout of a slide: page padding around [child].
///
/// The frame only positions its child, so the content can still be any
/// animated widget, or the [SlotBox] of an [ItemList].
class SlideFrame extends StatelessWidget {
  /// Pads [child] with [padding] and stretches it over the whole slide.
  ///
  /// [padding] defaults to [SlideSpacing.page].
  const SlideFrame({required this.child, this.padding, super.key})
    : gap = null,
      maxWidth = null,
      maxHeight = null,
      _layout = _FrameLayout.fill;

  /// Centers [child] and limits it to [maxWidth] by [maxHeight].
  ///
  /// [padding] defaults to 48 horizontally and 24 vertically.
  const SlideFrame.centered({
    required this.child,
    this.maxWidth = 1200,
    this.maxHeight = double.infinity,
    this.padding,
    super.key,
  }) : gap = null,
       _layout = _FrameLayout.centered;

  /// Keeps the [headingRow] in the top left corner, as large as the
  /// slide's [Slide.heading], with [child] filling the space below it. The
  /// running heading ([RunningHeading]) stands in that row; the slide brings
  /// its body after it with [RunningHeading.play].
  ///
  /// [gap] separates the heading from [child] and defaults to
  /// [SlideSpacing.xl]. [padding] defaults to [SlideSpacing.page].
  const SlideFrame.titled({
    required this.child,
    this.gap,
    this.padding,
    super.key,
  }) : maxWidth = null,
       maxHeight = null,
       _layout = _FrameLayout.titled;

  /// The content of the slide.
  final Widget child;

  /// The room around the content; each constructor names its default.
  final EdgeInsets? padding;

  /// The room between the heading row and the content of [SlideFrame.titled].
  final double? gap;

  /// The widest the content of [SlideFrame.centered] may be.
  final double? maxWidth;

  /// The tallest the content of [SlideFrame.centered] may be.
  final double? maxHeight;
  final _FrameLayout _layout;

  static const _centeredPadding = EdgeInsets.symmetric(
    horizontal: 48,
    vertical: 24,
  );

  @override
  Widget build(BuildContext context) {
    final spacing = context.slide.spacing;
    return switch (_layout) {
      _FrameLayout.fill => Padding(
        padding: padding ?? spacing.page,
        child: SizedBox.expand(child: child),
      ),
      _FrameLayout.centered => Center(
        child: Padding(
          padding: padding ?? _centeredPadding,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: maxWidth!,
              maxHeight: maxHeight!,
            ),
            child: child,
          ),
        ),
      ),
      _FrameLayout.titled => Padding(
        padding: padding ?? spacing.page,
        child: SizedBox.expand(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SlotBox(headingRow, of: runningHeading),
              SizedBox(height: gap ?? spacing.xl),
              Expanded(child: child),
            ],
          ),
        ),
      ),
    };
  }
}

enum _FrameLayout { fill, centered, titled }
