import "dart:async";
import "dart:convert";
import "dart:io";

import "package:presentor_timing/presentor_timing.dart";

/// What came of a run in an [OpenApp]: whether it [succeeded], and all the app
/// and Flutter [said] meanwhile.
typedef HiddenRun = ({bool succeeded, String said});

/// An app that runs, and the `flutter run --machine` that brings it new code.
class OpenApp {
  /// The app that [_flutter] runs. It gets [patience], five minutes unless given,
  /// to start and to take in new code.
  OpenApp(this._flutter, {Duration? patience})
    : _patience = patience ?? 5.minutes {
    for (final stream in [_flutter.stdout, _flutter.stderr]) {
      stream
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter())
          .listen(_hear);
    }
    _flutter.exitCode.then((_) => _stop()).ignore();
  }

  final Process _flutter;
  final Duration _patience;
  final _said = <String>[];
  final _started = Completer<bool>();
  final _ended = Completer<void>();
  Completer<bool>? _answer;
  String? _app;
  Uri? _service;
  var _asked = 0;

  /// Whether it started. False when it ended before that or took too long.
  Future<bool> get started => _inTime(_started.future);

  /// What the app and Flutter said since it started or since the last [restart].
  String get said => _said.join("\n");

  /// Where the Dart VM of the app listens, or null while that is not known.
  Uri? get service => _service;

  /// Whether the app is gone.
  bool get hasEnded => _ended.isCompleted;

  /// Completes when the app is gone.
  Future<void> get ended => _ended.future;

  /// Starts the app over with its code as it is now. False when that code is
  /// wrong, or when the app is gone ([hasEnded]).
  Future<bool> restart() async {
    if (hasEnded) return false;
    _said.clear();
    final answer = _answer = Completer<bool>();
    _ask("app.restart", const {"fullRestart": true, "pause": false});
    return _inTime(answer.future);
  }

  /// Waits until [end] gives how a run ended ([FilmProgress.endOf]), or until the
  /// app is gone. What went wrong is part of what was said then, as what the app
  /// prints can come later than that.
  Future<HiddenRun> done(String? Function() end) async {
    while (true) {
      final isOver = hasEnded;
      if (end() case final said?) {
        final succeeded = said == FilmProgress.succeeded;
        return (
          succeeded: succeeded,
          said: succeeded ? this.said : "${this.said}\n$said",
        );
      }
      if (isOver) return (succeeded: false, said: said);
      await Future<void>.delayed(20.ms);
    }
  }

  /// Ends the app and its `flutter run`, and waits until that is gone. When it
  /// does not listen it is made to.
  Future<void> close() async {
    if (_app != null && !hasEnded) _ask("app.stop", const {});
    await _flutter.stdin.close().catchError((_) {});
    for (final signal in [ProcessSignal.sigterm, ProcessSignal.sigkill]) {
      if (await _endsWithin(5.seconds)) return;
      _flutter.kill(signal);
    }
    await _flutter.exitCode;
  }

  Future<bool> _endsWithin(Duration time) =>
      _flutter.exitCode.then((_) => true).timeout(time, onTimeout: () => false);

  /// What [answer] gives, or false when that takes longer than [_patience]. An
  /// app that does not answer then is of no use any more.
  Future<bool> _inTime(Future<bool> answer) => answer.timeout(
    _patience,
    onTimeout: () {
      _said.add("The app did not answer for ${_patience.inSeconds} seconds.");
      _flutter.kill();
      _stop();
      return false;
    },
  );

  void _stop() {
    if (!hasEnded) _ended.complete();
    if (!_started.isCompleted) _started.complete(false);
    _reply(succeeded: false);
  }

  void _reply({required bool succeeded}) {
    final answer = _answer;
    if (answer != null && !answer.isCompleted) answer.complete(succeeded);
  }

  void _hear(String line) {
    final messages = _messagesIn(line);
    if (messages == null) {
      _said.add(line);
      return;
    }
    for (final message in messages) {
      switch (message) {
        case {"event": "app.debugPort", "params": {"wsUri": final String uri}}:
          _service = Uri.parse(uri);
        case {"event": "app.started", "params": {"appId": final String app}}:
          _app = app;
          if (!_started.isCompleted) _started.complete(true);
        case {"event": "app.stop", "params": final Map<Object?, Object?> told}:
          if (told["error"] case final error?) _said.add("$error");
          _stop();
        case {"event": _, "params": {"log": final String log}}:
          _said.add(log);
        case {"event": _, "params": {"message": final String text}}:
          _said.add(text);
        case {"id": final int id, "result": final Map<Object?, Object?> result}
            when id == _asked:
          _reply(succeeded: (result["code"] ?? 0) == 0);
        case {"id": final int id, "error": final Object error}
            when id == _asked:
          _said.add("$error");
          _reply(succeeded: false);
      }
    }
  }

  List<Object?>? _messagesIn(String line) {
    if (!line.startsWith("[{")) return null;
    try {
      return jsonDecode(line) as List<Object?>;
    } on FormatException {
      return null;
    }
  }

  void _ask(String method, Map<String, Object?> params) =>
      _flutter.stdin.writeln(
        jsonEncode([
          {
            "id": ++_asked,
            "method": method,
            "params": {"appId": _app, ...params},
          },
        ]),
      );
}
