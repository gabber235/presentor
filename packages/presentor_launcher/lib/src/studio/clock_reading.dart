import "dart:math";

import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";

/// What a clock of a talk, such as the seconds of its story, shows at every
/// moment of a play, and when it shows it: a stretch for each time it runs
/// ([ClockRun]).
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
  final _slides = <List<_Moment>>[];
  List<ClockRun> _runs = const [];

  /// Every stretch in which the clock goes one way, in the order of the talk.
  List<ClockRun> get runs => _runs;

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
      final read = <_Moment>[];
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
            final seconds = signals.read(clock);
            if (seconds.isFinite) read.add((from + time, seconds));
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
    final all = <_Moment>[];
    final starts = <int>{};
    for (final (slide, read) in _slides.indexed) {
      starts.add(all.length);
      all.addAll([for (final (at, seconds) in read) (start + at, seconds)]);
      for (final step in play.steps(slide)) {
        start += step.length;
      }
    }
    _runs = _runsIn(all, starts);
  }

  /// The stretches of [all] in which the clock goes one way. It stands still
  /// within one. A single step against the way it goes before and after is no
  /// stretch: there the clock was set to another time, as it is wherever it
  /// goes back between two slides, which begin at [starts].
  static List<ClockRun> _runsIn(List<_Moment> all, Set<int> starts) {
    int wayTo(int index) {
      final by = all[index].$2 - all[index - 1].$2;
      return by.abs() < 1e-9 ? 0 : by.sign.toInt();
    }

    bool isSet(int index, int way) {
      if (starts.contains(index)) return true;
      if (index + 1 < all.length && wayTo(index + 1) == way) return false;
      for (var next = index + 1; next < all.length; next++) {
        if (wayTo(next) case final after when after != 0) return after != way;
      }
      return true;
    }

    final cuts = <(int, int, int)>[];
    var (from, going) = (0, 0);
    for (var index = 1; index < all.length; index++) {
      final way = wayTo(index);
      if (way == 0 || way == going) continue;
      if (going == 0 && (index > from + 1 || !isSet(index, way))) {
        going = way;
        continue;
      }
      final isCut = isSet(index, way);
      cuts.add((from, index, going));
      (from, going) = isCut ? (index, 0) : (index - 1, way);
    }
    if (all.isNotEmpty) cuts.add((from, all.length, going));
    return [
      for (final (from, until, way) in cuts)
        ClockRun._(
          all.sublist(from, until),
          isBackwards: way < 0,
          isFirst: from == 0,
          isLast: until == all.length,
        ),
    ];
  }

  /// The stretch in which [span] is to be shown and dragged: one in which the
  /// clock comes by it, on the slide that lasts [slide] if it can be, and the
  /// one [near] is in or else the nearest.
  ClockRun runOf(
    KnobSpan span, {
    required Duration near,
    ({Duration start, Duration end})? slide,
  }) {
    int rank(ClockRun run) => switch ((
      run.meets(span),
      slide == null || run.start < slide.end && run.end >= slide.start,
    )) {
      (true, true) => 0,
      (true, false) => 1,
      (false, true) => 2,
      (false, false) => 3,
    };
    return _runs.fold<ClockRun?>(null, (best, run) {
          if (best == null) return run;
          final by = rank(run) - rank(best);
          if (by != 0) return by < 0 ? run : best;
          return run._awayFrom(near) < best._awayFrom(near) ? run : best;
        }) ??
        const ClockRun._([], isBackwards: false, isFirst: true, isLast: true);
  }
}

/// A moment of the talk with what the clock shows there.
typedef _Moment = (Duration, double);

/// A stretch of the talk in which a clock goes one way, or stands still, and
/// so shows each second once.
@immutable
class ClockRun {
  const ClockRun._(
    this._moments, {
    required this.isBackwards,
    required this.isFirst,
    required this.isLast,
  });

  final List<_Moment> _moments;

  /// Whether the clock goes back in it.
  final bool isBackwards;

  /// Whether the talk begins with it, and so nothing comes before it.
  final bool isFirst;

  /// Whether the talk ends with it, and so nothing comes after it.
  final bool isLast;

  /// When it begins in the talk.
  Duration get start => _moments.first.$1;

  /// When it ends in the talk.
  Duration get end => _moments.last.$1;

  int get _way => isBackwards ? -1 : 1;

  static double _seconds(Duration time) =>
      time.inMicroseconds / Duration.microsecondsPerSecond;

  Duration _awayFrom(Duration time) => time < start
      ? start - time
      : time > end
      ? time - end
      : Duration.zero;

  /// Whether the clock shows something of [span] in it.
  bool meets(KnobSpan span) {
    final (a, b) = (_moments.first.$2, _moments.last.$2);
    return max(a, b) >= min(span.start, span.end) &&
        min(a, b) <= max(span.start, span.end);
  }

  /// Where [span] lies in the talk, the earlier side first: where the clock
  /// goes back that is its end.
  ({Duration start, Duration end}) place(KnobSpan span) {
    final (a, b) = (when(span.start), when(span.end));
    return a <= b ? (start: a, end: b) : (start: b, end: a);
  }

  /// The second the clock shows at [time] of the talk, or would show if it
  /// went on past the stretch as time does.
  double at(Duration time) {
    if (_moments.isEmpty) return _seconds(time);
    if (time <= start) {
      return _moments.first.$2 - _way * _seconds(start - time);
    }
    if (time >= end) return _moments.last.$2 + _way * _seconds(time - end);
    var (low, high) = (0, _moments.length - 1);
    while (high - low > 1) {
      final middle = (low + high) ~/ 2;
      _moments[middle].$1 <= time ? low = middle : high = middle;
    }
    final ((from, a), (until, b)) = (_moments[low], _moments[high]);
    return a +
        (b - a) *
            ((time - from).inMicroseconds / (until - from).inMicroseconds);
  }

  /// The first time in it at which the clock shows [seconds]. A second it does
  /// not come to lies at its nearest end, and at the ends of the talk as far
  /// past it as the clock would take.
  Duration when(double seconds) {
    if (_moments.isEmpty) return seconds.seconds;
    final early = (_moments.first.$2 - seconds) * _way;
    if (early >= 0) return isFirst ? start - early.seconds : start;
    for (var index = 1; index < _moments.length; index++) {
      final (until, b) = _moments[index];
      if ((b - seconds) * _way < 0) continue;
      final (from, a) = _moments[index - 1];
      if (b == a) return until;
      return from + (until - from) * ((seconds - a) / (b - a)).clamp(0.0, 1.0);
    }
    final late = (seconds - _moments.last.$2) * _way;
    return isLast ? end + late.seconds : end;
  }
}
