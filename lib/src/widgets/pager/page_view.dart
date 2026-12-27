import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";

/// Slides its pages to the one in [signal], which may be between two pages
/// while it animates.
///
/// Only the pages in view are built. Use [SignaledWipe] to keep the pages in
/// place and move only the line between them.
class SignaledPageView extends ConsumerWidget {
  /// Creates a page view that follows [signal].
  const SignaledPageView({
    required this.signal,
    required this.children,
    this.scrollDirection = Axis.horizontal,
    this.reverse = false,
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

  /// How the pages are clipped to the view.
  final Clip clipBehavior;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = ref.watch(signal);
    final direction = getAxisDirectionFromAxisReverseAndDirectionality(
      context,
      scrollDirection,
      reverse,
    );
    return Stack(
      fit: StackFit.expand,
      clipBehavior: clipBehavior,
      children: [
        for (final (index, child) in children.indexed)
          if ((index - page).abs() < 1)
            FractionalTranslation(
              key: ValueKey(index),
              translation: switch (direction) {
                AxisDirection.right => Offset(index - page, 0),
                AxisDirection.left => Offset(page - index, 0),
                AxisDirection.down => Offset(0, index - page),
                AxisDirection.up => Offset(0, page - index),
              },
              child: child,
            ),
      ],
    );
  }
}
