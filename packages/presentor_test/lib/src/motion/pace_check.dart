import "dart:math";

import "package:presentor_test/src/lint_level.dart";
import "package:presentor_test/src/motion/light_series.dart";
import "package:presentor_test/src/motion/motion_finding.dart";

/// Judges the pace of [series], a whole series at [fps] frames a second: where
/// the picture stands still between frames that move, moves in jerks, or stops
/// dead.
///
/// Only an even move is missed when it stands still for a moment, and only the
/// whole picture can move in jerks or stop dead, such as when a camera turns:
/// small parts that start and stop are what slides are made of. Without [keepsMoving]
/// a picture that comes to rest is fine, however long it rests.
List<MotionFinding> judgePace(
  LightSeries series, {
  required int fps,
  required bool keepsMoving,
}) => [
  ..._stutters(series, fps),
  ..._jerks(series, fps),
  ..._halts(series, fps),
  if (keepsMoving) ..._rests(series, fps),
];

/// Stops less than a second apart are one finding, such as of a simulation
/// whose steps do not fit the frames.
Iterable<MotionFinding> _stutters(LightSeries series, int fps) sync* {
  final runs = <List<(int, int)>>[];
  for (final (first, last) in series._stretches((step) => step < 0.02)) {
    if (last - first + 1 > fps / 5) continue;
    // The step right after may be as large as all those that were missed.
    if (!series.movesEvenly(first - 4, first - 1)) continue;
    if (!series.movesEvenly(last + 2, last + 5)) continue;
    if (runs.isEmpty || first - runs.last.last.$2 > fps) runs.add([]);
    runs.last.add((first, last));
  }
  for (final stops in runs) {
    final (first, last) = (stops.first.$1, stops.last.$2);
    final frames = stops.first.$2 - first + 1;
    final length = frames == 1 ? "one frame" : "$frames frames";
    yield MotionFinding(
      rule: MotionRule.frozen,
      level: LintLevel.problem,
      message: stops.length == 1
          ? "the picture stands still for $length in the middle of a move"
          : "the picture stands still ${stops.length} times in the middle of "
                "a move, first for $length",
      first: first,
      last: last,
    );
  }
}

Iterable<MotionFinding> _jerks(LightSeries series, int fps) sync* {
  final window = max(6, fps ~/ 2);
  int? since;
  var until = 0;
  MotionFinding found() => MotionFinding(
    rule: MotionRule.uneven,
    level: LintLevel.warning,
    message: "the whole picture moves in jerks: large and small steps by turns",
    first: since!,
    last: until,
  );
  for (var start = 2; start + window < series.length; start++) {
    if (!series._isJerky(start, start + window - 1)) continue;
    if (since != null && start > until) {
      yield found();
      since = null;
    }
    since ??= start;
    until = start + window - 1;
  }
  if (since != null) yield found();
}

Iterable<MotionFinding> _halts(LightSeries series, int fps) sync* {
  final before = max(4, fps ~/ 6);
  final after = max(3, fps ~/ 10);
  for (var frame = before + 1; frame + after <= series.length; frame++) {
    if (!series.movesWhole(frame - before, frame - 1)) continue;
    final speed = series.step(frame - 1);
    if (speed < 1) continue;
    if (series.most(frame, frame + after - 1) > 0.05 * speed) continue;
    yield MotionFinding(
      rule: MotionRule.uneven,
      level: LintLevel.warning,
      message: "the whole picture moves at full speed and then stops dead",
      first: frame - 1,
      last: frame,
    );
  }
}

Iterable<MotionFinding> _rests(LightSeries series, int fps) sync* {
  if (series.steps.isEmpty) return;
  final sorted = [...series.steps]..sort();
  final usual = sorted[sorted.length ~/ 2];
  final limit = max(0.02, usual / 10);
  for (final (first, last) in series._stretches((step) => step < limit)) {
    final frames = last - first + 1;
    if (frames < fps) continue;
    yield MotionFinding(
      rule: MotionRule.frozen,
      level: LintLevel.warning,
      message:
          "the picture stands ${usual > 0.2 ? "almost " : ""}still for "
          "${(frames / fps).toStringAsFixed(1)}s, on a slide that should keep "
          "moving",
      first: first,
      last: last,
    );
  }
}

extension on LightSeries {
  /// The first and last frame of every stretch of frames whose step [holds].
  Iterable<(int, int)> _stretches(bool Function(double step) holds) sync* {
    int? first;
    for (var frame = 1; frame <= length; frame++) {
      final isIn = frame < length && holds(step(frame));
      if (isIn) {
        first ??= frame;
        continue;
      }
      if (first != null) yield (first, frame - 1);
      first = null;
    }
  }

  /// Whether most steps from [first] through [last] are far from the middle of
  /// the steps beside them, while the whole picture moves.
  bool _isJerky(int first, int last) {
    final off = <double>[];
    var moved = 0;
    for (var frame = first; frame <= last; frame++) {
      final middle = (step(frame - 1) + step(frame + 1)) / 2;
      final size = (step(frame) + middle) / 2;
      if (size > 0) off.add((step(frame) - middle).abs() / size);
      if (moving[frame - 1] > 0.4) moved++;
    }
    final frames = last - first + 1;
    if (off.length < frames || moved < frames * 0.3) return false;
    final mean = steps.sublist(first - 1, last).fold(0.0, _sum) / frames;
    if (mean < LightSeries.movingChange) return false;
    off.sort();
    return off[off.length * 3 ~/ 10] > 0.3;
  }

  static double _sum(double sum, double step) => sum + step;
}
