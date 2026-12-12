import "package:presentor/src/animation/animator.dart";

/// Ends a stage from an animation script.
extension WaitForInputExtension on AnimationRef {
  /// Ends the current stage: the animation waits here until the presenter
  /// moves on to the next stage.
  ///
  /// The stage is counted when the animation reaches this wait, not when
  /// this method is called, so a wait that is created but never played does
  /// not add a stage, and stage numbers always follow the order in which the
  /// presenter sees them.
  WaitForInputPerformerFactory waitForInput() {
    return WaitForInputPerformerFactory(animator: animator);
  }
}

/// Waits until the presenter presses next. Made by [WaitForInputExtension.waitForInput].
class WaitForInputPerformerFactory extends PerformerFactory {
  /// Creates a wait for the presenter on [animator].
  const WaitForInputPerformerFactory({required this.animator});

  /// The animator whose stage the wait follows.
  final Animator animator;

  @override
  Iterator<Performer> get iterator => WaitForInputPerformer(animator: animator);
}

/// Waits until the animator has moved past the stage this wait ends.
///
/// The stage is taken from the animator the first time the wait is reached.
class WaitForInputPerformer implements Iterator<Performer> {
  /// Creates the running state of a wait for the presenter.
  WaitForInputPerformer({required this.animator});

  /// The animator whose stage the wait follows.
  final Animator animator;
  late final int _stage = animator.nextWaitingStage;

  @override
  Performer get current => const WaitingPerformer();

  @override
  bool moveNext() => animator.stage < _stage;
}
