import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// Transforms [child] around its center as [signal] says, such as a move, scale or rotation.
class SignaledTransform extends ConsumerWidget {
  /// Creates a transform that follows [signal].
  const SignaledTransform({
    required this.signal,
    required this.child,
    super.key,
  });

  /// The transform applied.
  final Matrix4Signal signal;

  /// What is transformed.
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Transform(
      alignment: Alignment.center,
      transform: ref.watch(signal),
      child: child,
    );
  }
}
