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

/// The share of the slides at the left and the right where a tap moves.
const double _edge = 0.25;

/// Moves between stages when the presenter swipes left or right or taps the
/// left or right quarter of the slides, as on a touch screen.
///
/// A mouse only moves the talk by a click in a browser, where whoever opens
/// a link may know no keys; elsewhere a click may be meant for the window.
/// What a slide does with a tap or a drag itself goes first, and a tap low
/// down is for the [PresenterDock].
class Swiper extends HookWidget {
  /// Creates a swiper around [child].
  const Swiper({required this.child, this.enabled = true, super.key});

  /// Whether swipes and taps move between stages. When `false`, [child] gets
  /// every one, for example to scroll or draw.
  final bool enabled;

  /// What the swipes and taps are detected over.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      // A swipe moves on wherever it starts, also where nothing is drawn,
      // such as while a page is still turning in.
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onHorizontalDragEnd: enabled
          ? (details) => _swipe(context, details)
          : null,
      onTapUp: enabled ? (details) => _tap(context, details) : null,
      child: child,
    );
  }

  void _swipe(BuildContext context, DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (velocity.abs() < minimalSwipeVelocity) return;
    _move(context, isNext: velocity < 0);
  }

  void _tap(BuildContext context, TapUpDetails details) {
    if (details.kind == PointerDeviceKind.mouse && browserTab == null) return;
    final size = context.size;
    if (size == null) return;
    final Offset(:dx, :dy) = details.localPosition;
    if (dy > size.height - PresenterDock.revealDistance) return;
    if (dx < size.width * _edge) return _move(context, isNext: false);
    if (dx > size.width * (1 - _edge)) return _move(context, isNext: true);
  }

  void _move(BuildContext context, {required bool isNext}) => Actions.invoke(
    context,
    isNext ? const NextStage() : const PreviousStage(),
  );
}
