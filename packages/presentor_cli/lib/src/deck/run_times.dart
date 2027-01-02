import "package:presentor_timing/presentor_timing.dart";

/// How long the steps of a run took, so a slow one shows.
class RunTimes {
  /// The times of a run that starts [now].
  RunTimes({DateTime? now}) : this._(now ?? DateTime.now());

  RunTimes._(this._start) : _last = _start;

  static final _worthTelling = 50.ms;

  final DateTime _start;
  final _steps = <(String, Duration)>[];
  DateTime _last;

  /// Ends a step, which the line tells as "1.5 s [what]". It took from the end
  /// of the last one until [at], or until now.
  void did(String what, {DateTime? at}) {
    final end = at ?? DateTime.now();
    if (end.isBefore(_last)) return;
    _steps.add((what, end.difference(_last)));
    _last = end;
  }

  /// All of it in a line, without the steps that took no time to speak of.
  String get line {
    final steps = [
      for (final (what, took) in _steps)
        if (took >= _worthTelling) "${took._seconds} $what",
    ];
    final all = "Took ${_last.difference(_start)._seconds}";
    return steps.isEmpty ? "$all." : "$all: ${steps.join(", ")}.";
  }
}

extension on Duration {
  String get _seconds => "${(inMilliseconds / 1000).toStringAsFixed(1)} s";
}
