import "dart:math";

import "package:presentor_test/src/lint_level.dart";
import "package:presentor_test/src/motion/light_series.dart";
import "package:presentor_test/src/motion/motion_finding.dart";
import "package:presentor_test/src/motion/picture_part.dart";
import "package:presentor_test/src/motion/recent_light.dart";

/// Finds light that goes back and forth from frame to frame in a part of the
/// picture.
///
/// Such a part is where it was again after two frames, while each frame
/// differs from the last. Whatever moves, however fast and with however much
/// texture, is somewhere else after two frames, so a turning camera, waves and
/// things that fly by are left alone. Single cells say little, so each is
/// judged with the cells around it, of which near half have to go back and
/// forth themselves: a thin row of things that race by, half their distance a
/// frame, looks the same but is never so thick.
class AlternatingLightCheck {
  /// Looks at the light in [recent], at [fps] frames a second.
  AlternatingLightCheck(this.recent, {required this.fps});

  /// The last frames.
  final RecentLight recent;

  /// How many frames there are in a second.
  final int fps;

  static const _leastChange = 0.8;
  static const _comesBack = 0.6;
  static const _filled = 0.45;
  static const _seen = 0.005;
  static const _clear = 0.015;
  static const _strong = 0.1;

  final _found = <_Flickering>[];

  /// Looks at the frame that was added last.
  void look() {
    if (!recent.isFull) return;
    final change = recent.changeAround;
    final back = recent.backAround;
    final filled = recent.shareAround(
      (cell) => _alternates(recent.change[cell], recent.back[cell]),
    );
    final part = recent.series.part;
    var size = 0.0;
    for (var cell = 0; cell < change.length; cell++) {
      if (!_alternates(change[cell], back[cell])) continue;
      if (filled[cell] < _filled) continue;
      part.add(cell);
      size += change[cell] / RecentLight.window;
    }
    if (part.share < _seen) return;
    final now = recent.series.length - 1;
    _found.add(_Flickering(now, part, size / part.cells));
  }

  static bool _alternates(double change, double back) =>
      change >= _leastChange * RecentLight.window &&
      back <= _comesBack * change;

  /// What was found in the whole series.
  List<MotionFinding> finish() {
    final findings = <MotionFinding>[];
    final episode = <_Flickering>[];
    void close() {
      if (_judged(episode) case final finding?) findings.add(finding);
      episode.clear();
    }

    for (final flickering in _found) {
      if (episode.isNotEmpty && flickering.frame - episode.last.frame > fps) {
        close();
      }
      episode.add(flickering);
    }
    close();
    return findings;
  }

  MotionFinding? _judged(List<_Flickering> episode) {
    if (episode.length < fps * 0.16) return null;
    final worst = episode.reduce((a, b) => a.weight >= b.weight ? a : b);
    if (worst.part.share < _clear) return null;
    final lasting = episode.where((it) => it.weight >= _strong).length;
    final isStrong = lasting >= fps * 0.16;
    return MotionFinding(
      rule: MotionRule.flicker,
      level: isStrong ? LintLevel.problem : LintLevel.warning,
      message:
          "the light goes ${isStrong ? "" : "faintly "}up and down with every "
          "frame, ${worst.part}",
      first: episode.first.frame - RecentLight.window ~/ 2,
      last: episode.last.frame - RecentLight.window ~/ 2,
    );
  }
}

class _Flickering {
  _Flickering(this.frame, this.part, this.size);

  final int frame;
  final PicturePart part;
  final double size;

  double get weight => part.share * size;
}

/// Finds noise: light that is a little different in every frame, all over a
/// picture that itself stays in place.
///
/// Water and grass that glitter look the same from cell to cell, but what
/// glitters moves, so their frames laid over each other are less sharp than
/// each by itself.
class NoisyLightCheck {
  /// Looks at the light in [recent], at [fps] frames a second.
  NoisyLightCheck(this.recent, {required this.fps});

  /// The last frames.
  final RecentLight recent;

  /// How many frames there are in a second.
  final int fps;

  static const _leastChange = 0.6;
  static const _comesBack = 1.25;
  static const _comesBackAlone = 1.35;
  static const _filled = 0.45;
  static const _staying = 0.96;
  static const _leastShare = 0.06;
  static const _leastTime = 0.25;

  final _findings = <MotionFinding>[];
  int? _since;
  PicturePart? _largest;

  /// Looks at the frame that was added last.
  void look() {
    if (!recent.isFull) return;
    final part = _noisy();
    if (part.share < _leastShare) return _close();
    _since ??= recent.series.length - 1;
    final largest = _largest;
    if (largest == null || part.cells > largest.cells) _largest = part;
  }

  PicturePart _noisy() {
    final change = recent.changeAround;
    final back = recent.backAround;
    final nervous = [
      for (var cell = 0; cell < change.length; cell++)
        if (change[cell] >= _leastChange * RecentLight.window &&
            back[cell] <= _comesBack * change[cell])
          cell,
    ];
    final part = recent.series.part;
    if (nervous.length < _leastShare * change.length) return part;
    final staying = recent.staying();
    final filled = recent.shareAround(
      (cell) =>
          recent.change[cell] > _leastChange * RecentLight.window &&
          recent.back[cell] < _comesBackAlone * recent.change[cell],
    );
    nervous
        .where((cell) => filled[cell] >= _filled && staying[cell] >= _staying)
        .forEach(part.add);
    return part;
  }

  void _close() {
    final since = _since;
    final part = _largest;
    _since = null;
    _largest = null;
    if (since == null || part == null) return;
    final end = recent.series.length - 1;
    if (end - since < _leastTime * fps) return;
    final first = since - RecentLight.window ~/ 2;
    final goesOn = _findings.isNotEmpty && first - _findings.last.last < fps;
    final before = goesOn ? _findings.removeLast() : null;
    _findings.add(
      MotionFinding(
        rule: MotionRule.flicker,
        level: LintLevel.problem,
        message:
            before?.message ??
            "the light is noisy, a little different in every frame, while the "
                "picture stays in place, $part",
        first: before?.first ?? first,
        last: end - 1 - RecentLight.window ~/ 2,
      ),
    );
  }

  /// What was found in the whole series.
  List<MotionFinding> finish() {
    _close();
    return _findings;
  }
}

/// Finds light that goes up and down a few times a second or more, in the
/// whole picture or in the one part of it that changes.
///
/// Everything that changes has to get lighter or darker together, which
/// things that move do not: they uncover as much as they cover.
class SwingingLightCheck {
  /// Looks at [series], at [fps] frames a second.
  SwingingLightCheck(this.series, {required this.fps});

  /// The frames.
  final LightSeries series;

  /// How many frames there are in a second.
  final int fps;

  static const _together = 0.8;
  static const _leastChange = 2;
  static const _leastShare = 0.005;
  static const _leastTurns = 4;

  int _direction = 0;
  final _turns = <({int frame, PicturePart part})>[];

  /// Looks at the frame that was added last.
  void look() {
    final now = series.length - 1;
    if (now < 1) return;
    final part = series.part;
    var up = 0.0;
    var all = 0.0;
    final change = series.change(now);
    for (var cell = 0; cell < change.length; cell++) {
      final by = change[cell];
      up += by;
      all += by.abs();
      if (by.abs() > 0.5) part.add(cell);
    }
    if (part.share < _leastShare) return;
    if (all / part.cells < _leastChange || up.abs() < _together * all) return;
    final direction = up.sign.toInt();
    if (direction == -_direction) _turns.add((frame: now, part: part));
    _direction = direction;
  }

  /// What was found in the whole series.
  List<MotionFinding> finish() {
    final findings = <MotionFinding>[];
    var start = 0;
    while (start + _leastTurns <= _turns.length) {
      var end = start;
      while (end + 1 < _turns.length &&
          _turns[end + 1].frame - _turns[max(start, end - 2)].frame <=
              fps / 2) {
        end++;
      }
      final turns = end - start + 1;
      if (turns < _leastTurns) {
        start++;
        continue;
      }
      final (:frame, :part) = _turns[start];
      findings.add(
        MotionFinding(
          rule: MotionRule.flicker,
          level: LintLevel.problem,
          message: "the light turns between up and down $turns times, $part",
          first: frame - 1,
          last: _turns[end].frame,
        ),
      );
      start = end + 1;
    }
    return findings;
  }
}
