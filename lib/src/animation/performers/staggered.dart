import "package:presentor/presentor.dart";

/// Staggers choreographers from an animation script.
extension StaggeredPerformerExtension on AnimationRef {
  /// Stagger the animations of the given choreographers with the given duration.
  /// The staggered animations will be performed in the order of the given choreographers.
  StaggeredPerformerFactory stagger(
    Iterable<Choreographer> choreographers, {
    Duration stagger = const Duration(milliseconds: 100),
  }) {
    return StaggeredPerformerFactory(
      animatorTime: animator.animatorTime,
      performers: choreographers
          .map((e) => LazyPerformerFactory(() => e.generate(this)))
          .toList(),
      stagger: stagger,
    );
  }
}

/// Starts [performers] one after another, [stagger] apart. Made by [StaggeredPerformerExtension.stagger].
class StaggeredPerformerFactory extends PerformerFactory {
  /// Creates a stagger of [performers].
  const StaggeredPerformerFactory({
    required this.animatorTime,
    this.performers = const [],
    this.stagger = const Duration(milliseconds: 100),
  });

  /// The clock the stagger is measured on.
  final AnimatorTime animatorTime;

  /// The performers, in the order they start.
  final Iterable<Performer> performers;

  /// How long after one starts the next one starts.
  final Duration stagger;

  @override
  Iterator<Performer> get iterator => StaggeredPerformer(
    animatorTime: animatorTime,
    performers: performers,
    stagger: stagger,
  );
}

/// The running state of a [StaggeredPerformerFactory].
class StaggeredPerformer implements TimedPerformer {
  /// Creates the running state of a stagger of [performers].
  StaggeredPerformer({
    required this.animatorTime,
    required Iterable<Performer> performers,
    required this.stagger,
  }) : _performersToGo = performers.toList();

  /// The clock the stagger is measured on.
  final AnimatorTime animatorTime;
  final List<Performer> _performersToGo;

  /// How long after one starts the next one starts.
  final Duration stagger;

  final List<Iterator<Performer>> _activePerformers = [];

  /// The performers that moved in the last step, whose frames it shows.
  List<Iterator<Performer>> _moved = const [];

  Duration? _start;
  int _startedCount = 0;
  bool _untimed = false;
  Duration? _latest;

  @override
  Performer get current => MultiPerformer(
    performers: _moved.map((element) => element.current).toList(),
  );

  @override
  Duration? get finishedAt {
    if (_performersToGo.isNotEmpty || _activePerformers.isNotEmpty) {
      return null;
    }
    if (_untimed) return null;
    return _latest ?? _start;
  }

  @override
  void startAt(Duration start) => _start ??= start;

  @override
  bool moveNext() {
    final start = _start ??= animatorTime.nextStart;

    while (_performersToGo.isNotEmpty) {
      final startsAt = start + stagger * _startedCount;
      if (startsAt > animatorTime.elapsed) {
        animatorTime.playing();
        break;
      }

      for (final iterator in _performersToGo.removeAt(0).toIterators()) {
        if (iterator is TimedPerformer) iterator.startAt(startsAt);
        _activePerformers.add(iterator);
      }
      _startedCount++;
    }

    // Each started performer plays on by itself, as in `ref.all`.
    final moved = <Iterator<Performer>>[];
    _activePerformers.retainWhere((performer) {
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

    return _activePerformers.isNotEmpty || _performersToGo.isNotEmpty;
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
