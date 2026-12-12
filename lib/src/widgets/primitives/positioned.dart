import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A [Positioned] in a [Stack] whose top left corner follows [signal].
class SignaledPositioned extends ConsumerWidget {
  /// Creates a positioned child that follows [signal].
  const SignaledPositioned({
    required this.signal,
    required this.child,
    super.key,
  });

  /// Where the top left corner of [child] stands in the stack.
  final PositionedSignal signal;

  /// What is placed.
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Positioned(
      left: ref.watch(signal).dx,
      top: ref.watch(signal).dy,
      child: child,
    );
  }
}
