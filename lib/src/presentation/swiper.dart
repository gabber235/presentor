part of "interaction.dart";

/// For shortcuts to work there must be a focused widget.
/// This widget is a hack to ensure that there is always a focused widget.
class AlwaysFocused extends HookWidget {
  /// Keeps [child] in a focused scope.
  const AlwaysFocused({required this.child, super.key}) : super();

  /// What gets the focus.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return FocusScope(autofocus: true, canRequestFocus: true, child: child);
  }
}

/// How fast a horizontal drag must end, in logical pixels per second, to count as a swipe.
const double minimalSwipeVelocity = 200;

/// Moves between stages when the presenter swipes left or right, as on a touch screen.
class Swiper extends HookWidget {
  /// Creates a swiper around [child].
  const Swiper({required this.child, this.enabled = true, super.key});

  /// Whether swipes move between stages. When `false`, [child] gets every
  /// drag, for example to scroll or draw.
  final bool enabled;

  /// What the swipes are detected over.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      // A swipe moves on wherever it starts, also where nothing is drawn,
      // such as while a page is still turning in.
      behavior: HitTestBehavior.opaque,
      onHorizontalDragEnd: enabled
          ? (details) => _swipe(context, details)
          : null,
      child: child,
    );
  }

  void _swipe(BuildContext context, DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (velocity.abs() < minimalSwipeVelocity) return;
    if (velocity > 0) {
      Actions.invoke(context, const PreviousStage());
    } else {
      Actions.invoke(context, const NextStage());
    }
  }
}
