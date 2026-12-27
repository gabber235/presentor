import "package:clock/clock.dart";
import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";

Clock _zoneClock() => clock;

/// Whether a [TalkClock] counts.
enum TalkClockState {
  /// Not counting yet: it starts when the presenter moves on.
  waiting,

  /// Counting.
  running,

  /// Stopped by the presenter; the time stands still until it resumes.
  paused,
}

/// How long a talk has been going, by the wall clock, for the presenter:
/// the time of the whole talk, of the shown slide and of the shown step.
///
/// It waits until the presenter first moves on from the step the talk was
/// opened at, so opening a deck and waiting for the audience does not
/// count. The presenter can [pause] it, which stops every time it shows,
/// and [restart] it, which makes it wait for the next move again.
///
/// Each time the presenter moves on while it counts, it tells its
/// [onStepEnded] listeners how long the step that was shown took, which is
/// how a [RehearsalRecorder] records.
class TalkClock extends ChangeNotifier {
  /// Counts by [clock], or by the clock of the zone it is made in, which
  /// tests can fake with `withClock`.
  TalkClock(this.presentor, {Clock? clock})
    : _watch = (clock ?? _zoneClock()).stopwatch() {
    _shown = presentor.position.value;
    presentor.position.addListener(_onMoved);
  }

  /// The presentation whose steps the clock follows.
  final Presentor presentor;
  final Stopwatch _watch;

  /// The time counted elsewhere, before [_watch] took over ([restore]).
  Duration _before = Duration.zero;

  TalkClockState _state = TalkClockState.waiting;

  /// Whether the clock waits, counts or is paused.
  TalkClockState get state => _state;

  late PresentationPosition _shown;
  PresentationPosition? _startedAt;
  Duration _slideStart = Duration.zero;
  Duration _stepStart = Duration.zero;
  final _stepEnded = <void Function(PresentationPosition, Duration)>[];

  /// The time the talk has been counted.
  Duration get elapsed => _before + _watch.elapsed;

  /// The counted time on the shown slide and on its shown step.
  Duration get slideTime => elapsed - _slideStart;

  /// The counted time on the shown step.
  Duration get stepTime => elapsed - _stepStart;

  /// The step the clock counts for now.
  PresentationPosition get shown => _shown;

  /// The step at which the clock started counting, or `null` while it
  /// waits.
  PresentationPosition? get startedAt => _startedAt;

  /// Calls [listener] with each step that was shown while the clock counted
  /// and the time it took, once the presenter moves on from it.
  void onStepEnded(void Function(PresentationPosition, Duration) listener) =>
      _stepEnded.add(listener);

  /// Stops calling [listener], added with [onStepEnded].
  void removeOnStepEnded(
    void Function(PresentationPosition, Duration) listener,
  ) => _stepEnded.remove(listener);

  /// Stops counting until [resume]; does nothing unless it counts.
  void pause() {
    if (_state != TalkClockState.running) return;
    _watch.stop();
    _state = TalkClockState.paused;
    notifyListeners();
  }

  /// Counts on after a [pause]; does nothing unless it is paused.
  void resume() {
    if (_state != TalkClockState.paused) return;
    _watch.start();
    _state = TalkClockState.running;
    notifyListeners();
  }

  /// Sets every time back to zero and waits for the presenter to move on.
  void restart() {
    _watch
      ..stop()
      ..reset();
    _before = Duration.zero;
    _state = TalkClockState.waiting;
    _startedAt = null;
    _slideStart = Duration.zero;
    _stepStart = Duration.zero;
    _shown = presentor.position.value;
    notifyListeners();
  }

  /// The times as JSON, for a clock that takes over from this one
  /// ([restore]).
  Map<String, Object?> toJson() => {
    "state": _state.name,
    "elapsed": elapsed.inMicroseconds,
    "slide": _slideStart.inMicroseconds,
    "step": _stepStart.inMicroseconds,
    "from": ?_startedAt?.toString(),
  };

  /// Goes on from the times another clock of the same talk gave with
  /// [toJson], for the step shown now.
  void restore(Map<String, Object?> json) {
    _watch
      ..stop()
      ..reset();
    _before = (json["elapsed"]! as int).microseconds;
    _slideStart = (json["slide"]! as int).microseconds;
    _stepStart = (json["step"]! as int).microseconds;
    _startedAt = switch (json["from"]) {
      final String place => PresentationPosition.tryParse(place),
      _ => null,
    };
    _shown = presentor.position.value;
    _state = TalkClockState.values.byName(json["state"]! as String);
    if (_state == TalkClockState.running) _watch.start();
    notifyListeners();
  }

  void _onMoved() {
    final next = presentor.position.value;
    if (_state == TalkClockState.waiting) {
      _watch.start();
      _state = TalkClockState.running;
      _startedAt = next;
    } else {
      final time = stepTime;
      for (final listener in [..._stepEnded]) {
        listener(_shown, time);
      }
    }
    if (next.slide != _shown.slide) {
      _slideStart = elapsed;
    }
    _stepStart = elapsed;
    _shown = next;
    notifyListeners();
  }

  @override
  void dispose() {
    presentor.position.removeListener(_onMoved);
    super.dispose();
  }
}
