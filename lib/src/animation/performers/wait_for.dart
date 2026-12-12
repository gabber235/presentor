import "package:presentor/src/animation/animator.dart";

/// Waits for time to pass or for the world to get somewhere, from an animation script.
extension WaitExtension on AnimationRef {
  /// Waits until [condition] holds: for something the world gets to by
  /// itself, such as a round an actor finishes or a clock that reaches a
  /// time.
  ///
  /// ```dart
  /// ref.set(queue.traffic, const Flooding());
  /// yield* ref.waitUntil(() => queue.isFull(ref));
  /// ```
  ///
  /// The wait ends at the moment the world got there, not at the next
  /// frame: when a step of another thread, such as the behaviour of an
  /// actor, made [condition] hold at the end of a move, the step after the
  /// wait starts at the time that move ended, in the same tick. It works
  /// the same in both directions, a script that waits for an actor and an
  /// actor that waits for a signal a script sets, so a talk of such hand
  /// overs lasts as long at any frame rate.
  ///
  /// What only the passing of time changes, such as a [ClockSignal], gets
  /// there at the time of the tick in which [condition] first holds.
  ///
  /// [condition] only reads, and is looked at whenever a step has changed
  /// a signal, and once per tick.
  WaitPerformerFactory waitUntil(bool Function() condition) {
    return WaitPerformerFactory(
      animatorTime: animator.animatorTime,
      unless: condition,
    );
  }

  /// Waits for [duration], or less: the wait ends at the moment [unless]
  /// holds, for a rest that gives way when the world changes. That moment
  /// is as exact as the end of a [waitUntil].
  ///
  /// ```dart
  /// yield* ref.waitFor(2.seconds, unless: () => ref.read(traffic) != mine);
  /// ```
  WaitPerformerFactory waitFor(Duration duration, {bool Function()? unless}) {
    return WaitPerformerFactory(
      animatorTime: animator.animatorTime,
      duration: duration,
      unless: unless,
    );
  }
}

/// A wait that ends after [duration] or once [unless] holds. Made by [WaitExtension.waitFor] or [WaitExtension.waitUntil].
class WaitPerformerFactory extends PerformerFactory {
  /// Creates a wait; it needs a [duration], an [unless] or both.
  WaitPerformerFactory({required this.animatorTime, this.duration, this.unless})
    : assert(
        duration != null || unless != null,
        "A wait needs a duration or something to wait for",
      );

  /// The clock the wait is measured on.
  final AnimatorTime animatorTime;

  /// How long the wait lasts, or null for a wait that only [unless] ends.
  final Duration? duration;

  /// Ends the wait at the moment it holds.
  final bool Function()? unless;

  @override
  Iterator<Performer> get iterator => WaitPerformer(
    animatorTime: animatorTime,
    duration: duration,
    unless: unless,
  );
}

/// Waits for [duration], and ends early at the moment [unless] holds
/// ([AnimatorTime.reachedAt]). Without a [duration] only [unless] ends it.
class WaitPerformer implements TimedPerformer {
  /// Creates the running state of a wait.
  WaitPerformer({required this.animatorTime, this.duration, this.unless})
    : _givesWay = unless == null ? null : Milestone(unless);

  /// The clock the wait is measured on.
  final AnimatorTime animatorTime;

  /// How long the wait lasts, or null for a wait that only [unless] ends.
  final Duration? duration;

  /// Ends the wait at the moment it holds.
  final bool Function()? unless;

  final Milestone? _givesWay;
  Duration? _start;
  Duration? _finishedAt;
  bool get _finished => _finishedAt != null;

  @override
  Performer get current => const EmptyPerformer();

  @override
  Duration? get finishedAt => _finishedAt;

  @override
  void startAt(Duration start) => _start ??= start;

  @override
  bool moveNext() {
    if (_finished) return false;

    final start = _start ??= animatorTime.nextStart;
    final duration = this.duration;
    final end = duration == null ? null : start + duration;
    final givesWay = _givesWay;
    final gaveWayAt = givesWay == null
        ? null
        : animatorTime.reachedAt(givesWay);

    if (gaveWayAt != null && (end == null || gaveWayAt < end)) {
      _finishedAt = animatorTime.endedAt(gaveWayAt);
    } else if (end != null) {
      _finishedAt = animatorTime.endedAt(end);
    }
    return !_finished;
  }
}
