import "dart:math";
import "dart:ui" show FramePhase, FrameTiming;

import "package:scene3d/src/render/frame_transients.dart";

/// How the solids are drawn when a card cannot draw all their dots at every
/// refresh of the screen: in how fine a picture, and at which refreshes.
typedef PaceStep = ({int every, double dots});

/// Keeps what moves among the solids even. Their picture comes at a steady
/// share of the refreshes of the screen, and gets fewer dots than the screen
/// has when the card needs that, while everything flat stays sharp and moves
/// at every refresh.
///
/// It takes a cheaper step soon after the card falls behind and never takes
/// the step that was too much again. It tries a finer one only once everything
/// rests, so a move does not go to and fro between two paces.
class Pace {
  /// Creates the pace for a card nothing is known about.
  Pace();

  /// The pace of the app: one card draws every space.
  static final Pace shared = Pace();

  static const _finest = 1.0;

  /// What an unknown card is expected to draw, in dots a second: a picture of
  /// 1920 by 1080 in a hundredth of a second, as a strong laptop does.
  static const _expected = 1920.0 * 1080 * 100;

  /// Whether it looks at the card at all. A film is drawn as finely as it can
  /// be, however long that takes.
  bool isLive = true;

  var _steps = _stepsFor(60);
  var _refreshes = 60.0;
  var _dots = 0.0;
  var _at = 0;

  /// The first step that is not known to be too much.
  var _first = 0;
  final _behind = <bool>[];

  static const _looksAt = 12;
  static const _tooMany = 3;

  /// The frames with a picture of the solids that [took] has not told of yet.
  final _pictures = <int>{};
  static const _mostPictures = 300;

  /// Of the last pictures, whether the screen had to wait for them.
  final _late = <bool>[];
  static const _looksBackAt = 36;
  FrameTiming? _before;
  bool _wasLong = false;

  /// What is drawn now.
  PaceStep get step => isLive ? _steps[_at] : (every: 1, dots: _finest);

  /// The finest picture has [dots], on a screen that refreshes [refreshes]
  /// times a second. Another screen or size starts anew.
  void open({required double refreshes, required double dots}) {
    final rate = refreshes < 1 ? 60.0 : refreshes;
    final isSame = rate == _refreshes && dots < _dots * 1.3;
    if (dots <= 0 || isSame && dots > _dots / 1.3) return;
    _refreshes = rate;
    _dots = dots;
    _steps = _stepsFor(rate);
    _first = 0;
    _forget();
    final fits = _steps.indexWhere(
      (it) => dots * it.dots * it.dots / _expected <= it.every / rate,
    );
    _at = fits < 0 ? _steps.length - 1 : fits;
  }

  /// One picture was asked for in [frame]: whether the card was [isBehind] by
  /// then.
  void asked({required int frame, required bool isBehind}) {
    _pictures.add(frame);
    if (_pictures.length > _mostPictures) _pictures.remove(_pictures.first);
    _look(_behind, isBehind, _looksAt);
  }

  /// What [frames] took. Where the engine itself waits for the card, no
  /// pictures pile up for [asked] to see: the frame then takes longer than a
  /// refresh, and the screen misses one right after it or after the frame that
  /// had to wait for it. A frame that only took long, or a refresh missed for
  /// another reason, says nothing of the card.
  void took(List<FrameTiming> frames) {
    final refresh = Duration.microsecondsPerSecond / _refreshes;
    for (final frame in frames) {
      final before = _before;
      if (before != null && frame.frameNumber <= before.frameNumber) continue;
      _before = frame;
      if (before == null) continue;
      final wasLong = _wasLong;
      _wasLong = before.rasterDuration.inMicroseconds > refresh;
      if (!_pictures.remove(before.frameNumber)) continue;
      final hasMissed = frame._start - before._start > refresh * 1.5;
      _look(_late, hasMissed && (wasLong || _wasLong), _looksBackAt);
    }
  }

  /// Adds [isBad] to the last [most] looks of [seen], and takes a cheaper step
  /// once too many of them are.
  void _look(List<bool> seen, bool isBad, int most) {
    seen.add(isBad);
    if (seen.length > most) seen.removeAt(0);
    if (seen.where((it) => it).length < _tooMany) return;
    _forget();
    if (_at == _steps.length - 1) return;
    _first = ++_at;
  }

  /// What was seen of another step says nothing of the one of now.
  void _forget() {
    _behind.clear();
    _late.clear();
    _pictures.clear();
  }

  /// Everything has come to rest after a move, so the next one may be finer.
  void rest() {
    if (_behind.length < _looksAt || _behind.contains(true)) return;
    if (_at == _first || _late.contains(true)) return;
    _forget();
    _at--;
  }

  /// From the finest to the cheapest: all refreshes in a softer picture, then
  /// every second one, and so on while at least the pace of a film at 60 a
  /// second is left. Only the last steps go below that.
  static List<PaceStep> _stepsFor(double refreshes) {
    final steps = <PaceStep>[(every: 1, dots: _finest)];
    void add(int every, double dots) {
      final (every: before, dots: finer) = steps.last;
      if (dots * dots / every < finer * finer / before * .85) {
        steps.add((every: every, dots: dots));
      }
    }

    final slowest = max(1, refreshes / 59);
    for (var every = 1; every <= slowest; every++) {
      final isLast = every + 1 > slowest;
      for (final dots in [
        _finest,
        .85,
        .7,
        if (isLast) ...[.6, .5],
      ]) {
        add(every, dots);
      }
    }
    for (var every = steps.last.every + 1; refreshes / every >= 29; every++) {
      add(every, .5);
    }
    return steps;
  }
}

extension on FrameTiming {
  int get _start => timestampInMicroseconds(FramePhase.vsyncStart);
}

/// Whether the card is behind with the pictures it was given: it always works
/// on the last one, so the one before that has to be done.
bool get isCardBehind => rendererSubmissions.framesInFlight > 1;
