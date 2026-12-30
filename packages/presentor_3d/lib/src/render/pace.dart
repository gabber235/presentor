import "dart:math";

import "package:scene3d/src/render/frame_transients.dart";

/// How the solids are drawn when a card cannot draw all their dots at every
/// refresh of the screen: in how fine a picture, and at which refreshes.
typedef PaceStep = ({int every, double dots});

/// Keeps what moves among the solids even. Their picture comes at a steady
/// share of the refreshes of the screen, and gets fewer dots than the screen
/// has when the card needs that, while everything flat stays sharp and moves
/// at every refresh.
///
/// It slows down soon after the card falls behind, in one step to what the
/// card can hold, and becomes finer again only once everything rests, so a
/// move never goes to and fro between two paces.
class Pace {
  /// Creates the pace for a card nothing is known about.
  Pace();

  /// The pace of the app: one card draws every space.
  static final Pace shared = Pace();

  static const _finest = 1.0;

  /// How much of the time between two pictures the card may work on them. The
  /// rest is for what is flat, and for a picture that takes longer.
  static const _share = .8;

  /// What an unknown card is expected to draw, in dots a second: a picture of
  /// 1920 by 1080 in a hundredth of a second, as a strong laptop does.
  static const _expected = 1920.0 * 1080 * 100;

  /// Whether it looks at the card at all. A film is drawn as finely as it can
  /// be, however long that takes.
  bool isLive = true;

  var _steps = _stepsFor(60);
  var _refreshes = 60.0;
  var _at = 0;
  final _took = <double>[];
  final _behind = <bool>[];
  bool _isKnown = false;

  static const _looksAt = 12;
  static const _tooMany = 3;

  /// What is drawn now.
  PaceStep get step => isLive ? _steps[_at] : (every: 1, dots: _finest);

  /// The picture will have [dots] on a screen that refreshes [refreshes] times
  /// a second.
  void open({required double refreshes, required double dots}) {
    final rate = refreshes < 1 ? 60.0 : refreshes;
    if (rate != _refreshes) {
      _refreshes = rate;
      _steps = _stepsFor(rate);
      _at = min(_at, _steps.length - 1);
      _isKnown = false;
    }
    if (_isKnown || dots <= 0) return;
    _isKnown = true;
    _at = _fitting((step) => dots * step.dots * step.dots / _expected, 1);
  }

  /// One picture was asked for: whether the card was still [isBehind] with the
  /// one before.
  void asked({required bool isBehind}) {
    _behind.add(isBehind);
    if (_behind.length > _looksAt) _behind.removeAt(0);
    if (_behind.where((it) => it).length < _tooMany) return;
    if (_at == _steps.length - 1) return _behind.clear();
    final next = _took.isEmpty ? _at + 1 : _fitting(_expect, _share);
    _go(max(next, _at + 1));
  }

  /// The card worked [seconds] on one picture.
  void took(double seconds) {
    _took.add(seconds);
    if (_took.length > _looksAt) _took.removeAt(0);
  }

  /// Everything has come to rest, so the next move may be drawn finer.
  void rest() {
    if (_took.length < _looksAt || _behind.any((it) => it)) return;
    final next = _fitting(_expect, _share * .8);
    if (next < _at) _go(next);
  }

  void _go(int at) {
    if (at == _at) return;
    _at = min(at, _steps.length - 1);
    _took.clear();
    _behind.clear();
  }

  /// How long the card would work on a picture at [step], from what the
  /// pictures now take.
  double _expect(PaceStep step) {
    final sorted = [..._took]..sort();
    final usual = sorted[sorted.length * 3 ~/ 4];
    final now = _steps[_at].dots;
    return usual * step.dots * step.dots / (now * now);
  }

  /// The finest step for which [seconds] of work fit into [share] of the time
  /// it has.
  int _fitting(double Function(PaceStep step) seconds, double share) {
    final at = _steps.indexWhere(
      (step) => seconds(step) <= share * step.every / _refreshes,
    );
    return at < 0 ? _steps.length - 1 : at;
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

/// Measures how long the card works on each picture and tells the [Pace].
class CardWatch {
  CardWatch._() {
    _clock.start();
    rendererSubmissions.addCompletionListener(_look);
  }

  /// The watch of the app.
  static final CardWatch shared = CardWatch._();

  final _clock = Stopwatch();
  final _open = <({int id, double at})>[];
  double _free = 0;

  double get _now => _clock.elapsedMicroseconds / 1e6;

  /// Whether the card still works on an earlier picture.
  bool get isBehind {
    _look();
    return _open.isNotEmpty;
  }

  /// A picture has just been handed to the card.
  void drew() {
    final id = rendererSubmissions.latestSubmission;
    if (_open.isEmpty || _open.last.id != id) _open.add((id: id, at: _now));
  }

  void _look() {
    final done = rendererSubmissions.completedThrough;
    while (_open.isNotEmpty && _open.first.id <= done) {
      final from = max(_free, _open.removeAt(0).at);
      _free = _now;
      Pace.shared.took(_free - from);
    }
  }
}
