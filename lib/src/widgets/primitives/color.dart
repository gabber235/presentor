import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";

/// Paints the color of [signal] behind [child], or fills its space without
/// a child.
///
/// Tween the signal to fade between colors:
/// `yield* ref(background(const Color(0xFF2E7D32), 400.ms))`.
class SignaledColor extends ConsumerWidget {
  /// Creates a colored box that follows [signal].
  const SignaledColor({required this.signal, this.child, super.key});

  /// The color painted.
  final Signal<Color> signal;

  /// What the color is painted behind, if anything.
  final Widget? child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ColoredBox(color: ref.watch(signal), child: child);
  }
}
