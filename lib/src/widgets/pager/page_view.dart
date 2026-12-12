import "dart:math";

import "package:flutter_hooks/flutter_hooks.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A [PageView] that scrolls to the page in [signal], which may be between
/// two pages while it animates.
///
/// The pages slide like in any page view. Use [SignaledWipe] to keep them
/// in place and move only the line between them.
class SignaledPageView extends ConsumerWidget {
  /// Creates a page view that follows [signal].
  const SignaledPageView({
    required this.signal,
    required this.children,
    this.scrollDirection = Axis.horizontal,
    this.reverse = false,
    this.pageSnapping = false,
    this.padEnds = true,
    this.clipBehavior = Clip.hardEdge,
    super.key,
  });

  /// The page shown, from 0; a value between two pages shows both partly.
  final Signal<double> signal;

  /// The pages, in order.
  final List<Widget> children;

  /// Whether the pages lie side by side or one above the other.
  final Axis scrollDirection;

  /// Whether the pages run the other way.
  final bool reverse;

  /// Whether the view snaps to whole pages when dragged.
  final bool pageSnapping;

  /// Whether the first and last page may stand in the middle, with room on both sides.
  final bool padEnds;

  /// How the pages are clipped to the view.
  final Clip clipBehavior;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = ref.watch(signal);
    final controller = usePageController(initialPage: page.round());

    useEffect(() {
      if (!controller.hasClients) return null;
      final viewportDimension = controller.position.viewportDimension;
      final viewportFraction = controller.viewportFraction;
      final initialPageOffset = max(
        0,
        viewportDimension * (viewportFraction - 1) / 2,
      );
      final pixels =
          page * viewportDimension * viewportFraction + initialPageOffset;
      controller.jumpTo(pixels);
      return null;
    }, [page]);

    return PageView(
      controller: controller,
      scrollDirection: scrollDirection,
      reverse: reverse,
      physics: const NeverScrollableScrollPhysics(),
      pageSnapping: pageSnapping,
      padEnds: padEnds,
      clipBehavior: clipBehavior,
      children: children,
    );
  }
}
