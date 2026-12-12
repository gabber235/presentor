import "package:flutter/animation.dart";
import "package:presentor/presentor.dart";

/// Brings some elements forward and dims the others.
extension SpotlightExtension on List<TransitionProperties> {
  /// Brings the transitions at [focus] forward and dims the other visible
  /// ones, or brings every transition back to normal when [focus] is empty.
  ///
  /// Dimmed elements are washed with the colour of the page to [dimmedWash]
  /// ([TransitionProperties.wash]), so they still cover what lies behind
  /// them, and shrink to [dimScale] in the first 70% of [duration]; elements
  /// in focus lose their wash and grow to [focusScale] in the last 80%, one
  /// after another.
  Choreographer spotlight(
    Iterable<int> focus,
    Duration duration, {
    double dimScale = 0.9,
    double focusScale = 1.1,
  }) {
    return SpotlightChoreographer(
      transitions: this,
      focus: focus.toSet(),
      duration: duration,
      dimScale: dimScale,
      focusScale: focusScale,
    );
  }
}

/// See [SpotlightExtension.spotlight].
class SpotlightChoreographer extends Choreographer {
  /// Creates a spotlight on [focus] of [transitions].
  const SpotlightChoreographer({
    required this.transitions,
    required this.focus,
    required this.duration,
    this.dimScale = 0.9,
    this.focusScale = 1.1,
  });

  /// The elements that take part, visible or not.
  final List<TransitionProperties> transitions;

  /// The indices in [transitions] of the elements brought forward.
  final Set<int> focus;

  /// How long the change takes.
  final Duration duration;

  /// The scale dimmed elements shrink to.
  final double dimScale;

  /// The scale elements in focus grow to.
  final double focusScale;

  @override
  Performer generate(AnimationRef ref) {
    assert(
      focus.every((index) => index >= 0 && index < transitions.length),
      "Every index in focus must be one of the transitions",
    );

    if (focus.isEmpty) {
      return SimultaneousPerformerFactory(
        animatorTime: ref.animator.animatorTime,
        performers: [
          for (final transition in transitions)
            ref.all([
              transition.opacity(1.0, duration),
              transition.wash(0.0, duration),
              transition.transform.scale(
                1.0,
                duration,
                curve: Curves.fastEaseInToSlowEaseOut,
              ),
            ]),
        ],
      );
    }

    final dimDuration = duration * 0.7;
    final focusDuration = duration * 0.8;
    return SimultaneousPerformerFactory(
      animatorTime: ref.animator.animatorTime,
      performers: [
        for (final (index, transition) in transitions.indexed)
          if (!focus.contains(index) && transition.isVisible(ref))
            ref.all([
              transition.wash(dimmedWash, dimDuration),
              transition.transform.scale(
                dimScale,
                dimDuration,
                curve: Curves.fastEaseInToSlowEaseOut,
              ),
            ]),
        ref.stagger([
          for (final index in focus)
            [
              transitions[index].opacity(1.0, focusDuration),
              transitions[index].wash(0.0, focusDuration),
              transitions[index].transform.scale(
                focusScale,
                focusDuration,
                curve: Entrance.bump,
              ),
            ].all().delayed(duration - focusDuration),
        ]),
      ],
    );
  }
}
