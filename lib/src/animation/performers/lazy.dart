import "package:presentor/presentor.dart";

/// A performer that is generated the moment it starts instead of up front.
///
/// Choreographers read the current signal values when they are generated.
/// Wrapping the generation in a [LazyPerformerFactory] makes those reads
/// happen when the animation actually begins, for example after a delay or
/// a stagger offset.
class LazyPerformerFactory extends PerformerFactory {
  /// Creates a performer that calls [generate] when it starts.
  const LazyPerformerFactory(this.generate);

  /// Makes the performer at the moment it starts.
  final Performer Function() generate;

  @override
  Iterator<Performer> get iterator => LazyPerformer(generate);
}

/// The running state of a [LazyPerformerFactory].
class LazyPerformer implements TimedPerformer {
  /// Creates the running state that calls [generate] on its first step.
  LazyPerformer(this.generate);

  /// Makes the performer at the moment it starts.
  final Performer Function() generate;

  SequencePerformer? _inner;
  Duration? _start;

  @override
  Performer get current => _inner!.current;

  @override
  Duration? get finishedAt => _inner?.finishedAt;

  @override
  void startAt(Duration start) {
    if (_inner != null) return;
    _start ??= start;
  }

  @override
  bool moveNext() {
    final inner = _inner ??= _create();
    return inner.moveNext();
  }

  SequencePerformer _create() {
    final inner = SequencePerformer([generate().performers]);
    final start = _start;
    if (start != null) inner.startAt(start);
    return inner;
  }
}
