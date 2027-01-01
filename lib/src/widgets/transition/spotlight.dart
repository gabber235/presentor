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
  Script spotlight(
    Iterable<int> focus,
    Duration duration, {
    double dimScale = 0.9,
    double focusScale = 1.1,
  }) {
    return SpotlightScript(
      transitions: this,
      focus: focus.toSet(),
      duration: duration,
      dimScale: dimScale,
      focusScale: focusScale,
    );
  }
}

/// See [SpotlightExtension.spotlight].
class SpotlightScript extends ContextScript {
  /// Creates a spotlight on [focus] of [transitions].
  const SpotlightScript({
    required this.transitions,
    required this.focus,
    required Duration duration,
    this.dimScale = 0.9,
    this.focusScale = 1.1,
  }) : time = duration;

  /// The elements that take part, visible or not.
  final List<TransitionProperties> transitions;

  /// The indices in [transitions] of the elements brought forward.
  final Set<int> focus;

  /// How long the change takes.
  final Duration time;

  /// The scale dimmed elements shrink to.
  final double dimScale;

  /// The scale elements in focus grow to.
  final double focusScale;

  @override
  Script resolve(AnimationRef ref) {
    assert(
      focus.every((index) => index >= 0 && index < transitions.length),
      "Every index in focus must be one of the transitions",
    );

    if (focus.isEmpty) {
      return [
        for (final transition in transitions) transition.backToRest(time),
      ].all();
    }

    return [
      for (final (index, transition) in transitions.indexed)
        if (!focus.contains(index) && transition.isVisible(ref))
          transition.stepBack(time, dimScale),
      [
        for (final index in focus)
          transitions[index].comeForward(time, focusScale),
      ].stagger(),
    ].all();
  }
}
