import "package:presentor_timing/src/takes/take_resolved.dart";

/// A play of a [ResolvedTake] from one place on. Playing forward gives every
/// moment once; landing anywhere gives none, since what happened before is
/// there already.
class TakeTraversal {
  /// A traversal of [take] that stands at its start and has not played.
  TakeTraversal(this.take);

  /// The take it plays.
  final ResolvedTake take;

  int _pass = 0;
  int _next = 0;
  Duration _at = Duration.zero;
  bool _fresh = true;

  /// Which pass this is. Work started in an earlier pass compares it before
  /// it acts, since landing somewhere else took its authority away.
  int get pass => _pass;

  /// Where it stands on the output clock.
  Duration get at => _at;

  /// Lands at [at] quietly and begins a new pass. Only moments after [at]
  /// are still to come, and those at zero when it lands on zero.
  void land(Duration at) {
    _pass++;
    _at = at;
    _fresh = at <= Duration.zero;
    _next = take.moments.indexWhere(
      (moment) => _fresh ? moment.at >= at : moment.at > at,
    );
    if (_next < 0) _next = take.moments.length;
  }

  /// Plays on to [to] and gives the moments after the one before through
  /// [to], in order, each once.
  ///
  /// Throws an [ArgumentError] when [to] lies before [at]: go back with
  /// [land].
  List<TakeMoment> advance(Duration to) {
    if (to < _at) {
      throw ArgumentError.value(to, "to", "A traversal only plays forward");
    }
    final first = _next;
    while (_next < take.moments.length && take.moments[_next].at <= to) {
      _next++;
    }
    _at = to;
    _fresh = false;
    return take.moments.sublist(first, _next);
  }
}
