/// Short ways to write durations, such as `500.ms` or `2.seconds`.
extension NumDurationExtensions on num {
  /// This many microseconds.
  Duration get microseconds => Duration(microseconds: round());

  /// This many milliseconds.
  Duration get ms => (this * 1000).microseconds;

  /// This many milliseconds.
  Duration get milliseconds => (this * 1000).microseconds;

  /// This many seconds.
  Duration get seconds => (this * 1000 * 1000).microseconds;

  /// This many minutes.
  Duration get minutes => (this * 1000 * 1000 * 60).microseconds;

  /// This many hours.
  Duration get hours => (this * 1000 * 1000 * 60 * 60).microseconds;

  /// This many days.
  Duration get days => (this * 1000 * 1000 * 60 * 60 * 24).microseconds;
}
