import "dart:async";
import "dart:math";

import "package:flutter/widgets.dart";
import "package:presentor_launcher/src/studio/studio_export_types.dart";

/// A stretch of an edited take to draw as pictures.
@immutable
class TakePreviewRequest {
  /// Asks for the pictures from [start] until [end] on the output clock, with
  /// the edits of [revision], which are on disk.
  const TakePreviewRequest({
    required this.window,
    required this.start,
    required this.end,
    required this.revision,
    required this.brightness,
  });

  /// The number of the stretch, from 0.
  final int window;

  /// Where it starts.
  final Duration start;

  /// Where it ends, not included.
  final Duration end;

  /// The revision of the edits to draw.
  final int revision;

  /// The theme to draw in.
  final Brightness brightness;

  /// How many pictures it has.
  int get count =>
      ((end - start).inMicroseconds *
              TakePreview.fps /
              Duration.microsecondsPerSecond)
          .ceil();
}

/// The recorded code could not draw a part of a take.
class TakePreviewException implements Exception {
  /// Fails for the reason [message].
  const TakePreviewException(this.message);

  /// Why, for the editor.
  final String message;

  @override
  String toString() => message;
}

/// Pictures being drawn.
abstract interface class TakePreviewJob {
  /// What the renderer does now, for the editor.
  Stream<String> get progress;

  /// The pictures, in order. Fails with a [TakePreviewException], also after
  /// [cancel].
  Future<List<ImageProvider>> get pictures;

  /// Stops drawing; done once nothing of it runs any more.
  Future<void> cancel();
}

/// Draws one take with the code and assets it was recorded with.
abstract interface class TakePreviewRenderer {
  /// Starts to draw [request].
  ///
  /// Throws a [TakePreviewException] when it cannot start, such as on a full
  /// disk.
  TakePreviewJob draw(TakePreviewRequest request);

  /// Removes [pictures], which are not shown any more.
  Future<void> discard(List<ImageProvider> pictures);

  /// Removes everything it drew. No job runs any more.
  Future<void> close();
}

/// The picture of a take whose talk changed since: drawn by the archived code
/// in stretches of [window], a few of which are kept.
///
/// One stretch is drawn at a time, the one last asked for. A changed
/// revision, length or theme drops every picture, so what shows is always the
/// take as it is.
class TakePreview extends ChangeNotifier {
  /// Shows the take that [renderer] draws.
  TakePreview(this.renderer);

  /// How many pictures a second has.
  static const fps = 15;

  /// How much is drawn at once. Starting the archived code takes far longer
  /// than drawing with it, so a stretch lasts a while.
  static const window = Duration(seconds: 10);

  /// How many stretches are kept.
  static const kept = 6;

  /// How long the playhead rests before a stretch is drawn, so scrubbing past
  /// one does not start it.
  static const rest = Duration(milliseconds: 300);

  /// Draws the pictures.
  final TakePreviewRenderer renderer;

  final _windows = <int, List<ImageProvider>>{};
  int? _revision;
  Duration _length = Duration.zero;
  Brightness? _brightness;
  String? _blocker;
  String? _failure;
  String? _status;
  Duration _at = Duration.zero;
  ({int window, TakePreviewJob job})? _running;
  ({int window, Timer timer})? _resting;
  Object? _asked;
  bool _paused = false;
  bool _closed = false;
  Future<void> _tidying = Future.value();

  /// Why there is no picture and will be none until something changes, or
  /// null.
  String? get problem => _blocker ?? _failure;

  /// Whether [retry] can help against the [problem].
  bool get canRetry => _blocker == null && _failure != null;

  /// What is being drawn, or null when nothing is.
  String? get status =>
      _status ?? (_resting == null ? null : "Drawing the recorded slides");

  /// The theme of the pictures, or null before the first [follow].
  Brightness? get brightness => _brightness;

  int get _last =>
      max(0, (_length.inMicroseconds - 1) ~/ window.inMicroseconds);

  int _windowAt(Duration at) =>
      (at.inMicroseconds ~/ window.inMicroseconds).clamp(0, _last);

  /// Whether the picture at [at] is drawn.
  bool readyAt(Duration at) => _windows.containsKey(_windowAt(at));

  /// The picture at [at], or null while it is not drawn.
  ImageProvider? pictureAt(Duration at) {
    final index = _windowAt(at);
    final pictures = _windows[index];
    if (pictures == null) return null;
    final within = at - window * index;
    final frame = within.inMicroseconds * fps ~/ Duration.microsecondsPerSecond;
    return pictures[frame.clamp(0, pictures.length - 1)];
  }

  /// Shows the take with the saved edits of [revision], which last [length].
  /// With a [blocker], such as edits that contradict each other, it draws
  /// nothing and says that.
  void follow({
    required int? revision,
    required Duration length,
    String? blocker,
  }) {
    if (_closed) return;
    if (revision == _revision && length == _length && blocker == _blocker) {
      return;
    }
    _revision = revision;
    _length = length;
    _blocker = blocker;
    _restart();
  }

  /// Draws in the theme of [brightness].
  void drawIn(Brightness brightness) {
    if (_closed || brightness == _brightness) return;
    _brightness = brightness;
    _restart();
  }

  /// Has the picture at [at] drawn, and with [ahead] the stretch after it
  /// once that is there.
  void want(Duration at, {bool ahead = false}) {
    if (_closed) return;
    _at = at;
    final index = _windowAt(at);
    final pictures = _windows.remove(index);
    if (pictures == null) return _ask(index);
    _windows[index] = pictures;
    if (_resting case final resting? when resting.window != index + 1) {
      _rested();
    }
    if (ahead && index < _last && !_windows.containsKey(index + 1)) {
      return _ask(index + 1);
    }
  }

  /// Tries again what failed.
  void retry() {
    if (_failure == null) return;
    _failure = null;
    want(_at);
    notifyListeners();
  }

  /// Stops drawing until [resume], such as while the same archive renders a
  /// film.
  Future<void> pause() async {
    _paused = true;
    await _halt();
  }

  /// Draws again after [pause].
  void resume() {
    if (!_paused || _closed) return;
    _paused = false;
    want(_at);
  }

  void _restart() {
    _failure = null;
    final old = [..._windows.values];
    _windows.clear();
    unawaited(_halt());
    for (final pictures in old) {
      _discard(pictures);
    }
    want(_at);
    notifyListeners();
  }

  void _discard(List<ImageProvider> pictures) {
    for (final picture in pictures) {
      unawaited(picture.evict());
    }
    _tidying = _tidying.then((_) => renderer.discard(pictures));
  }

  void _ask(int index) {
    if (_paused ||
        _failure != null ||
        _blocker != null ||
        _revision == null ||
        _brightness == null ||
        _length <= Duration.zero ||
        _resting?.window == index) {
      return;
    }
    _rested();
    if (_running?.window == index) return;
    _resting = (window: index, timer: Timer(rest, () => _draw(index)));
  }

  void _rested() {
    _resting?.timer.cancel();
    _resting = null;
  }

  /// Stops the job that runs, and waits until every one before it ended, so
  /// two never use the archive at once.
  Future<void> _halt() {
    _rested();
    _asked = null;
    _status = null;
    final running = _running;
    _running = null;
    if (running != null) {
      final before = _tidying;
      _tidying = running.job.cancel().then((_) => before);
    }
    return _tidying;
  }

  Future<void> _draw(int index) async {
    final halted = _halt();
    final asked = Object();
    _asked = asked;
    _status = "Drawing the recorded slides";
    notifyListeners();
    await halted;
    if (!identical(asked, _asked) || _closed || _paused) return;
    final start = window * index;
    final end = start + window;
    final TakePreviewJob job;
    try {
      job = renderer.draw(
        TakePreviewRequest(
          window: index,
          start: start,
          end: end < _length ? end : _length,
          revision: _revision!,
          brightness: _brightness!,
        ),
      );
    } on TakePreviewException catch (error) {
      return _ended(failure: error.message);
    }
    final running = (window: index, job: job);
    _running = running;
    bool holds() => identical(_running?.job, job);
    final watching = job.progress.listen((status) {
      if (!holds()) return;
      _status = status;
      notifyListeners();
    });
    try {
      final pictures = await job.pictures;
      if (!holds()) return _discard(pictures);
      _windows[index] = pictures;
      while (_windows.length > kept) {
        _discard(_windows.remove(_windows.keys.first)!);
      }
      _ended();
    } on TakePreviewException catch (error) {
      if (holds()) _ended(failure: error.message);
    } finally {
      unawaited(watching.cancel());
    }
  }

  void _ended({String? failure}) {
    _failure = failure;
    _running = null;
    _status = null;
    if (!readyAt(_at)) want(_at);
    notifyListeners();
  }

  /// Stops drawing and removes every picture.
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _halt();
    for (final picture in _windows.values.expand((pictures) => pictures)) {
      unawaited(picture.evict());
    }
    _windows.clear();
    await renderer.close();
    dispose();
  }
}

/// What the editor reads while an export [progress] draws pictures.
String takePreviewStatus(StudioExportProgress progress) =>
    switch (progress.phase) {
      StudioExportPhase.rendering when progress.detail != null =>
        "Drawing the recorded slides: ${progress.detail}",
      StudioExportPhase.finishing => "Reading the pictures",
      _ => "Starting the recorded version of the talk",
    };
