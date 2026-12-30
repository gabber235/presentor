import "dart:async";

import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";

/// Lets work that stops everything for a moment happen while nothing on the
/// slide moves.
class Breath {
  /// Creates it for the show of [_presentor], or for nobody to look at.
  Breath(this._presentor);

  final Presentor? _presentor;
  Duration _left = const Duration(seconds: 3);

  /// Whether somebody waits for the work, so it goes on at once.
  bool isUrgent = false;

  /// Waits until the slide rests, or a moment when it never does: over all
  /// the work it waits no longer than a few seconds.
  Future<void> call() async {
    // A frame is drawn before the next piece, and a click is heard.
    await Future<void>.delayed(const Duration(milliseconds: 16));
    final awake = _presentor?.awake;
    if (awake == null) return;
    final since = Stopwatch()..start();
    while (awake.value && !isUrgent && since.elapsed < _left) {
      await _change(awake, _left - since.elapsed);
    }
    _left -= since.elapsed;
    if (_left < Duration.zero) _left = Duration.zero;
  }

  Future<void> _change(ValueListenable<bool> awake, Duration limit) async {
    final changed = Completer<void>();
    void tell() {
      if (!changed.isCompleted) changed.complete();
    }

    const often = Duration(milliseconds: 100);
    awake.addListener(tell);
    final timer = Timer(limit < often ? limit : often, tell);
    await changed.future;
    timer.cancel();
    awake.removeListener(tell);
  }
}
