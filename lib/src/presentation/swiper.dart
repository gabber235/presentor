part of "interaction.dart";

/// For shortcuts to work there must be a focused widget.
/// This widget is a hack to ensure that there is always a focused widget.
///
/// A control on a slide can have the focus. The next slide takes it back as
/// it comes, so the control gets no keys on its way out.
class AlwaysFocused extends HookWidget {
  /// Keeps [child], the slides of [presentor], in a focused scope.
  const AlwaysFocused({
    required this.presentor,
    required this.child,
    super.key,
  });

  /// The presentation whose slides can hold the focus.
  final Presentor presentor;

  /// What gets the focus.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scope = useFocusScopeNode();
    useEffect(() {
      var slide = presentor.currentSlideIndex;
      void moved() {
        if (presentor.currentSlideIndex == slide) return;
        slide = presentor.currentSlideIndex;
        scope.focusedChild?.unfocus();
      }

      presentor.position.addListener(moved);
      return () => presentor.position.removeListener(moved);
    }, [presentor, scope]);
    return FocusScope(node: scope, autofocus: true, child: child);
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
