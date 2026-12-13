import "package:presentor/presentor.dart";

/// Stage blocks: the named stages of a slide's script.
extension StageExtension on AnimationRef {
  /// The stage [name]: [body] plays, then the stage waits.
  ///
  /// ```dart
  /// yield* ref.stage("liftoff", () sync* {
  ///   ref.say("Up it goes.");
  ///   yield* ref.beat("climb", 1.2.seconds, (time) => rocket.moveTo(orbit, time));
  /// });
  /// ```
  ///
  /// The stage starts where the block opens and ends where it closes. Then
  /// it waits: live for the presenter to press next, and when the slide
  /// plays by itself, as [Autoplay], a film or a jump plays it, for the
  /// stage's hold in the [Timing], or until it comes to rest without one.
  ///
  /// What the block says, plans, plants and pays off ([AnimationRef.say],
  /// [AnimationRef.plan], [AnimationRef.plant], [AnimationRef.payOff])
  /// belongs to this stage. Its key is the slide's id
  /// and [name], such as `Launch/liftoff` ([Slide.id]), and the beats and
  /// named loops in it are keyed below it. A [name] must be unique in its
  /// slide; reaching the same key twice in one play throws a [StateError].
  /// Stage blocks follow one another at the top of a slide's script, not
  /// inside each other or a loop.
  Iterable<Performer> stage(String name, Iterable<Performer> Function() body) =>
      _StageBlock(this, name, body);
}

class _StageBlock extends Iterable<Performer> {
  const _StageBlock(this.ref, this.name, this.body);

  final AnimationRef ref;
  final String name;
  final Iterable<Performer> Function() body;

  @override
  Iterator<Performer> get iterator => _StageSteps(ref, name, body);
}

/// Plays the body of a stage block in its scope, then waits for the
/// presenter.
class _StageSteps implements Iterator<Performer> {
  _StageSteps(this.ref, this.name, this.body);

  final AnimationRef ref;
  final String name;
  final Iterable<Performer> Function() body;

  String? _key;
  Iterator<Performer>? _steps;
  Iterator<Performer>? _wait;

  @override
  Performer get current => (_wait ?? _steps!).current;

  @override
  bool moveNext() {
    final wait = _wait;
    if (wait != null) return wait.moveNext();

    final animator = ref.animator;
    final key = _key ??= animator.enterStage(name);
    final steps =
        _steps ??
        (_steps = animator.inScope<Iterator<Performer>>(
          key,
          () => body().iterator,
        ));
    if (animator.inScope(key, steps.moveNext)) return true;

    final waiting = _Wait(animator);
    _wait = waiting;
    return waiting.moveNext();
  }
}

/// Waits until the animator has moved past the stage this wait ends.
///
/// The stage is counted when the wait is first reached, not when it is
/// made, so stage numbers follow the order in which the presenter sees
/// them.
class _Wait implements Iterator<Performer> {
  _Wait(this.animator);

  final Animator animator;
  late final int _stage = animator.nextWaitingStage;

  @override
  Performer get current => const WaitingPerformer();

  @override
  bool moveNext() => animator.stage < _stage;
}
