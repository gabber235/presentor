import "dart:math";

import "package:presentor_test/src/lint_level.dart";
import "package:presentor_test/src/motion/light_series.dart";
import "package:presentor_test/src/motion/motion_finding.dart";
import "package:presentor_test/src/motion/picture_part.dart";

/// Finds something that shows or is gone for a moment too short to be meant,
/// and a hop of the whole picture.
///
/// A part that changes at once and stays is no fault: a number that counts and
/// a label that appears do so. Neither is a cut, after which the picture is
/// unlike the one before.
class JumpCheck {
  /// Looks at [series], at [fps] frames a second.
  JumpCheck(this.series, {required this.fps});

  /// The frames.
  final LightSeries series;

  /// How many frames there are in a second.
  final int fps;

  static const _after = 3;
  static const _evenly = 5;
  static const _evenPace = 1.5;
  static const _skipTimes = 1.8;
  static const _standsOut = 4;
  static const _blinkChange = 10;
  static const _blinkShare = 0.005;
  static const _standsOutWhole = 2.5;
  static const _mostLeftWhole = 0.25;
  static const _wholeStep = 1.5;
  static const _mostLeft = 0.12;

  /// More than one level of a screen's colours, which a flat background that
  /// slowly fades changes by at once.
  static const _hopChange = 1.5;
  static const _hopShare = 0.5;
  static const _hopStep = 1;
  static const _alike = 0.8;

  final _findings = <MotionFinding>[];

  /// Looks at the frames around the last but [_after].
  void look() {
    if (_skip(series.length - 1 - _evenly) case final skip?) {
      _findings
        ..removeWhere((it) => it.first == skip.first)
        ..add(skip);
    }
    final frame = series.length - 1 - _after;
    if (frame < 2) return;
    if (_blink(frame) case final blink?) {
      _findings
        ..removeWhere((it) => it.first >= blink.first - 1)
        ..add(blink);
      return;
    }
    if (_hop(frame) case final hop?) _findings.add(hop);
  }

  /// Something that came or went a few frames before [back] and is as it was
  /// again in [back].
  MotionFinding? _blink(int back) {
    for (var frames = 1; frames <= max(1, fps ~/ 20); frames++) {
      final away = back - frames;
      if (away < 1) return null;
      if (_wholeBlink(away, back)) return _blinked(away, back, null);
      final least = min(series.step(away), series.step(back));
      final around = [
        series.most(away - 2, away - 1),
        series.most(away + 1, back - 1),
        series.most(back + 1, back + 2),
      ].reduce(max);
      if (least == 0 || least < _standsOut * around) continue;
      if (_left(away, back) > _mostLeft) continue;
      final part = _returned(away, back);
      if (part.share < _blinkShare) continue;
      return _blinked(away, back, part);
    }
    return null;
  }

  MotionFinding _blinked(int away, int back, PicturePart? part) {
    final frames = back - away;
    return MotionFinding(
      rule: MotionRule.jump,
      level: LintLevel.problem,
      message:
          "the ${part == null ? "whole " : ""}picture changes for "
          "${frames == 1 ? "one frame" : "$frames frames"} and is then as it "
          "was${part == null ? "" : ", $part"}",
      first: away,
      last: back - 1,
    );
  }

  /// Whether nearly the whole picture is another one from [away] until [back],
  /// which is where the picture would have been by then, also while it moves.
  bool _wholeBlink(int away, int back) {
    final least = min(series.step(away), series.step(back));
    if (least < _wholeStep) return false;
    final usual = max(
      series.most(away - 2, away - 1),
      series.most(back + 1, back + 2),
    );
    if (least < _standsOutWhole * max(usual, series.most(away + 1, back - 1))) {
      return false;
    }
    final changed = series.change(away).where((by) => by.abs() >= _hopChange);
    if (changed.length < _hopShare * series.cells) return false;
    final moved = usual * (back - away + 1);
    return _left(away, back) * series.step(away) <=
        _mostLeftWhole * series.step(away) + moved;
  }

  /// Which share of the change in [away] is still there in [back]: near none
  /// for a blink, and much of it when a row of things moves up one place, which
  /// has most of the row look as it did.
  double _left(int away, int back) {
    final before = series.light(away - 1);
    final gone = series.light(away);
    final again = series.light(back);
    var changed = 0.0;
    var left = 0.0;
    for (var cell = 0; cell < before.length; cell++) {
      changed += (gone[cell] - before[cell]).abs();
      left += (again[cell] - before[cell]).abs();
    }
    return left / changed;
  }

  /// The cells that changed in [away] and have their light again in [back].
  PicturePart _returned(int away, int back) {
    final before = series.light(away - 1);
    final gone = series.light(away);
    final again = series.light(back);
    final part = series.part;
    for (var cell = 0; cell < before.length; cell++) {
      final change = (gone[cell] - before[cell]).abs();
      if (change < _blinkChange) continue;
      if ((again[cell] - before[cell]).abs() > change / _standsOut) continue;
      part.add(cell);
    }
    return part;
  }

  /// A step in [frame] that is far larger than those of the even move it is
  /// in the middle of, as when frames are left out.
  MotionFinding? _skip(int frame) {
    if (series.step(frame) < _wholeStep) return null;
    if (!series.movesEvenly(frame - _evenly, frame - 1)) return null;
    if (!series.movesEvenly(frame + 1, frame + _evenly)) return null;
    if (series.moving[frame - 1] < _hopShare) return null;
    final before = series.most(frame - _evenly, frame - 1);
    final after = series.most(frame + 1, frame + _evenly);
    if (max(before, after) > _evenPace * min(before, after)) return null;
    final times = series.step(frame) / max(before, after);
    if (times < _skipTimes || _likeness(frame) < _alike) return null;
    final isBlink = _findings.any(
      (it) =>
          it.level == LintLevel.problem &&
          it.first <= frame &&
          it.last >= frame - 1,
    );
    if (isBlink) return null;
    return MotionFinding(
      rule: MotionRule.jump,
      level: LintLevel.warning,
      message:
          "the picture skips ahead in the middle of a move: one step is "
          "${times.round()} times as large as the steps around it",
      first: frame,
      last: frame,
    );
  }

  /// A hop of the whole picture from the frame before [frame].
  MotionFinding? _hop(int frame) {
    final step = series.step(frame);
    if (step < _hopStep || frame < _after) return null;
    final part = series.part;
    final change = series.change(frame);
    final around = [
      for (var other = frame - _after + 1; other <= frame + _after; other++)
        if (other != frame) series.change(other),
    ];
    for (var cell = 0; cell < change.length; cell++) {
      final by = change[cell].abs();
      if (by < _hopChange) continue;
      final usual = around.fold(
        0.0,
        (most, change) => max(most, change[cell].abs()),
      );
      if (by > 2.2 * usual + 0.2) part.add(cell);
    }
    if (part.share < _hopShare || _likeness(frame) < _alike) return null;
    final usual = max(
      series.most(frame - 2, frame - 1),
      series.most(frame + 1, frame + 2),
    );
    return MotionFinding(
      rule: MotionRule.jump,
      level: LintLevel.warning,
      message:
          "the whole picture changes at once"
          "${usual < 0.02 || step < 2 * usual ? "" : ", ${(step / usual).round()} times as much as "
                    "in the frames around it"}",
      first: frame,
      last: frame,
    );
  }

  /// How alike the pictures of [frame] and the frame before are, from 1 for
  /// the same shapes to 0 for another picture.
  double _likeness(int frame) {
    final before = series.light(frame - 1);
    final now = series.light(frame);
    final cells = before.length;
    final meanBefore = before.fold(0.0, (sum, it) => sum + it) / cells;
    final meanNow = now.fold(0.0, (sum, it) => sum + it) / cells;
    var both = 0.0;
    var first = 0.0;
    var second = 0.0;
    for (var cell = 0; cell < cells; cell++) {
      final a = before[cell] - meanBefore;
      final b = now[cell] - meanNow;
      both += a * b;
      first += a * a;
      second += b * b;
    }
    final size = sqrt(first * second);
    return size < 1 ? 0 : both / size;
  }

  /// What was found in the whole series.
  List<MotionFinding> finish() => _findings;
}
