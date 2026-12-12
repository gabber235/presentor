import "dart:math" as math;

import "package:material_ui/material_ui.dart";

/// A card that turns over from [front] to [back] around its vertical axis,
/// as far as [turn] says: 0 shows the front, 1 the back.
///
/// The turn is faked in the plane: the card squashes towards its middle
/// line as a card seen turning would (with the cosine of the angle), shows
/// its edge at half a turn, swaps its face there and opens again. It is
/// never drawn wider than at rest, and it keeps its height and its place.
///
/// ```dart
/// Flip(turn: ref.watch(turn), front: const Computer(), back: crossing)
/// ```
class Flip extends StatelessWidget {
  /// Creates a card that shows [front] or [back] as far as [turn] says.
  const Flip({
    required this.turn,
    required this.front,
    required this.back,
    super.key,
  });

  /// How far the card has turned, from 0 (the front) to 1 (the back).
  final double turn;

  /// The face shown before half a turn.
  final Widget front;

  /// The face shown after half a turn.
  final Widget back;

  /// The share of its width a card [turn] of the way over is drawn at.
  static double widthAt(double turn) =>
      math.cos(math.pi * turn.clamp(0.0, 1.0)).abs();

  @override
  Widget build(BuildContext context) => Transform(
    alignment: Alignment.center,
    transform: Matrix4.diagonal3Values(widthAt(turn), 1, 1),
    child: turn < 0.5 ? front : back,
  );
}
