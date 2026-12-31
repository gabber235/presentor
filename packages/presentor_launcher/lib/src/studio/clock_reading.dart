import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";

/// What a clock of a talk, such as the seconds of its story, shows at every
/// moment of a play, and when it shows it.
class ClockReading {
  /// Reads [clock] along [play]. It knows nothing until [reading] was read to
  /// its end.
  ClockReading(this.play, this.clock);

  /// The play it reads.
  final Playthrough play;

  /// The clock it reads.
  final Signal<double> clock;

  /// How far apart the moments are at which it looks. In between it goes
  /// evenly.
  @visibleForTesting
  static final step = 100.ms;

  /// Per slide the moments, from the start of the slide, with what the clock
  /// shows there.
  final _slides = <List<(Duration, double)>>[];
  List<(Duration, double)> _all = const [];

  /// Plays the talk and looks at the clock, a little for every step of the
  /// result, so whoever reads it can stop in between. What [before] knows of
  /// slides that did not change is taken over.
  Iterable<void> reading({ClockReading? before}) sync* {
    for (var slide = 0; slide < play.slides.length; slide++) {
      final known =
          before != null &&
              before.clock == clock &&
              slide < before._slides.length &&
              play.shares(slide, before.play)
          ? before._slides[slide]
          : null;
      if (known != null) {
        _slides.add(known);
        continue;
      }
      final read = <(Duration, double)>[];
      _slides.add(read);
      final signals = Signals(overrides: play.overrides);
      final presentor = Presentor(
        signals: signals,
        slides: play.slides,
        playthrough: play,
        start: PresentationPosition(slide),
      );
      try {
        var from = Duration.zero;
        for (final (stage, step) in play.steps(slide).indexed) {
          final length = step.length;
          for (var at = Duration.zero; ; at += ClockReading.step) {
            final isLast = at >= length - 1.frames;
            final time = isLast ? length - 1.frames : at;
            yield* presentor.jumpingTo(
              PresentationPosition(slide, stage),
              time: time < Duration.zero ? Duration.zero : time,
            );
            signals.tick();
            read.add((from + time, signals.read(clock)));
            yield null;
            if (isLast) break;
          }
          from += length;
        }
      } finally {
        presentor.dispose();
      }
    }
    var start = Duration.zero;
    _all = [
      for (final (slide, read) in _slides.indexed) ...[
        for (final (at, seconds) in read) (start + at, seconds),
        ...() {
          for (final step in play.steps(slide)) {
            start += step.length;
          }
          return const <(Duration, double)>[];
        }(),
      ],
    ];
  }

  static double _seconds(Duration time) =>
      time.inMicroseconds / Duration.microsecondsPerSecond;

  /// The second the clock shows at [time] of the talk. Before and after the
  /// talk it runs on as time does.
  double at(Duration time) {
    if (_all.isEmpty) return _seconds(time);
    final (first, firstSeconds) = _all.first;
    final (last, lastSeconds) = _all.last;
    if (time <= first) return firstSeconds - _seconds(first - time);
    if (time >= last) return lastSeconds + _seconds(time - last);
    var (low, high) = (0, _all.length - 1);
    while (high - low > 1) {
      final middle = (low + high) ~/ 2;
      _all[middle].$1 <= time ? low = middle : high = middle;
    }
    final ((from, a), (until, b)) = (_all[low], _all[high]);
    return a +
        (b - a) *
            ((time - from).inMicroseconds / (until - from).inMicroseconds);
  }

  /// The first time of the talk at which the clock shows [seconds].
  Duration when(double seconds) {
    if (_all.isEmpty) return seconds.seconds;
    final (first, firstSeconds) = _all.first;
    if (seconds <= firstSeconds) {
      return first - (firstSeconds - seconds).seconds;
    }
    for (var index = 1; index < _all.length; index++) {
      final (until, b) = _all[index];
      if (b < seconds) continue;
      final (from, a) = _all[index - 1];
      if (b <= a) return until;
      return from + (until - from) * ((seconds - a) / (b - a)).clamp(0.0, 1.0);
    }
    final (last, lastSeconds) = _all.last;
    return last + (seconds - lastSeconds).seconds;
  }
}
