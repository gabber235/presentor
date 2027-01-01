import "dart:async";
import "dart:math";
import "dart:ui" show FramePhase, FrameTiming, VoidCallback;

import "package:flutter/foundation.dart" show visibleForTesting;
import "package:scene3d/src/render/frame_transients.dart";

/// How the solids are drawn when a card cannot draw all their dots at every
/// refresh of the screen: in how fine a picture, and at which refreshes.
typedef PaceStep = ({int every, double dots});

/// Keeps what moves among the solids even. Their picture comes at a steady
/// share of the refreshes of the screen, and gets fewer dots than the screen
/// has when the card needs that, while everything flat stays sharp and moves
/// at every refresh.
///
/// It takes a cheaper step soon after the card falls behind. It tries a finer
/// one once everything rests, so that the finer picture is the first of the
/// next move, or while things move on and on once the card has kept up for
/// twenty seconds. That is one step at a time. A step that was too much before
/// has to wait until the card has kept up for as long again, ten times as long
/// after each time it was, and never more than five minutes, so that a load
/// that has gone does not stay in the picture and one that has not is hardly
/// tried. A step that then holds for five minutes starts afresh. One picture
/// that comes late now and then hardly counts.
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

  /// What is known of each size, the one of now last.
  final _known = <_Size>[_Size(60, 0)];
  static const _mostSizes = 6;
  _Size get _size => _known.last;

  FrameTiming? _before;
  bool _wasLong = false;

  /// What is drawn now.
  PaceStep get step => isLive ? _size.step : (every: 1, dots: _finest);

  /// The finest picture has [dots], on a screen that refreshes [refreshes]
  /// times a second. Another screen or size has a pace of its own, which is
  /// still there when it comes back.
  void open({required double refreshes, required double dots}) {
    final rate = refreshes < 1 ? 60.0 : refreshes;
    if (dots <= 0 || _size.isLike(rate, dots)) return;
    final before = _known.where((it) => it.isLike(rate, dots)).firstOrNull;
    _known
      ..remove(before)
      ..add(before ?? _Size(rate, dots));
    if (_known.length > _mostSizes) _known.removeAt(0);
  }

  /// One picture was asked for in [frame]: whether the card was [isBehind] by
  /// then. Tell what comes back how long after it was given the card had it
  /// done, whatever other size is drawn in the meantime.
  void Function(Duration work) asked({
    required int frame,
    required bool isBehind,
  }) => _size.asked(frame, isBehind: isBehind);

  /// What [frames] took. Where the engine itself waits for the card, no
  /// pictures pile up for [asked] to see: the frame then takes longer than a
  /// refresh, and the screen misses one right after it or after the frame that
  /// had to wait for it. A frame that only took long, or a refresh missed for
  /// another reason, says nothing of the card.
  void took(List<FrameTiming> frames) {
    for (final frame in frames) {
      final before = _before;
      if (before != null && frame.frameNumber <= before.frameNumber) continue;
      _before = frame;
      if (before == null) continue;
      final refresh = Duration.microsecondsPerSecond / _size.refreshes;
      final wasLong = _wasLong;
      _wasLong = before.rasterDuration.inMicroseconds > refresh;
      final hasMissed = frame._start - before._start > refresh * 1.5;
      for (final size in _known.toList()) {
        size.took(
          before.frameNumber,
          isLate: hasMissed && (wasLong || _wasLong),
        );
      }
    }
  }

  /// Everything has come to rest after a move, so the next one may be finer.
  void rest() => _size.rest();
}

/// The pace of pictures of one size on one screen.
class _Size {
  _Size(this.refreshes, this.dots) : _steps = _stepsFor(refreshes) {
    final fits = _steps.indexWhere(
      (it) => dots * it.dots * it.dots / Pace._expected <= it.every / refreshes,
    );
    _at = fits < 0 ? _steps.length - 1 : fits;
  }

  final double refreshes;
  final double dots;
  final List<PaceStep> _steps;
  late int _at;

  PaceStep get step => _steps[_at];

  bool isLike(double refreshes, double dots) =>
      refreshes == this.refreshes &&
      dots < this.dots * 1.3 &&
      dots > this.dots / 1.3;

  final _behind = <bool>[];
  static const _looksAt = 12;
  static const _tooMany = 3;

  /// The frames with a picture of the solids that [took] has not told of yet.
  final _pictures = <int>{};
  static const _mostPictures = 300;

  /// Of the last pictures, whether the screen had to wait for them.
  final _late = <bool>[];
  static const _looksBackAt = 36;

  /// How many seconds the card worked on each of the last pictures.
  final _works = <double>[];

  /// For how many seconds of moves the card has kept up at this step.
  double _calm = 0;

  /// How many seconds of that one picture that comes late costs.
  static const _costsOfLate = 5.0;

  /// How many seconds of that each step that was too much still has to wait
  /// before it is tried again.
  final _waits = <int, double>{};
  static const _firstWait = 20.0;
  static const _longer = 10;
  static const _longestWait = 300.0;

  /// The part of the time for a picture that a finer one may take by what is
  /// known of this one. What else is on the slide needs the card as well.
  static const _mayTake = .8;

  void Function(Duration work) asked(int frame, {required bool isBehind}) {
    final at = _at;
    _pictures.add(frame);
    if (_pictures.length > _mostPictures) _pictures.remove(_pictures.first);
    _calm += step.every / refreshes;
    _look(_behind, isBehind, _looksAt);
    if (_calm >= _longestWait) _waits.remove(_at);
    if (_calm >= _firstWait) _refine();
    return (work) {
      if (_at == at) _done(work);
    };
  }

  void _done(Duration work) {
    _works.add(work.inMicroseconds / Duration.microsecondsPerSecond);
    if (_works.length > _looksBackAt) _works.removeAt(0);
  }

  void took(int frame, {required bool isLate}) {
    if (_pictures.remove(frame)) _look(_late, isLate, _looksBackAt);
  }

  /// Adds [isBad] to the last [most] looks of [seen], and takes a cheaper step
  /// once too many of them are.
  void _look(List<bool> seen, bool isBad, int most) {
    if (isBad) _calm = max(0, _calm - _costsOfLate);
    seen.add(isBad);
    if (seen.length > most) seen.removeAt(0);
    if (seen.where((it) => it).length < _tooMany) return;
    if (_at == _steps.length - 1) return _forget();
    final waited = _waits[_at];
    _waits[_at] = waited == null
        ? _firstWait
        : min(_longestWait, waited * _longer);
    _go(_at + 1);
  }

  void _go(int step) {
    _at = step;
    _calm = 0;
    _forget();
  }

  /// What was seen of another step says nothing of the one of now.
  void _forget() {
    _behind.clear();
    _late.clear();
    _works.clear();
    _pictures.clear();
  }

  void rest() => _refine();

  /// Takes a finer step if the card has kept up for long enough and has time
  /// for it.
  void _refine() {
    if (_at == 0 || _behind.length < _looksAt) return;
    if (_behind.contains(true) || _late.contains(true)) return;
    if (_calm < (_waits[_at - 1] ?? 0)) return;
    final (every: _, dots: soft) = step;
    final (:every, dots: fine) = _steps[_at - 1];
    final work = _works.fold(0.0, max) * fine * fine / (soft * soft);
    if (work > every / refreshes * _mayTake) return;
    _go(_at - 1);
  }

  /// From the finest to the cheapest: all refreshes in a softer picture, then
  /// every second one, and so on while at least the pace of a film at 60 a
  /// second is left. Only the last steps go below that.
  static List<PaceStep> _stepsFor(double refreshes) {
    final steps = <PaceStep>[(every: 1, dots: Pace._finest)];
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
        Pace._finest,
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

/// Calls [tell] with how long the card took, once it has done all that it was
/// given up to now. What comes back gives that up.
VoidCallback whenCardIsDone(void Function(Duration work) tell) {
  final until = rendererSubmissions.latestSubmission;
  if (rendererSubmissions.completedThrough >= until) {
    tell(Duration.zero);
    return () {};
  }
  final since = Stopwatch()..start();
  void check() {
    if (rendererSubmissions.completedThrough < until) return;
    rendererSubmissions.removeCompletionListener(check);
    tell(since.elapsed);
  }

  rendererSubmissions.addCompletionListener(check);
  return () => rendererSubmissions.removeCompletionListener(check);
}

/// Looks whether the card still gets anything done of what it was given.
class CardWatch {
  /// Creates a watch that calls [onChanged] whenever [isStuck] changes.
  CardWatch(this.onChanged);

  /// Called whenever [isStuck] changes.
  final VoidCallback onChanged;

  /// How long the card may work without finishing anything. A driver gives up
  /// on a card of its own well before that.
  @visibleForTesting
  static Duration patience = const Duration(seconds: 20);

  /// Whether the card finished nothing for too long. It ends by itself once
  /// the card goes on.
  bool get isStuck => _isStuck;
  bool _isStuck = false;

  Timer? _timer;
  final _since = Stopwatch();
  int _done = 0;

  static bool get _isIdle =>
      rendererSubmissions.completedThrough >=
      rendererSubmissions.latestSubmission;

  /// Looks at the card until it has nothing left to do.
  void look() {
    if (_timer != null || _isIdle) return;
    _done = rendererSubmissions.completedThrough;
    _since
      ..reset()
      ..start();
    rendererSubmissions.addCompletionListener(_hear);
    _timer = Timer.periodic(patience * .25, (_) {
      if (!_isStuck && _since.elapsed >= patience) _tell(isStuck: true);
    });
  }

  /// Stops looking.
  void stop() {
    _timer?.cancel();
    _timer = null;
    _isStuck = false;
    rendererSubmissions.removeCompletionListener(_hear);
  }

  void _hear() {
    final done = rendererSubmissions.completedThrough;
    if (done == _done) return;
    _done = done;
    _since.reset();
    final wasStuck = _isStuck;
    if (_isIdle) stop();
    if (wasStuck) _tell(isStuck: false);
  }

  void _tell({required bool isStuck}) {
    _isStuck = isStuck;
    onChanged();
  }
}

/// The card gets nothing done any more of what it was given.
class StuckCard implements Exception {
  /// Creates the exception.
  const StuckCard();

  @override
  String toString() =>
      "The graphics card has finished nothing for "
      "${CardWatch.patience.inSeconds} seconds.";
}

/// Whether the card is behind with the pictures it was given: it always works
/// on the last one, so the one before that has to be done.
bool get isCardBehind => rendererSubmissions.framesInFlight > 1;
