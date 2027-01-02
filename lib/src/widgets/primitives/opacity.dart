import "package:flutter/rendering.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// Full opacity, the default of an opacity signal.
double defaultOpacity() => 1.0;

/// How visible a part stays while it steps back so another stands out: a
/// line of code out of focus, a card out of the spotlight.
///
/// Below a third, so layout checks such as `presentor check` count what is
/// dimmed as background, as the audience does.
const dimmedOpacity = 0.3;

/// How far a part out of the spotlight is covered with the colour of the
/// page ([TransitionProperties.wash]): so far that it shows as much as
/// [dimmedOpacity], while still covering what lies behind it.
const dimmedWash = 1 - dimmedOpacity;

/// Makes [child] as opaque as [signal] says, from 0 for invisible to 1 for fully there.
class SignaledOpacity extends ConsumerWidget {
  /// Creates an opacity that follows [signal].
  const SignaledOpacity({required this.signal, required this.child, super.key});

  /// The opacity, from 0 to 1.
  final Signal<double> signal;

  /// What fades.
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _ShowingOpacity(
      opacity: ref.watch(signal).clamp(0.0, 1.0),
      child: child,
    );
  }
}

// TODO(flutter#151735): remove _ShowingOpacity once flutter/flutter#191696
// (or another fix for #151735) is in the Flutter version devenv pins.
// Check: test/stale_fade_test.dart passes with a plain Opacity.
//
// A RenderOpacity stops being a repaint boundary at 0, but only remembers
// that it was one when it paints. Inside a parent fade that is hidden too it
// does not paint, so when both show again in one frame Flutter skips telling
// its ancestors to composite, and a transform between them is lost. A fade
// that shows again tells its parent itself.
class _ShowingOpacity extends SingleChildRenderObjectWidget {
  const _ShowingOpacity({required this.opacity, super.child});

  final double opacity;

  @override
  RenderOpacity createRenderObject(BuildContext context) =>
      _RenderShowingOpacity(opacity: opacity);

  @override
  void updateRenderObject(BuildContext context, RenderOpacity renderObject) {
    renderObject.opacity = opacity;
  }
}

class _RenderShowingOpacity extends RenderOpacity {
  _RenderShowingOpacity({super.opacity});

  @override
  set opacity(double value) {
    final wasHidden = opacity == 0;
    super.opacity = value;
    if (wasHidden && value > 0) parent?.markNeedsCompositingBitsUpdate();
  }
}
