import "package:presentor/presentor.dart";

/// Plays [performers] one after another.
class SequencePerformerFactory extends PerformerFactory {
  /// Creates a sequence of [performers].
  const SequencePerformerFactory({this.performers = const []});

  /// The performers, in the order they play.
  final Iterable<Performer> performers;

  @override
  Iterator<Performer> get iterator =>
      SequencePerformer(performers.map((performer) => performer.performers));
}

/// Runs a series of segments one after another.
///
/// Each segment is only started once the previous one is exhausted. When a
/// [TimedPerformer] segment ends, the next timed segment starts at the exact
/// moment the previous one finished, so chained animations keep their timing.
class SequencePerformer implements TimedPerformer {
  /// Creates a sequence of [segments], each a run of performers.
  SequencePerformer(Iterable<Iterable<Performer>> segments)
    : _segments = segments.iterator;

  final Iterator<Iterable<Performer>> _segments;
  Iterator<Performer>? _segment;
  Duration? _handoff;
  Duration? _finishedAt;
  bool _started = false;

  @override
  Performer get current => _segment!.current;

  @override
  Duration? get finishedAt => _finishedAt;

  @override
  void startAt(Duration start) {
    if (_started) return;
    _handoff = start;
  }

  @override
  bool moveNext() {
    _started = true;
    while (true) {
      final segment = _segment;
      if (segment != null) {
        if (segment.moveNext()) return true;
        _handoff = segment is TimedPerformer ? segment.finishedAt : null;
      }

      if (!_segments.moveNext()) {
        _finishedAt = _handoff;
        return false;
      }

      final next = _segments.current.iterator;
      final handoff = _handoff;
      if (handoff != null && next is TimedPerformer) next.startAt(handoff);
      _segment = next;
    }
  }
}

/// Generates and plays [choreographers] one after another. Made by [SequencePerformerExtension.sequence].
class SequenceChoreographerPerformerFactory extends PerformerFactory {
  /// Creates a sequence of [choreographers] that generate against [animationRef].
  const SequenceChoreographerPerformerFactory({
    required this.animationRef,
    this.choreographers = const [],
  });

  /// The choreographers, in the order they play.
  final List<Choreographer> choreographers;

  /// What each choreographer generates against.
  final AnimationRef animationRef;

  @override
  Iterator<Performer> get iterator => SequenceChoreographerPerformer(
    animationRef: animationRef,
    choreographers: choreographers,
  );
}

/// Generates and runs [choreographers] one after another.
///
/// Each choreographer is generated only when the previous one has finished, so
/// it sees the state that the earlier steps produced. The [choreographers] list
/// is never modified, which lets the same sequence run any number of times.
class SequenceChoreographerPerformer extends SequencePerformer {
  /// Creates the running state of a sequence of [choreographers].
  SequenceChoreographerPerformer({
    required this.animationRef,
    required this.choreographers,
  }) : super(
         choreographers.map(
           (choreographer) => choreographer.generate(animationRef).performers,
         ),
       );

  /// What each choreographer generates against.
  final AnimationRef animationRef;

  /// The choreographers, in the order they play.
  final List<Choreographer> choreographers;
}

/// Plays choreographers one after another from an animation script.
extension SequencePerformerExtension on AnimationRef {
  /// Plays [choreographers] one after another, each generated when the one
  /// before it has ended.
  SequenceChoreographerPerformerFactory sequence(
    Iterable<Choreographer> choreographers,
  ) {
    return SequenceChoreographerPerformerFactory(
      choreographers: choreographers.toList(),
      animationRef: this,
    );
  }
}

/// Flattens a performer into the steps it plays.
extension PerformerExtension on Performer {
  /// The steps this performer plays: itself for a single step, or the steps of a factory.
  Iterable<Performer> get performers => switch (this) {
    FramePerformer() ||
    EmptyPerformer() ||
    WaitingPerformer() ||
    MultiPerformer() => [this],
    PerformerFactory() => this as PerformerFactory,
  };
}
