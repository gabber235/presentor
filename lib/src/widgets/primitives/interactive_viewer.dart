import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// An [InteractiveViewer] whose zoom and pan follow [signal], so a script can zoom into part of a picture.
class SignaledInteractiveViewer extends ConsumerStatefulWidget {
  /// Creates a viewer of [child] that follows [signal].
  const SignaledInteractiveViewer({
    required this.signal,
    required this.child,
    this.alignment = Alignment.center,
    this.constrained = true,
    super.key,
  });

  /// The zoom and pan of the view.
  final Matrix4Signal signal;

  /// What is zoomed and panned.
  final Widget child;

  /// Where [child] stands in the view when it is smaller than the view.
  final Alignment alignment;

  /// Whether [child] is laid out within the size of the view.
  final bool constrained;

  @override
  ConsumerState<SignaledInteractiveViewer> createState() =>
      _SignaledInteractiveViewerState();
}

class _SignaledInteractiveViewerState
    extends ConsumerState<SignaledInteractiveViewer> {
  late final TransformationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TransformationController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _controller.value = ref.watch(widget.signal);

    return InteractiveViewer(
      alignment: widget.alignment,
      constrained: widget.constrained,
      transformationController: _controller,
      child: widget.child,
    );
  }
}
