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
    _behind.clear();
    final fits = _steps.indexWhere(
      (it) => dots * it.dots * it.dots / _expected <= it.every / rate,
    );
    _at = fits < 0 ? _steps.length - 1 : fits;
  }

  /// One picture was asked for: whether the card was [isBehind] by then.
  void asked({required bool isBehind}) {
    _behind.add(isBehind);
    if (_behind.length > _looksAt) _behind.removeAt(0);
    if (_behind.where((it) => it).length < _tooMany) return;
    _behind.clear();
    if (_at == _steps.length - 1) return;
    _first = ++_at;
  }

  /// Everything has come to rest after a move, so the next one may be finer.
  void rest() {
    if (_behind.length < _looksAt || _behind.contains(true)) return;
    if (_at == _first) return;
    _behind.clear();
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

/// Whether the card is behind with the pictures it was given: it always works
/// on the last one, so the one before that has to be done.
bool get isCardBehind => rendererSubmissions.framesInFlight > 1;
