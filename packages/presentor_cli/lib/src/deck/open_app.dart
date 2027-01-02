import "dart:async";
import "dart:convert";
import "dart:io";

import "package:presentor_timing/presentor_timing.dart";

/// What came of a run in an [OpenApp]: whether it [succeeded], and all the app
/// and Flutter [said] meanwhile.
typedef HiddenRun = ({bool succeeded, String said});

/// An app that runs, and the `flutter run --machine` that brings it new code.
class OpenApp {
  /// The app that [_flutter] runs.
  OpenApp(this._flutter) {
    for (final stream in [_flutter.stdout, _flutter.stderr]) {
      stream
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter())
          .listen(_hear);
    }
    _flutter.exitCode.then((_) => _stop()).ignore();
  }

  final Process _flutter;
  final _said = <String>[];
  final _started = Completer<bool>();
  final _ended = Completer<void>();
  Completer<bool>? _answer;
  String? _app;
  var _asked = 0;

  /// Whether it started. False when it ended before that.
  Future<bool> get started => _started.future;

  /// What the app and Flutter said since it started or since the last [run].
  String get said => _said.join("\n");

  /// Whether the app is gone.
  bool get hasEnded => _ended.isCompleted;

  /// Starts the app over with its code as it is now, and waits until [isDone]
  /// says how that ended.
  Future<HiddenRun> run(bool? Function() isDone) async {
    _said.clear();
    final answer = _answer = Completer<bool>();
    _ask("app.restart", {"fullRestart": true, "pause": false});
    if (hasEnded || !await answer.future) return (succeeded: false, said: said);
    while (true) {
      if (isDone() case final succeeded?) {
        return (succeeded: succeeded, said: said);
      }
      if (hasEnded) return (succeeded: false, said: said);
      await Future<void>.delayed(20.ms);
    }
  }

  /// Ends the app and its `flutter run`.
  Future<void> close() async {
    if (_app != null && !hasEnded) _ask("app.stop", const {});
    await _flutter.stdin.close().catchError((_) {});
    await _flutter.exitCode.timeout(
      10.seconds,
      onTimeout: () {
        _flutter.kill();
        return 0;
      },
    );
  }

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
        case {"id": final int id, "result": {"code": final int code}}
            when id == _asked:
          _reply(succeeded: code == 0);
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
