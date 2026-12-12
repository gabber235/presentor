import "dart:math" as math;

import "package:flutter/animation.dart";

/// A curve that moves like a weight on a spring: it leaves at rest, flows
/// towards the end, swings [overshoot] past it and is reined back in.
///
/// [overshoot] is how far the first swing goes past the end, as a share of
/// the whole move: 0.1 goes 10% too far, and 0 glides in without passing
/// the end (a critically damped spring). The larger the overshoot, the
/// looser the spring and the more often it swings, though every swing is
/// smaller than the one before by the same factor.
///
/// The duration of the move is the time until the spring looks at rest:
/// its swings have faded to about a hundredth of the move, and what is left
/// of them is taken up so smoothly that the move ends without a jolt. So a
/// spring takes about as long as an ease of the same duration: a glide is
/// 90% there at three fifths of it, and a spring with an overshoot of 0.1
/// first passes the end at a quarter and swings furthest at a little over
/// a third.
///
/// The curve is a pure function of progress, so a move that uses it shows
/// the same picture at the same moment at any frame rate, also after a
/// seek. It starts exactly at 0 and ends exactly at 1, and its first swing
/// is within a fifth of a percent of [overshoot].
///
/// The same spring on moves of different lengths swings past by the same
/// share, so the item that travels furthest overshoots furthest in pixels:
///
/// ```dart
/// card.slideIn(700.ms, from: Edge.bottom, distance: 40,
///     curve: const Spring(overshoot: 0.08));
/// ```
class Spring extends Curve {
  /// A spring whose first swing goes [overshoot] past the end.
  const Spring({this.overshoot = 0.0})
    : assert(
        overshoot >= 0 && overshoot < 1,
        "A spring swings past the end by a share from 0 up to 1",
      );

  /// The share of its duration after which a spring looks there: it has
  /// come nine tenths of the way, and every later swing stays within a
  /// tenth of the move around the end. This holds for a glide and for
  /// every overshoot up to a half, so the next thing in a script can start
  /// then without waiting for the last small swings.
  static const there = 0.6;

  /// How far the first swing goes past the end, as a share of the move.
  final double overshoot;

  /// What is left of the move when the spring looks at rest: the distance
  /// to the end, as a share of the move, that the swings fade to within
  /// the duration. The rest is taken up evenly over the move, so the curve
  /// ends exactly at 1.
  static const _settled = 1 / 100;

  @override
  double transformInternal(double t) => 1 - _left(t) + _left(1) * t;

  /// The share of the move that is still to go at [t]: 1 at the start,
  /// fading towards 0 while it swings around the end.
  double _left(double t) {
    final damping = overshoot == 0
        ? 1.0
        : -math.log(overshoot) /
              math.sqrt(math.pi * math.pi + math.pow(math.log(overshoot), 2));
    // The swings fade with exp(-damping * stiffness * t), but a glide also
    // carries a factor (1 + stiffness * t) that holds it back; the second
    // term makes room for that factor, so a glide settles in time too.
    final fade = math.log(1 / _settled);
    final stiffness = (fade + math.log(1 + fade)) / damping;
    final decay = math.exp(-damping * stiffness * t);
    if (damping == 1) return decay * (1 + stiffness * t);
    final swing = stiffness * math.sqrt(1 - damping * damping);
    return decay *
        (math.cos(swing * t) +
            damping * stiffness / swing * math.sin(swing * t));
  }

  @override
  String toString() => "Spring(overshoot: $overshoot)";
}
