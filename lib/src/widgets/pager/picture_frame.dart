import "package:collection/collection.dart";
import "package:material_ui/material_ui.dart";

import "package:presentor/presentor.dart";

/// The signals of a [PictureFrame]: which page shows, and how much the frame stands out while it changes pages.
class PictureFrameProperties {
  const PictureFrameProperties._({
    required this.page,
    required this.outerBorderRadius,
    required this.innerBorderRadius,
    required this.shadowBlurRadius,
    required this.padding,
    required this.interactiveViewers,
  });

  /// Creates the signals of a frame of [pages] pages, starting at [page].
  factory PictureFrameProperties.from(
    int pages, {
    int page = 0,
    double outerBorderRadius = 0.0,
    double innerBorderRadius = 0.0,
    double shadowBlurRadius = 0.0,
    double padding = 0.0,
    String? debugLabel,
  }) {
    return PictureFrameProperties._(
      page: Signal.constant(
        page.toDouble(),
        debugLabel: childDebugLabel(debugLabel, "page"),
      ),
      outerBorderRadius: Signal.constant(
        outerBorderRadius,
        debugLabel: childDebugLabel(debugLabel, "outer_radius"),
      ),
      innerBorderRadius: Signal.constant(
        innerBorderRadius,
        debugLabel: childDebugLabel(debugLabel, "inner_radius"),
      ),
      shadowBlurRadius: Signal.constant(
        shadowBlurRadius,
        debugLabel: childDebugLabel(debugLabel, "shadow_blur_radius"),
      ),
      padding: Signal.constant(
        padding,
        debugLabel: childDebugLabel(debugLabel, "padding"),
      ),
      interactiveViewers: Matrix4Signal.list(
        pages,
        label: childDebugLabel(debugLabel, "interactive_viewer"),
      ),
    );
  }

  /// The page shown, from 0; a value between two pages shows both partly.
  final Signal<double> page;

  /// The rounding of the outer frame.
  final Signal<double> outerBorderRadius;

  /// The rounding of each picture inside the frame.
  final Signal<double> innerBorderRadius;

  /// The blur of the shadow under the frame.
  final Signal<double> shadowBlurRadius;

  /// The room between the frame and the pictures.
  final Signal<double> padding;

  /// The zoom and pan of each page, one transform per page.
  final List<Matrix4Signal> interactiveViewers;

  /// Goes to [targetPage] over [duration]: the frame lifts, slides to the page and settles again.
  SequenceChoreographer call(
    int targetPage,
    Duration duration, {
    double maxOuterRadius = 24.0,
    double maxShadowBlurRadius = 16.0,
    double maxPadding = 32.0,
    Curve curve = Curves.easeInOutCubic,
  }) {
    final segmentFractions = [3 / 16, 1 / 16, 1 / 2, 1 / 16, 3 / 16];
    assert(
      segmentFractions.sum == 1.0,
      "Segment fractions must sum to 1.0, but was ${segmentFractions.sum}",
    );
    final segmentDurations = segmentFractions
        .map(
          (fraction) => Duration(
            microseconds: (duration.inMicroseconds * fraction).round(),
          ),
        )
        .toList();
    final maxInnerRadius = maxOuterRadius / 2;

    return [
      [
        padding(maxPadding, segmentDurations[0], curve: curve),
        outerBorderRadius(maxOuterRadius, segmentDurations[0], curve: curve),
        innerBorderRadius(maxInnerRadius, segmentDurations[0], curve: curve),
        shadowBlurRadius(
          maxShadowBlurRadius,
          segmentDurations[0],
          curve: curve,
        ),
      ].all(),
      Choreographer.wait(segmentDurations[1]),
      page(targetPage.toDouble(), segmentDurations[2], curve: curve),
      Choreographer.wait(segmentDurations[3]),
      [
        outerBorderRadius(0.0, segmentDurations[4], curve: curve),
        innerBorderRadius(0.0, segmentDurations[4], curve: curve),
        shadowBlurRadius(0.0, segmentDurations[4], curve: curve),
        padding(0.0, segmentDurations[4], curve: curve),
      ].all(),
    ].sequence();
  }
}

/// Shows [children] as pictures in a frame that lifts and slides from one to the next, driven by [properties].
class PictureFrame extends ConsumerWidget {
  /// Creates a frame of [children].
  const PictureFrame({
    required this.properties,
    required this.children,
    this.scrollDirection = Axis.horizontal,
    this.reverse = false,
    this.spacing = 0.0,
    this.clipBehavior = Clip.antiAlias,
    super.key,
  });

  /// The signals that drive the frame.
  final PictureFrameProperties properties;

  /// The pictures, one per page.
  final List<Widget> children;

  /// Whether the pages lie side by side or one above the other.
  final Axis scrollDirection;

  /// Whether the pages run the other way.
  final bool reverse;

  /// The room between two pages.
  final double spacing;

  /// How the pictures are clipped to the frame.
  final Clip clipBehavior;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    assert(
      children.length == properties.interactiveViewers.length,
      "The number of children (${children.length}) must match the number of interactive viewers (${properties.interactiveViewers.length}).",
    );

    final outerRadius = ref.watch(properties.outerBorderRadius);
    final innerRadius = ref.watch(properties.innerBorderRadius);
    final blurRadius = ref.watch(properties.shadowBlurRadius);
    final padding = ref.watch(properties.padding);

    return Padding(
      padding: EdgeInsets.all(padding),
      child: SignaledWipe(
        signal: properties.page,
        scrollDirection: scrollDirection,
        reverse: reverse,
        spacing: spacing,
        outerBorderRadius: outerRadius > 0
            ? BorderRadius.circular(outerRadius)
            : null,
        innerBorderRadius: innerRadius > 0
            ? BorderRadius.circular(innerRadius)
            : null,
        innerShadow: BoxShadow(
          color: Colors.black,
          blurStyle: BlurStyle.inner,
          blurRadius: blurRadius,
        ),
        clipBehavior: clipBehavior,
        children: [
          for (final (index, child) in children.indexed)
            SignaledInteractiveViewer(
              signal: properties.interactiveViewers[index],
              child: child,
            ),
        ],
      ),
    );
  }
}
