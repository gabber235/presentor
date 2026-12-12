import "package:presentor/presentor.dart";

/// Plays [performer] after waiting [delay]. Made by [DelayedAnimationRefExtension.delayed] or [DelayedPerformerExtension.delayed].
class DelayedPerformerFactory extends PerformerFactory {
  /// Creates a delayed play of [performer].
  DelayedPerformerFactory({
    required this.animatorTime,
    required this.delay,
    required this.performer,
  });

  /// The clock the delay is measured on.
  final AnimatorTime animatorTime;

  /// How long to wait before starting.
  final Duration delay;

  /// What plays once the delay has passed.
  final Performer performer;

  @override
  Iterator<Performer> get iterator => DelayedPerformer(
    animatorTime: animatorTime,
    delay: delay,
    performer: performer,
  );
}

/// The running state of a [DelayedPerformerFactory].
class DelayedPerformer implements TimedPerformer {
  /// Creates the running state of a delayed play of [performer].
  DelayedPerformer({
    required this.animatorTime,
    required this.delay,
    required this.performer,
  });

  /// The clock the delay is measured on.
  final AnimatorTime animatorTime;

  /// How long to wait before starting.
  final Duration delay;

  /// What plays once the delay has passed.
  final Performer performer;

  Duration? _start;
  SimultaneousPerformer? _inner;

  @override
  Performer get current {
    final inner = _inner;
    if (inner == null || inner.performers.isEmpty) {
      return const EmptyPerformer();
    }
    return inner.current;
  }

  @override
  Duration? get finishedAt => _inner?.finishedAt;

  @override
  void startAt(Duration start) => _start ??= start;

  @override
  bool moveNext() {
    final start = _start ??= animatorTime.nextStart;

    var inner = _inner;
    if (inner == null) {
      if (animatorTime.elapsed - start < delay) {
        animatorTime.playing();
        return true;
      }
      inner = _inner = SimultaneousPerformer(
        animatorTime: animatorTime,
        performers: performer.toIterators(),
      )..startAt(start + delay);
    }

    return inner.moveNext();
  }
}

/// Delays a choreographer from an animation script.
extension DelayedAnimationRefExtension on AnimationRef {
  /// Adds a delay before executing the given choreographer.
  ///
  /// The choreographer will wait for the specified [delay] duration before
  /// starting its animation sequence.
  DelayedPerformerFactory delayed(Duration delay, Choreographer choreographer) {
    return DelayedPerformerFactory(
      animatorTime: animator.animatorTime,
      delay: delay,
      performer: LazyPerformerFactory(() => choreographer.generate(this)),
    );
  }
}

/// Delays a performer that was already generated.
extension DelayedPerformerExtension on Performer {
  /// Adds a delay before executing this performer.
  ///
  /// The performer will wait for the specified [delay] duration before
  /// starting its execution.
  DelayedPerformerFactory delayed(Duration delay, AnimatorTime animatorTime) {
    return DelayedPerformerFactory(
      animatorTime: animatorTime,
      delay: delay,
      performer: this,
    );
  }
}
