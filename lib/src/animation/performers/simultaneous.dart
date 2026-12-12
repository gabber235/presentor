import "package:presentor/presentor.dart";

/// Plays choreographers at the same time from an animation script.
extension AllPerformer on AnimationRef {
  /// Plays [choreographers] at the same time, until the last one ends.
  SimultaneousPerformerFactory all(Iterable<Choreographer> choreographers) =>
      SimultaneousPerformerFactory(
        animatorTime: animator.animatorTime,
        performers: choreographers.map(
          (choreographer) => choreographer.generate(this),
        ),
      );
}

/// Plays [performers] at the same time, until the last one ends.
class SimultaneousPerformerFactory extends PerformerFactory {
  /// Creates a group of [performers] that play together.
  const SimultaneousPerformerFactory({
    required this.animatorTime,
    this.performers = const [],
  });

  /// The clock the performers play against.
  final AnimatorTime animatorTime;

  /// The performers that play together.
  final Iterable<Performer> performers;

  @override
  Iterator<Performer> get iterator => SimultaneousPerformer(
    animatorTime: animatorTime,
    performers: performers
        .expand((performer) => performer.toIterators())
        .toList(),
  );
}

/// Plays [performers] at the same time, until the last one ends.
///
/// Each performer plays on by itself within a tick ([AnimatorTime.moveOn]):
/// one whose step took no time takes its next step in the same tick, while
/// the others still play. So an actor that comes on stage in no time shows
/// in the frame it came, whatever else moves next to it.
class SimultaneousPerformer implements TimedPerformer {
  /// Creates the running state of [performers] that play together.
  SimultaneousPerformer({required this.animatorTime, required this.performers});

  /// The clock the performers play against.
  final AnimatorTime animatorTime;

  /// The performers still playing.
  final List<Iterator<Performer>> performers;

  bool _started = false;
  bool _untimed = false;
  Duration? _latest;

  /// The performers that moved in the last step, whose frames it shows.
  List<Iterator<Performer>> _moved = const [];

  @override
  Performer get current => MultiPerformer(
    performers: _moved.map((element) => element.current).toList(),
  );

  @override
  Duration? get finishedAt {
    if (performers.isNotEmpty || _untimed) return null;
    return _latest;
  }

  @override
  void startAt(Duration start) {
    if (_started) return;
    _latest = start;
    for (final performer in performers) {
      if (performer is TimedPerformer) performer.startAt(start);
    }
  }

  @override
  bool moveNext() {
    _started = true;
    final moved = <Iterator<Performer>>[];
    performers.retainWhere((performer) {
      switch (animatorTime.moveOn(performer)) {
        case BranchMove.moved:
          moved.add(performer);
          return true;
        case BranchMove.alreadyMoved:
          return true;
        case BranchMove.ended:
          _recordFinished(performer);
          return false;
      }
    });
    _moved = moved;
    return performers.isNotEmpty;
  }

  void _recordFinished(Iterator<Performer> performer) {
    final finishedAt = performer is TimedPerformer
        ? performer.finishedAt
        : null;
    if (finishedAt == null) {
      _untimed = true;
      return;
    }
    final latest = _latest;
    if (latest == null || finishedAt > latest) _latest = finishedAt;
  }
}

/// Splits a performer into the parallel branches it plays.
extension ToIterators on Performer {
  /// The branches this performer plays side by side.
  List<Iterator<Performer>> toIterators() => switch (this) {
    FramePerformer() || EmptyPerformer() || WaitingPerformer() => [
      [this].iterator,
    ],
    PerformerFactory() => [(this as PerformerFactory).iterator],
    MultiPerformer() =>
      (this as MultiPerformer).performers
          .expand((performer) => performer.toIterators())
          .toList(),
  };
}
